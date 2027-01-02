<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Storage;

/**
 * Proxy ter-cache data wilayah administratif Indonesia (emsifa/api-wilayah-indonesia v2, 38 provinsi).
 * Format v2 membungkus daftar dalam {"data": [...]}, memakai ID bertitik (mis. "16.01", "16.01.29"),
 * dan menyertakan postal_code pada endpoint desa/kelurahan.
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
        $clean = $this->sanitizeCode($provinceId, 6);
        if ($clean === '') {
            return response()->json(['success' => false, 'message' => 'ID provinsi tidak valid.'], 422);
        }

        return $this->fetchCached("regencies/{$clean}.json", "regencies/{$clean}.json");
    }

    public function districts(string $regencyId): JsonResponse
    {
        $clean = $this->sanitizeCode($regencyId, 10);
        if ($clean === '') {
            return response()->json(['success' => false, 'message' => 'ID kabupaten/kota tidak valid.'], 422);
        }

        return $this->fetchCached("districts/{$clean}.json", "districts/{$clean}.json");
    }

    public function villages(string $districtId): JsonResponse
    {
        $clean = $this->sanitizeCode($districtId, 16);
        if ($clean === '') {
            return response()->json(['success' => false, 'message' => 'ID kecamatan tidak valid.'], 422);
        }

        return $this->fetchCached("villages/{$clean}.json", "villages/{$clean}.json");
    }

    private function sanitizeCode(string $raw, int $maxLen): string
    {
        $clean = trim((string) preg_replace('/[^0-9.]/', '', $raw), '.');
        if ($clean === '' || strlen($clean) > $maxLen || str_contains($clean, '..')) {
            return '';
        }
        return $clean;
    }

    private function fetchCached(string $remotePath, string $cacheRelPath): JsonResponse
    {
        $disk = Storage::disk('local');
        $storagePath = 'wilayah/v2_' . $cacheRelPath;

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

            $json = $response->json();
            // dukung format v2 {"data": [...]} maupun raw array [...]
            $items = (is_array($json) && array_key_exists('data', $json) && is_array($json['data']))
                ? $json['data']
                : $json;

            if (! is_array($items)) {
                return response()->json([
                    'success' => false,
                    'message' => 'Format data wilayah tidak valid.',
                ], 502);
            }

            $normalized = collect($items)
                ->filter(fn ($row) => is_array($row) && isset($row['id'], $row['name']))
                ->map(function ($row): array {
                    $entry = [
                        'id' => (string) $row['id'],
                        'name' => trim((string) $row['name']),
                    ];
                    if (isset($row['postal_code']) && trim((string) $row['postal_code']) !== '') {
                        $entry['postal_code'] = trim((string) $row['postal_code']);
                    }
                    return $entry;
                })
                ->sortBy('name', SORT_NATURAL | SORT_FLAG_CASE)
                ->values()
                ->all();

            if (! empty($normalized)) {
                $disk->put($storagePath, json_encode($normalized, JSON_UNESCAPED_UNICODE));
            }

            return response()->json([
                'success' => true,
                'source' => 'remote',
                'data' => $normalized,
            ]);
        } catch (\Throwable) {
            return response()->json([
                'success' => false,
                'message' => 'Koneksi ke sumber data wilayah gagal. Periksa koneksi internet server atau coba beberapa saat lagi.',
            ], 503);
        }
    }
}
