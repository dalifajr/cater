<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Storage;

/**
 * Proxy ter-cache data wilayah administratif Indonesia (emsifa/api-wilayah-indonesia v2, 38 provinsi).
 * Request pertama mengunduh dari CDN statis GitHub Pages lalu disimpan di storage/app/wilayah/
 * sehingga pemanggilan berikutnya instan & tahan gangguan jaringan.
 */
class WilayahController extends Controller
{
    private const BASE_URL = 'https://www.emsifa.com/api-wilayah-indonesia/v2';

    public function provinces(): JsonResponse
    {
        return $this->fetchCached('provinces.json', 'provinces.json');
    }

    public function regencies(string $provinceId): JsonResponse
    {
        $clean = preg_replace('/[^0-9]/', '', $provinceId) ?? '';
        if ($clean === '' || strlen($clean) > 4) {
            return response()->json(['success' => false, 'message' => 'ID provinsi tidak valid.'], 422);
        }

        return $this->fetchCached("regencies/{$clean}.json", "regencies/{$clean}.json");
    }

    public function districts(string $regencyId): JsonResponse
    {
        $clean = preg_replace('/[^0-9]/', '', $regencyId) ?? '';
        if ($clean === '' || strlen($clean) > 6) {
            return response()->json(['success' => false, 'message' => 'ID kabupaten/kota tidak valid.'], 422);
        }

        return $this->fetchCached("districts/{$clean}.json", "districts/{$clean}.json");
    }

    public function villages(string $districtId): JsonResponse
    {
        $clean = preg_replace('/[^0-9]/', '', $districtId) ?? '';
        if ($clean === '' || strlen($clean) > 10) {
            return response()->json(['success' => false, 'message' => 'ID kecamatan tidak valid.'], 422);
        }

        return $this->fetchCached("villages/{$clean}.json", "villages/{$clean}.json");
    }

    private function fetchCached(string $remotePath, string $cacheRelPath): JsonResponse
    {
        $disk = Storage::disk('local');
        $storagePath = 'wilayah/' . $cacheRelPath;

        if ($disk->exists($storagePath)) {
            $raw = $disk->get($storagePath);
            $decoded = json_decode((string) $raw, true);
            if (is_array($decoded) && ! empty($decoded)) {
                return response()->json([
                    'success' => true,
                    'source' => 'cache',
                    'data' => $decoded,
                ]);
            }
        }

        try {
            $response = Http::timeout(12)
                ->retry(1, 300)
                ->acceptJson()
                ->get(self::BASE_URL . '/' . $remotePath);

            if (! $response->successful()) {
                return response()->json([
                    'success' => false,
                    'message' => 'Gagal mengunduh daftar wilayah dari server referensi (HTTP ' . $response->status() . ').',
                ], 502);
            }

            $items = $response->json();
            if (! is_array($items)) {
                return response()->json([
                    'success' => false,
                    'message' => 'Format data wilayah tidak valid.',
                ], 502);
            }

            // Simpan ringan hanya field id & name, terurut alfabet
            $normalized = collect($items)
                ->filter(fn ($row) => is_array($row) && isset($row['id'], $row['name']))
                ->map(fn ($row) => [
                    'id' => (string) $row['id'],
                    'name' => trim((string) $row['name']),
                ])
                ->sortBy('name', SORT_NATURAL | SORT_FLAG_CASE)
                ->values()
                ->all();

            $disk->put($storagePath, json_encode($normalized, JSON_UNESCAPED_UNICODE));

            return response()->json([
                'success' => true,
                'source' => 'remote',
                'data' => $normalized,
            ]);
        } catch (\Throwable $e) {
            return response()->json([
                'success' => false,
                'message' => 'Koneksi ke sumber data wilayah gagal. Periksa koneksi internet server atau coba beberapa saat lagi.',
            ], 503);
        }
    }
}
