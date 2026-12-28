<?php

namespace App\Services;

use App\Models\Jalur;
use App\Models\Pelanggan;
use Illuminate\Support\Facades\DB;
use RuntimeException;

/**
 * Generator atomik Nomor ID Pelanggan 6 digit:
 * <2 digit kode_jalur><4 digit urutan_pelanggan> (contoh: 010001, 020001, 030152).
 */
class CustomerNumberService
{
    public function previewNextForJalur(Jalur $jalur): array
    {
        $maxUrutan = (int) Pelanggan::query()
            ->where('jalur_id', $jalur->id)
            ->max('urutan_jalur');

        $nextUrutan = $maxUrutan + 1;
        if ($nextUrutan > 9999) {
            throw new RuntimeException("Kapasitas nomor pelanggan pada jalur {$jalur->kode_jalur} telah mencapai batas maksimal (9999).");
        }

        return [
            'urutan_jalur' => $nextUrutan,
            'nomor_id_pelanggan' => $this->format($jalur->kode_jalur, $nextUrutan),
        ];
    }

    /**
     * Membuat pelanggan baru dalam transaksi DB terkunci untuk mencegah race condition nomor ID.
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
            if ($nextUrutan > 9999) {
                throw new RuntimeException("Kapasitas nomor pelanggan pada jalur {$jalur->kode_jalur} penuh.");
            }

            $nomorId = $this->format($jalur->kode_jalur, $nextUrutan);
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

    public function format(string $kodeJalur, int $urutan): string
    {
        $prefix = str_pad(preg_replace('/\D/', '', $kodeJalur) ?: '00', 2, '0', STR_PAD_LEFT);
        $seq = str_pad((string) $urutan, 4, '0', STR_PAD_LEFT);
        return substr($prefix, -2) . substr($seq, -4);
    }
}
