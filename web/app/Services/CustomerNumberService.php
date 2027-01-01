<?php

namespace App\Services;

use App\Models\Jalur;
use App\Models\Pelanggan;
use Illuminate\Support\Facades\DB;
use RuntimeException;

/**
 * Generator atomik Nomor ID Pelanggan 6 digit berpola anti-tebak:
 * <2 digit kode_jalur><4 digit acak unik 1000..9999> (contoh: 017394, 028519, 034182).
 *
 * Keunggulan:
 * - Pola 2 digit depan tetap menandakan wilayah Jalur Operasional.
 * - 4 digit belakang acak non-sekuensial sehingga pelanggan tidak dapat menebak tagihan tetangga.
 * - Kolom internal `urutan_jalur` tetap menanjak untuk urutan rute baca meter Cater.
 */
class CustomerNumberService
{
    public function previewNextForJalur(Jalur $jalur): array
    {
        $maxUrutan = (int) Pelanggan::query()
            ->where('jalur_id', $jalur->id)
            ->max('urutan_jalur');

        $nextUrutan = $maxUrutan + 1;
        $sampleId = $this->generateUniqueForJalur($jalur->kode_jalur);

        return [
            'urutan_jalur' => $nextUrutan,
            'nomor_id_pelanggan' => $sampleId,
            'pattern_hint' => $this->prefixOf($jalur->kode_jalur) . 'XXXX (2 digit jalur + 4 digit acak)',
        ];
    }

    /**
     * Membuat pelanggan baru dalam transaksi DB terkunci untuk menjamin keunikan nomor ID berpola.
     */
    public function createCustomer(array $attributes): Pelanggan
    {
        return DB::transaction(function () use ($attributes): Pelanggan {
            /** @var Jalur $jalur */
            $jalur = Jalur::query()->lockForUpdate()->findOrFail($attributes['jalur_id']);

            $maxUrutan = (int) Pelanggan::query()
                ->where('jalur_id', $jalur->id)
                ->lockForUpdate()
                ->max('urutan_jalur');

            $nextUrutan = $maxUrutan + 1;
            $nomorId = $this->generateUniqueForJalur($jalur->kode_jalur);
            $nomorMeter = trim((string) ($attributes['nomor_meter'] ?? ''));

            return Pelanggan::create([
                'nomor_id_pelanggan' => $nomorId,
                'nomor_meter' => $nomorMeter !== '' ? $nomorMeter : ('WM-' . $nomorId),
                'jalur_id' => $jalur->id,
                'urutan_jalur' => $nextUrutan,
                'golongan_id' => $attributes['golongan_id'],
                'nama_lengkap' => $attributes['nama_lengkap'],
                'alamat' => $attributes['alamat'],
                'nomor_telepon' => $attributes['nomor_telepon'] ?? null,
                'stan_awal' => (int) ($attributes['stan_awal'] ?? 0),
                'status' => $attributes['status'] ?? 'aktif',
                'tanggal_bergabung' => ! empty($attributes['tanggal_bergabung'])
                    ? $attributes['tanggal_bergabung']
                    : now()->toDateString(),
            ]);
        });
    }

    public function generateUniqueForJalur(string $kodeJalur, array $excludeSet = []): string
    {
        $prefix = $this->prefixOf($kodeJalur);
        $existing = Pelanggan::query()
            ->where('nomor_id_pelanggan', 'like', $prefix . '%')
            ->pluck('nomor_id_pelanggan')
            ->flip()
            ->all();

        foreach ($excludeSet as $k => $v) {
            $existing[is_string($v) ? $v : (string) $k] = true;
        }

        // 4 digit acak 1000..9999 (9.000 kombinasi unik per jalur, bebas dari pola urut 0001..0999)
        for ($attempt = 0; $attempt < 400; $attempt++) {
            $suffix = (string) random_int(1000, 9999);
            $candidate = $prefix . $suffix;
            if (! isset($existing[$candidate])) {
                return $candidate;
            }
        }

        // Fallback deterministik acak penuh pada rentang 1000..9999 jika kepadatan jalur tinggi
        $pool = range(1000, 9999);
        shuffle($pool);
        foreach ($pool as $num) {
            $candidate = $prefix . $num;
            if (! isset($existing[$candidate])) {
                return $candidate;
            }
        }

        throw new RuntimeException("Kapasitas nomor pelanggan acak berpola pada jalur {$prefix} penuh.");
    }

    public function prefixOf(string $kodeJalur): string
    {
        $digits = preg_replace('/\D/', '', $kodeJalur) ?: '00';
        return substr(str_pad($digits, 2, '0', STR_PAD_LEFT), -2);
    }

    public function format(string $kodeJalur, int $urutan): string
    {
        $prefix = $this->prefixOf($kodeJalur);
        $seq = str_pad((string) $urutan, 4, '0', STR_PAD_LEFT);
        return $prefix . substr($seq, -4);
    }
}
