<?php

namespace App\Services;

use App\Models\BiayaLain;
use App\Models\Pelanggan;
use App\Models\PembacaanMeter;
use App\Models\PeriodePencatatan;
use App\Models\Tagihan;
use App\Models\VersiTarif;
use Carbon\Carbon;
use Illuminate\Support\Facades\DB;
use Illuminate\Validation\ValidationException;

/**
 * Engine penghitungan & pembentukan tagihan otomatis KP-SPAMS Tirta Tama.
 * Aturan baku: total = (pemakaian_m3 * tarif_per_m3) + biaya_abodemen (default Rp 5.000) + biaya_tambahan - subsidi.
 * Menyimpan snapshot tarif agar perubahan tarif masa depan tidak mengubah histori tagihan lama.
 */
class BillingService
{
    public function calculateComponents(int $pemakaianM3, VersiTarif $tarif): array
    {
        $usage = max(0, $pemakaianM3);
        $biayaPemakaian = $usage * (int) $tarif->tarif_per_m3;
        $biayaAbodemen = BiayaLain::resolveAbodemen((int) $tarif->golongan_id, (int) $tarif->biaya_abodemen);
        $biayaTambahan = (int) $tarif->biaya_admin + BiayaLain::resolveAdditionalBillFees((int) $tarif->golongan_id);
        $subsidi = (int) $tarif->subsidi;
        $total = max(0, $biayaPemakaian + $biayaAbodemen + $biayaTambahan - $subsidi);

        return [
            'pemakaian_m3' => $usage,
            'tarif_per_m3_snapshot' => (int) $tarif->tarif_per_m3,
            'biaya_pemakaian' => $biayaPemakaian,
            'biaya_abodemen' => $biayaAbodemen,
            'biaya_tambahan' => $biayaTambahan,
            'subsidi' => $subsidi,
            'total_tagihan' => $total,
        ];
    }

    /**
     * Mencatat pembacaan meter (idempotent via client_submission_id UUID) dan otomatis membentuk tagihan.
     */
    public function recordReadingAndGenerateBill(array $payload, int $caterId): array
    {
        return DB::transaction(function () use ($payload, $caterId): array {
            $submissionId = (string) $payload['client_submission_id'];

            // 1. Cek Idempotency: jika UUID pernah diproses, kembalikan record eksisting tanpa duplikasi
            $existing = PembacaanMeter::with(['tagihan', 'fotoMeter'])
                ->where('client_submission_id', $submissionId)
                ->first();

            if ($existing) {
                return [
                    'idempotent_replay' => true,
                    'reading' => $existing,
                    'bill' => $existing->tagihan,
                ];
            }

            /** @var Pelanggan $pelanggan */
            $pelanggan = Pelanggan::with('golongan.activeTarif')
                ->lockForUpdate()
                ->findOrFail($payload['pelanggan_id']);

            if ($pelanggan->status !== 'aktif') {
                $statusLabel = $pelanggan->status === 'putus_sementara' ? 'Putus Sementara' : 'Nonaktif';
                throw ValidationException::withMessages([
                    'pelanggan_id' => ["Pelanggan {$pelanggan->nomor_id_pelanggan} berstatus {$statusLabel} sehingga tidak dapat dilakukan pencatatan meter baru."],
                ]);
            }

            $periode = (string) $payload['periode'];

            // 1b. Validasi Periode Pencatatan yang dibuka oleh Admin (mendukung multi-periode terbuka)
            PeriodePencatatan::active(); // pastikan minimal ada 1 periode default bulan berjalan
            $targetPeriod = PeriodePencatatan::where('periode', $periode)->first();
            if (!$targetPeriod) {
                throw ValidationException::withMessages([
                    'periode' => ["Periode {$periode} belum dibuka oleh Admin. Pilih periode yang tersedia di aplikasi."],
                ]);
            }
            if (!$targetPeriod->isOpen()) {
                throw ValidationException::withMessages([
                    'periode' => ["Periode pencatatan {$targetPeriod->periode} sedang DITUTUP oleh Admin. Pencatatan meter baru tidak dapat dilakukan."],
                ]);
            }

            // 2. Cegah tagihan/pembacaan ganda pada periode yang sama
            $duplicatePeriod = PembacaanMeter::query()
                ->where('pelanggan_id', $pelanggan->id)
                ->where('periode', $periode)
                ->exists();

            if ($duplicatePeriod) {
                throw ValidationException::withMessages([
                    'periode' => ["Pelanggan {$pelanggan->nomor_id_pelanggan} sudah memiliki catatan meter pada periode {$periode}."],
                ]);
            }

            // 3. Tentukan stan_lalu dari pembacaan terakhir sebelum periode ini atau stan_awal pelanggan
            $lastReading = PembacaanMeter::query()
                ->where('pelanggan_id', $pelanggan->id)
                ->where('periode', '<', $periode)
                ->orderByDesc('periode')
                ->orderByDesc('id')
                ->first();

            $stanLalu = $lastReading ? (int) $lastReading->stan_kini : (int) $pelanggan->stan_awal;
            $stanKini = (int) $payload['stan_kini'];
            $tipe = (string) ($payload['tipe_pembacaan'] ?? 'normal');
            $catatan = $payload['catatan_pengecualian'] ?? null;

            // 4. Validasi angka meter turun sesuai Proposal Bab 2.6
            if ($stanKini < $stanLalu) {
                if ($tipe === 'normal') {
                    throw ValidationException::withMessages([
                        'stan_kini' => ["Angka stan kini ({$stanKini}) lebih kecil dari stan lalu ({$stanLalu}). Gunakan alur pengecualian atau pergantian meter dengan alasan jelas."],
                    ]);
                }
                if (trim((string) $catatan) === '') {
                    throw ValidationException::withMessages([
                        'catatan_pengecualian' => ['Catatan/alasan wajib diisi untuk pembacaan pengecualian atau pergantian meter.'],
                    ]);
                }
                $pemakaian = $tipe === 'pergantian_meter' ? $stanKini : 0;
                $statusValidasi = 'butuh_tinjauan';
            } else {
                $pemakaian = $stanKini - $stanLalu;
                $statusValidasi = $tipe === 'normal' ? 'tervalidasi' : 'butuh_tinjauan';
            }

            // 5. Ambil versi tarif aktif golongan pelanggan
            /** @var VersiTarif|null $tarif */
            $tarif = $pelanggan->golongan?->activeTarif;
            if (!$tarif) {
                throw ValidationException::withMessages([
                    'golongan' => ['Versi tarif aktif untuk golongan pelanggan ini belum ditetapkan oleh Admin/Pimpinan.'],
                ]);
            }

            $reading = PembacaanMeter::create([
                'client_submission_id' => $submissionId,
                'pelanggan_id' => $pelanggan->id,
                'cater_id' => $caterId,
                'periode' => $periode,
                'tanggal_baca' => isset($payload['tanggal_baca'])
                    ? Carbon::parse($payload['tanggal_baca'])
                    : now(),
                'stan_lalu' => $stanLalu,
                'stan_kini' => $stanKini,
                'pemakaian_m3' => $pemakaian,
                'tipe_pembacaan' => $tipe,
                'catatan_pengecualian' => $catatan,
                'status_validasi' => $statusValidasi,
            ]);

            $components = $this->calculateComponents($pemakaian, $tarif);
            $periodCompact = str_replace('-', '', $periode);
            $nomorTagihan = sprintf('TGH-%s-%s', $periodCompact, $pelanggan->nomor_id_pelanggan);

            $jatuhTempo = $targetPeriod->resolveJatuhTempoDate();

            $bill = Tagihan::create([
                'nomor_tagihan' => $nomorTagihan,
                'pelanggan_id' => $pelanggan->id,
                'pembacaan_meter_id' => $reading->id,
                'versi_tarif_id' => $tarif->id,
                'periode' => $periode,
                'pemakaian_m3' => $components['pemakaian_m3'],
                'tarif_per_m3_snapshot' => $components['tarif_per_m3_snapshot'],
                'biaya_pemakaian' => $components['biaya_pemakaian'],
                'biaya_abodemen' => $components['biaya_abodemen'],
                'biaya_tambahan' => $components['biaya_tambahan'],
                'subsidi' => $components['subsidi'],
                'total_tagihan' => $components['total_tagihan'],
                'status' => 'belum_bayar',
                'jatuh_tempo' => $jatuhTempo,
            ]);

            return [
                'idempotent_replay' => false,
                'reading' => $reading->load('fotoMeter'),
                'bill' => $bill,
            ];
        });
    }
}
