<?php

namespace App\Http\Controllers;

use App\Models\Pelanggan;
use App\Services\AuditLogger;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\View\View;

class WaSurveyController extends Controller
{
    public function index(): View
    {
        $total = Pelanggan::count();
        $missing = Pelanggan::where(function ($q) {
            $q->whereNull('nomor_telepon')->orWhere('nomor_telepon', '');
        })->count();

        return view('portal.isi-wa', [
            'totalPelanggan' => $total,
            'missingWa' => $missing,
            'filledWa' => max(0, $total - $missing),
        ]);
    }

    public function search(Request $request): JsonResponse
    {
        $q = trim((string) $request->query('q', ''));
        if (mb_strlen($q) < 1) {
            return response()->json([
                'success' => true,
                'data' => [],
            ]);
        }

        $items = Pelanggan::with('jalur:id,kode_jalur,nama_jalur')
            ->where(function ($sub) {
                $sub->whereNull('nomor_telepon')->orWhere('nomor_telepon', '');
            })
            ->where(function ($sub) use ($q) {
                $sub->where('nama_lengkap', 'like', "%{$q}%")
                    ->orWhere('nomor_id_pelanggan', 'like', "%{$q}%");
            })
            ->orderBy('nama_lengkap')
            ->limit(20)
            ->get()
            ->map(function (Pelanggan $p): array {
                $alamat = trim((string) ($p->alamat ?? ''));
                $blok = $alamat !== '' ? $alamat : '-';

                return [
                    'id' => $p->id,
                    'nomor_id_pelanggan' => $p->nomor_id_pelanggan,
                    'nama_lengkap' => $p->nama_lengkap,
                    'blok' => $blok,
                    'jalur' => $p->jalur?->nama_jalur ?? '-',
                    'kode_jalur' => $p->jalur?->kode_jalur ?? '-',
                ];
            })
            ->values()
            ->all();

        return response()->json([
            'success' => true,
            'data' => $items,
        ]);
    }

    public function submit(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'pelanggan_id' => ['required', 'integer', 'exists:pelanggan,id'],
            'nomor_telepon' => ['required', 'string', 'max:25'],
        ], [
            'pelanggan_id.required' => 'Pilih nama pelanggan terlebih dahulu.',
            'nomor_telepon.required' => 'Masukkan nomor WhatsApp yang aktif.',
        ]);

        $digits = preg_replace('/\D+/', '', (string) $validated['nomor_telepon']) ?? '';
        if (str_starts_with($digits, '62')) {
            $digits = '0' . substr($digits, 2);
        } elseif (str_starts_with($digits, '8')) {
            $digits = '0' . $digits;
        }

        if (! preg_match('/^08\d{7,13}$/', $digits)) {
            return response()->json([
                'success' => false,
                'message' => 'Format nomor WhatsApp tidak valid. Gunakan format Indonesia seperti 0812xxxxxxxx.',
            ], 422);
        }

        /** @var Pelanggan $pelanggan */
        $pelanggan = Pelanggan::with('jalur:id,kode_jalur,nama_jalur')->findOrFail((int) $validated['pelanggan_id']);

        if (trim((string) ($pelanggan->nomor_telepon ?? '')) !== '') {
            return response()->json([
                'success' => false,
                'message' => 'Nomor WhatsApp untuk pelanggan ini sudah terdaftar. Hubungi pengurus jika ingin mengubah nomor.',
            ], 409);
        }

        $pelanggan->update(['nomor_telepon' => $digits]);

        AuditLogger::log('public_wa_survey_submit', null, 'pelanggan', $pelanggan->id, [
            'nomor_id_pelanggan' => $pelanggan->nomor_id_pelanggan,
            'nama_lengkap' => $pelanggan->nama_lengkap,
        ], $request);

        $total = Pelanggan::count();
        $missing = Pelanggan::where(function ($q) {
            $q->whereNull('nomor_telepon')->orWhere('nomor_telepon', '');
        })->count();

        return response()->json([
            'success' => true,
            'message' => "Terima kasih, nomor WhatsApp untuk {$pelanggan->nama_lengkap} berhasil disimpan.",
            'data' => [
                'nama_lengkap' => $pelanggan->nama_lengkap,
                'nomor_id_pelanggan' => $pelanggan->nomor_id_pelanggan,
                'jalur' => $pelanggan->jalur?->nama_jalur ?? '-',
                'blok' => $pelanggan->alamat ?: '-',
                'nomor_telepon' => $digits,
                'total_pelanggan' => $total,
                'missing_wa' => $missing,
                'filled_wa' => max(0, $total - $missing),
            ],
        ]);
    }
}
