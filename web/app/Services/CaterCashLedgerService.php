<?php

namespace App\Services;

use App\Models\Pembayaran;
use App\Models\PeriodePencatatan;
use App\Models\Role;
use App\Models\SetoranCater;
use App\Models\SetoranCaterAlokasi;
use App\Models\Tagihan;
use App\Models\User;
use App\Notifications\SetoranPartialAlertNotification;
use DomainException;
use Illuminate\Http\Request;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Notification;

/**
 * Buku Besar Kas Cater (Ledger) dengan Alokasi Otomatis FIFO Lintas Periode
 * dan Prioritas Tagihan Terkecil Lebih Dahulu (Smallest-First) di Dalam Setiap Periode.
 *
 * Prinsip Akuntansi KP-SPAMS Tirta Tama:
 * - Kewajiban Cater per periode = SUM(pembayaran.nominal_bayar) kanal 'tunai_cater' (tidak dibatalkan).
 * - Sudah Disetor per periode   = SUM(setoran_cater_alokasi.nominal_dialokasikan) pada periode tersebut.
 * - Sisa Kewajiban per periode  = max(0, Kewajiban - Sudah Disetor).
 * - Saat Bendahara mencatat uang fisik masuk (mis. Rp 1.746.000), alokasi berjalan FIFO dari periode tertua.
 * - Di dalam setiap periode terdampak (baik lunas 100% maupun parsial), dana disetor mencukupi pembayaran
 *   bernominal terkecil lebih dahulu (nominal_bayar ASC, id ASC):
 *     * 'tercukupi' : pembayaran penuh tercukupi -> naik ke 'masuk_kas' dan tagihan -> 'lunas'.
 *     * 'sebagian'  : pembayaran tertutup sebagian -> tetap 'diterima_petugas' / 'menunggu_verifikasi_setoran'.
 *     * 'belum'     : belum tertutup -> tetap 'diterima_petugas' / 'menunggu_verifikasi_setoran'.
 * - Kas Riil Bendahara tetap cash-basis tepat sebesar uang fisik yang diterima (SUM alokasi setoran).
 */
class CaterCashLedgerService
{
    public function getCaterSummary(int $caterId, ?string $activePeriode = null): array
    {
        $activePeriode = $activePeriode ?: PeriodePencatatan::active()->periode;

        // 1. Agregasi penerimaan tunai Cater per periode tagihan (tidak dibatalkan)
        $receivedRows = DB::table('pembayaran')
            ->join('tagihan', 'tagihan.id', '=', 'pembayaran.tagihan_id')
            ->where('pembayaran.diterima_oleh', $caterId)
            ->where('pembayaran.kanal_bayar', 'tunai_cater')
            ->where('pembayaran.status_dana', '!=', 'dibatalkan')
            ->groupBy('tagihan.periode')
            ->selectRaw('tagihan.periode, COUNT(pembayaran.id) as jumlah_transaksi, COALESCE(SUM(pembayaran.nominal_bayar), 0) as total_diterima')
            ->get()
            ->keyBy('periode');

        // 2. Agregasi setoran yang sudah dialokasikan ke tiap periode (abaikan yang dibatalkan Pimpinan)
        $allocatedRows = DB::table('setoran_cater_alokasi')
            ->join('setoran_cater', 'setoran_cater.id', '=', 'setoran_cater_alokasi.setoran_cater_id')
            ->where('setoran_cater.cater_id', $caterId)
            ->where('setoran_cater.status', '!=', 'dibatalkan')
            ->groupBy('setoran_cater_alokasi.periode')
            ->selectRaw('setoran_cater_alokasi.periode, COALESCE(SUM(setoran_cater_alokasi.nominal_dialokasikan), 0) as total_disetor')
            ->get()
            ->keyBy('periode');

        $allPeriods = $receivedRows->keys()
            ->merge($allocatedRows->keys())
            ->unique()
            ->sort()
            ->values();

        // Tentukan periode acuan efektif:
        // Jika Cater memiliki sisa kewajiban pada periode yang lebih baru dari $activePeriode
        // (mis. Admin membuka bulan depan lebih awal), jadikan periode tertingginya sebagai "Periode Ini"
        // agar seluruh periode lebih lama otomatis masuk "Periode Sebelumnya" dan tidak pernah hilang (Rp 0).
        $latestUnpaidPeriod = null;
        foreach ($allPeriods as $p) {
            $d = (int) ($receivedRows->get($p)->total_diterima ?? 0);
            $s = (int) ($allocatedRows->get($p)->total_disetor ?? 0);
            if ($d - $s > 0) {
                $latestUnpaidPeriod = $p;
            }
        }
        $effectivePeriode = ($latestUnpaidPeriod !== null && $latestUnpaidPeriod > $activePeriode)
            ? $latestUnpaidPeriod
            : $activePeriode;

        $rincian = [];
        $sisaPeriodeIni = 0;
        $transaksiPeriodeIni = 0;
        $sisaPeriodeSebelumnya = 0;
        $periodeSebelumnyaCount = 0;
        $totalSisa = 0;
        $totalDiterimaAll = 0;
        $totalDisetorAll = 0;
        $periodeTertuaMenunggak = null;

        foreach ($allPeriods as $periode) {
            $rec = $receivedRows->get($periode);
            $alloc = $allocatedRows->get($periode);

            $diterima = (int) ($rec->total_diterima ?? 0);
            $disetor = (int) ($alloc->total_disetor ?? 0);
            $jumlahTx = (int) ($rec->jumlah_transaksi ?? 0);
            $sisa = max(0, $diterima - $disetor);

            $status = 'lunas';
            if ($sisa > 0 && $disetor > 0) {
                $status = 'parsial';
            } elseif ($sisa > 0) {
                $status = 'belum_disetor';
            }

            $rincian[] = [
                'periode' => $periode,
                'jumlah_transaksi' => $jumlahTx,
                'total_diterima_cater' => $diterima,
                'total_sudah_disetor' => $disetor,
                'sisa_kewajiban' => $sisa,
                'status' => $status,
                'is_periode_sebelumnya' => $periode < $effectivePeriode,
                'is_periode_ini' => $periode === $effectivePeriode,
            ];

            $totalDiterimaAll += $diterima;
            $totalDisetorAll += $disetor;
            $totalSisa += $sisa;

            if ($periode === $effectivePeriode) {
                $sisaPeriodeIni += $sisa;
                $transaksiPeriodeIni += $jumlahTx;
            } elseif ($sisa > 0) {
                $sisaPeriodeSebelumnya += $sisa;
                $periodeSebelumnyaCount++;
                if ($periodeTertuaMenunggak === null) {
                    $periodeTertuaMenunggak = $periode;
                }
            }
        }

        return [
            'cater_id' => $caterId,
            'periode_aktif' => $effectivePeriode,
            'sisa_periode_ini' => $sisaPeriodeIni,
            'transaksi_periode_ini' => $transaksiPeriodeIni,
            'sisa_periode_sebelumnya' => $sisaPeriodeSebelumnya,
            'jumlah_periode_sebelumnya_menunggak' => $periodeSebelumnyaCount,
            'total_sisa_belum_disetor' => $totalSisa,
            'total_diterima_all_time' => $totalDiterimaAll,
            'total_sudah_disetor_all_time' => $totalDisetorAll,
            'periode_tertua_menunggak' => $periodeTertuaMenunggak,
            'has_tunggakan_lama' => $sisaPeriodeSebelumnya > 0,
            'rincian_per_periode' => $rincian,
        ];
    }

    /**
     * Menghitung peta kecukupan setoran per pembayaran pada satu periode berdasarkan
     * urutan tagihan bernominal terkecil lebih dahulu (nominal_bayar ASC, id ASC).
     *
     * @param  Collection<int, Pembayaran>  $payments
     * @return array<int, array{coverage_status: string, nominal_tercukupi: int, sisa_belum_tercukupi: int}>
     */
    public function computePaymentCoverageMap(Collection $payments, int $totalDisetor): array
    {
        $remaining = max(0, $totalDisetor);
        $sorted = $payments
            ->sort(fn (Pembayaran $a, Pembayaran $b) => ((int) $a->nominal_bayar <=> (int) $b->nominal_bayar) ?: ($a->id <=> $b->id))
            ->values();

        $map = [];
        foreach ($sorted as $pay) {
            $nominal = (int) $pay->nominal_bayar;
            if ($nominal <= 0 || $remaining >= $nominal) {
                $covered = $nominal;
                $status = 'tercukupi';
                $remaining = max(0, $remaining - $nominal);
            } elseif ($remaining > 0) {
                $covered = $remaining;
                $status = 'sebagian';
                $remaining = 0;
            } else {
                $covered = 0;
                $status = 'belum';
            }

            $map[$pay->id] = [
                'coverage_status' => $status,
                'nominal_tercukupi' => $covered,
                'sisa_belum_tercukupi' => max(0, $nominal - $covered),
            ];
        }

        return $map;
    }

    /**
     * Menyinkronkan status_dana pembayaran & status tagihan dalam satu periode berdasarkan
     * total setoran sah (alokasi non-batal) dengan prioritas tagihan terkecil lebih dahulu.
     */
    public function syncPeriodPaymentCoverage(int $caterId, string $periode, ?int $fallbackSetoranId = null): void
    {
        $totalDisetor = (int) DB::table('setoran_cater_alokasi')
            ->join('setoran_cater', 'setoran_cater.id', '=', 'setoran_cater_alokasi.setoran_cater_id')
            ->where('setoran_cater.cater_id', $caterId)
            ->where('setoran_cater.status', '!=', 'dibatalkan')
            ->where('setoran_cater_alokasi.periode', $periode)
            ->sum('setoran_cater_alokasi.nominal_dialokasikan');

        $payments = Pembayaran::query()
            ->where('diterima_oleh', $caterId)
            ->where('kanal_bayar', 'tunai_cater')
            ->where('status_dana', '!=', 'dibatalkan')
            ->whereHas('tagihan', fn ($q) => $q->where('periode', $periode))
            ->orderBy('nominal_bayar')
            ->orderBy('id')
            ->get();

        if ($payments->isEmpty()) {
            return;
        }

        $latestValidSetoranId = $fallbackSetoranId ?? SetoranCaterAlokasi::query()
            ->where('periode', $periode)
            ->whereHas('setoran', fn ($q) => $q->where('cater_id', $caterId)->where('status', '!=', 'dibatalkan'))
            ->latest('id')
            ->value('setoran_cater_id');

        $cancelledSetoranIds = SetoranCater::query()
            ->where('cater_id', $caterId)
            ->where('status', 'dibatalkan')
            ->pluck('id')
            ->all();

        $coverageMap = $this->computePaymentCoverageMap($payments, $totalDisetor);

        $coveredPayIds = [];
        $coveredNeedsSetoranId = [];
        $coveredTagihanIds = [];
        $uncoveredPayIds = [];
        $uncoveredTagihanIds = [];

        foreach ($payments as $pay) {
            $cov = $coverageMap[$pay->id];
            if ($cov['coverage_status'] === 'tercukupi') {
                $coveredPayIds[] = $pay->id;
                $coveredTagihanIds[] = $pay->tagihan_id;
                $currentSetoranId = $pay->setoran_cater_id;
                if ($currentSetoranId === null || in_array($currentSetoranId, $cancelledSetoranIds, true)) {
                    $coveredNeedsSetoranId[] = $pay->id;
                }
            } else {
                $uncoveredPayIds[] = $pay->id;
                $uncoveredTagihanIds[] = $pay->tagihan_id;
            }
        }

        if (! empty($coveredPayIds)) {
            Pembayaran::whereIn('id', $coveredPayIds)
                ->where('status_dana', '!=', 'masuk_kas')
                ->update(['status_dana' => 'masuk_kas']);

            if (! empty($coveredNeedsSetoranId) && $latestValidSetoranId !== null) {
                Pembayaran::whereIn('id', $coveredNeedsSetoranId)
                    ->update(['setoran_cater_id' => $latestValidSetoranId]);
            }

            Tagihan::whereIn('id', array_values(array_unique($coveredTagihanIds)))
                ->where('status', 'menunggu_verifikasi_setoran')
                ->update(['status' => 'lunas']);
        }

        if (! empty($uncoveredPayIds)) {
            Pembayaran::whereIn('id', $uncoveredPayIds)
                ->where('status_dana', 'masuk_kas')
                ->update([
                    'status_dana' => 'diterima_petugas',
                    'setoran_cater_id' => null,
                ]);

            Tagihan::whereIn('id', array_values(array_unique($uncoveredTagihanIds)))
                ->where('status', 'lunas')
                ->update(['status' => 'menunggu_verifikasi_setoran']);
        }
    }

    /**
     * Sinkronisasi massal seluruh Cater & periode yang memiliki alokasi setoran aktif
     * (digunakan pada migrasi pembaruan logika smallest-first untuk data produksi existing).
     */
    public function syncAllCatersPaymentCoverage(): void
    {
        $pairs = DB::table('setoran_cater_alokasi')
            ->join('setoran_cater', 'setoran_cater.id', '=', 'setoran_cater_alokasi.setoran_cater_id')
            ->where('setoran_cater.status', '!=', 'dibatalkan')
            ->select('setoran_cater.cater_id', 'setoran_cater_alokasi.periode')
            ->distinct()
            ->get();

        foreach ($pairs as $pair) {
            $this->syncPeriodPaymentCoverage((int) $pair->cater_id, (string) $pair->periode);
        }
    }

    /**
     * Simulasi pembagian FIFO dari periode paling lama tanpa mengubah database.
     */
    public function previewFifoAllocation(int $caterId, int $nominalFisik, ?string $activePeriode = null): array
    {
        $summary = $this->getCaterSummary($caterId, $activePeriode);
        $totalSisa = (int) $summary['total_sisa_belum_disetor'];

        $remaining = max(0, $nominalFisik);
        $allocations = [];

        foreach ($summary['rincian_per_periode'] as $row) {
            if ($row['sisa_kewajiban'] <= 0 || $remaining <= 0) {
                continue;
            }
            $applied = min($remaining, (int) $row['sisa_kewajiban']);
            $sisaSesudah = (int) $row['sisa_kewajiban'] - $applied;
            $allocations[] = [
                'periode' => $row['periode'],
                'sisa_sebelum' => (int) $row['sisa_kewajiban'],
                'nominal_dialokasikan' => $applied,
                'sisa_sesudah' => $sisaSesudah,
                'status_sesudah' => $sisaSesudah === 0 ? 'lunas' : 'parsial',
            ];
            $remaining -= $applied;
        }

        return [
            'total_sisa_sebelum' => $totalSisa,
            'nominal_fisik' => $nominalFisik,
            'sisa_sesudah' => max(0, $totalSisa - $nominalFisik),
            'kelebihan' => max(0, $nominalFisik - $totalSisa),
            'valid' => $nominalFisik > 0 && $nominalFisik <= $totalSisa,
            'allocations' => $allocations,
        ];
    }

    /**
     * Mencatat setoran fisik dari Cater ke Bendahara secara atomik dengan alokasi FIFO.
     */
    public function recordDeposit(
        User $cater,
        User $bendahara,
        int $nominalFisik,
        ?string $catatan = null,
        ?Request $request = null,
        ?string $activePeriode = null,
    ): SetoranCater {
        if ($nominalFisik <= 0) {
            throw new DomainException('Nominal uang fisik diterima harus lebih besar dari Rp 0.');
        }

        $activePeriode = $activePeriode ?: PeriodePencatatan::active()->periode;

        $setoran = DB::transaction(function () use ($cater, $bendahara, $nominalFisik, $catatan, $activePeriode): SetoranCater {
            // Kunci seluruh pembayaran tunai milik Cater yang aktif (mencegah race condition saat alokasi smallest-first)
            Pembayaran::query()
                ->where('diterima_oleh', $cater->id)
                ->where('kanal_bayar', 'tunai_cater')
                ->where('status_dana', '!=', 'dibatalkan')
                ->lockForUpdate()
                ->get();

            $preview = $this->previewFifoAllocation($cater->id, $nominalFisik, $activePeriode);
            $totalSisaSebelum = (int) $preview['total_sisa_sebelum'];

            if ($totalSisaSebelum <= 0) {
                throw new DomainException("Petugas {$cater->name} tidak memiliki sisa kas yang perlu disetorkan.");
            }

            if ($nominalFisik > $totalSisaSebelum) {
                $lebih = number_format($nominalFisik - $totalSisaSebelum, 0, ',', '.');
                throw new DomainException(
                    "Nominal fisik melebihi catatan sistem sebesar Rp {$lebih}. Minta petugas {$cater->name} menekan Sync di aplikasi Android terlebih dahulu agar transaksi offline masuk ke server."
                );
            }

            $sisaSesudah = (int) $preview['sisa_sesudah'];
            $allocations = $preview['allocations'];
            $targetPeriode = $allocations[0]['periode'] ?? $activePeriode;

            // Hitung jumlah transaksi yang terlibat pada periode yang tertutup/dialokasikan
            $affectedPeriods = collect($allocations)->pluck('periode')->all();
            $closedPeriods = collect($allocations)
                ->where('status_sesudah', 'lunas')
                ->pluck('periode')
                ->all();

            $txCount = (int) DB::table('pembayaran')
                ->join('tagihan', 'tagihan.id', '=', 'pembayaran.tagihan_id')
                ->where('pembayaran.diterima_oleh', $cater->id)
                ->where('pembayaran.kanal_bayar', 'tunai_cater')
                ->where('pembayaran.status_dana', 'diterima_petugas')
                ->whereIn('tagihan.periode', $affectedPeriods)
                ->count();

            $kodeSetoran = sprintf(
                'STR-%s-%02d-%s',
                str_replace('-', '', $activePeriode),
                $cater->id,
                strtoupper(substr(bin2hex(random_bytes(3)), 0, 5))
            );

            $setoran = SetoranCater::create([
                'kode_setoran' => $kodeSetoran,
                'cater_id' => $cater->id,
                'bendahara_id' => $bendahara->id,
                'periode' => $targetPeriode,
                'jumlah_transaksi' => $txCount,
                'total_nominal_sistem' => $totalSisaSebelum,
                'total_nominal_fisik' => $nominalFisik,
                'selisih' => $nominalFisik - $totalSisaSebelum,
                'sisa_sebelum_setor' => $totalSisaSebelum,
                'sisa_sesudah_setor' => $sisaSesudah,
                'mode_alokasi' => 'fifo',
                'tanggal_serah_terima' => now(),
                'status' => $sisaSesudah === 0 ? 'masuk_kas' : 'parsial',
                'catatan' => $catatan,
            ]);

            foreach ($allocations as $al) {
                SetoranCaterAlokasi::create([
                    'setoran_cater_id' => $setoran->id,
                    'periode' => $al['periode'],
                    'nominal_dialokasikan' => $al['nominal_dialokasikan'],
                    'status_periode_sesudah' => $al['status_sesudah'],
                ]);
            }

            // Sinkronkan pelunasan per transaksi pada seluruh periode terdampak (baik penuh maupun parsial)
            // dengan prioritas tagihan bernominal terkecil lebih dahulu -> langsung masuk_kas & lunas jika tercukupi.
            foreach ($affectedPeriods as $per) {
                $this->syncPeriodPaymentCoverage($cater->id, $per, $setoran->id);
            }

            // Sinkronkan riwayat alokasi & setoran parsial sebelumnya pada periode yang kini sudah 100% lunas
            if (! empty($closedPeriods)) {
                SetoranCaterAlokasi::query()
                    ->whereIn('periode', $closedPeriods)
                    ->where('status_periode_sesudah', 'parsial')
                    ->whereHas('setoran', fn ($q) => $q->where('cater_id', $cater->id)->where('status', '!=', 'dibatalkan'))
                    ->update(['status_periode_sesudah' => 'lunas']);

                SetoranCater::query()
                    ->where('cater_id', $cater->id)
                    ->where('status', 'parsial')
                    ->whereDoesntHave('alokasi', fn ($q) => $q->where('status_periode_sesudah', 'parsial'))
                    ->update(['status' => 'masuk_kas']);
            }

            if ($sisaSesudah === 0) {
                SetoranCater::query()
                    ->where('cater_id', $cater->id)
                    ->where('status', 'parsial')
                    ->update(['status' => 'masuk_kas']);
            }

            return $setoran->load('alokasi', 'bendahara', 'cater');
        });

        AuditLogger::log('bendahara_verify_setoran_fifo', $bendahara->id, 'setoran_cater', $setoran->id, [
            'kode_setoran' => $setoran->kode_setoran,
            'cater_id' => $cater->id,
            'nominal_fisik' => $nominalFisik,
            'sisa_sebelum' => $setoran->sisa_sebelum_setor,
            'sisa_sesudah' => $setoran->sisa_sesudah_setor,
            'status' => $setoran->status,
            'alokasi' => $setoran->alokasi->map(fn ($a) => [
                'periode' => $a->periode,
                'nominal' => $a->nominal_dialokasikan,
                'status' => $a->status_periode_sesudah,
            ])->all(),
        ], $request);

        // Jika masih menyisakan kurang setor / tanggungan kas, kirim notifikasi ke Pimpinan (Ketua)
        if ($setoran->sisa_sesudah_setor > 0) {
            $pimpinanUsers = User::withRole(Role::PIMPINAN)
                ->where('is_active', true)
                ->get();
            if ($pimpinanUsers->isNotEmpty()) {
                Notification::send($pimpinanUsers, new SetoranPartialAlertNotification($setoran, $cater, $bendahara));
            }
        }

        return $setoran;
    }

    /**
     * Rincian klik-per-bulan di Panel Bendahara:
     * Menampilkan 3 daftar pelanggan pada jalur Cater di periode tersebut:
     * 1) Sudah Bayar ke Cater, 2) Belum Bayar / Menunggak, 3) Lunas via Bendahara / Midtrans.
     */
    public function getPeriodCustomerBreakdown(int $caterId, string $periode): array
    {
        $cater = User::findOrFail($caterId);
        $summary = $this->getCaterSummary($caterId, $periode);
        $periodRow = collect($summary['rincian_per_periode'])->firstWhere('periode', $periode) ?? [
            'periode' => $periode,
            'jumlah_transaksi' => 0,
            'total_diterima_cater' => 0,
            'total_sudah_disetor' => 0,
            'sisa_kewajiban' => 0,
            'status' => 'lunas',
        ];

        // Transaksi tunai yang diterima Cater ini pada periode tersebut (diurutkan terkecil lebih dahulu)
        $sudahBayarCater = Pembayaran::with([
            'tagihan.pelanggan.jalur',
            'tagihan.pelanggan.golongan',
            'tagihan.pembacaanMeter.fotoMeter',
            'setoranCater',
        ])
            ->where('diterima_oleh', $caterId)
            ->where('kanal_bayar', 'tunai_cater')
            ->where('status_dana', '!=', 'dibatalkan')
            ->whereHas('tagihan', fn ($q) => $q->where('periode', $periode))
            ->orderBy('nominal_bayar')
            ->orderBy('id')
            ->get();

        $coverageMap = $this->computePaymentCoverageMap(
            $sudahBayarCater,
            (int) ($periodRow['total_sudah_disetor'] ?? 0)
        );
        foreach ($sudahBayarCater as $pay) {
            $cov = $coverageMap[$pay->id] ?? [
                'coverage_status' => 'belum',
                'nominal_tercukupi' => 0,
                'sisa_belum_tercukupi' => (int) $pay->nominal_bayar,
            ];
            $pay->setAttribute('coverage_status', $cov['coverage_status']);
            $pay->setAttribute('nominal_tercukupi', $cov['nominal_tercukupi']);
            $pay->setAttribute('sisa_belum_tercukupi', $cov['sisa_belum_tercukupi']);
        }

        // Kumpulkan jalur aktif Cater + jalur dari pembayaran historisnya di periode itu (aman saat mutasi jalur)
        $jalurIds = collect($cater->activeJalurIds())
            ->merge($sudahBayarCater->map(fn ($p) => $p->tagihan?->pelanggan?->jalur_id)->filter())
            ->unique()
            ->values()
            ->all();

        $belumBayar = empty($jalurIds)
            ? collect()
            : Tagihan::with(['pelanggan.jalur', 'pelanggan.golongan', 'pembacaanMeter.fotoMeter'])
                ->where('periode', $periode)
                ->where('status', 'belum_bayar')
                ->whereHas('pelanggan', fn ($q) => $q->whereIn('jalur_id', $jalurIds))
                ->orderBy('id')
                ->get();

        $paidByThisCaterTagihanIds = $sudahBayarCater->pluck('tagihan_id')->all();

        $lunasKanalLain = empty($jalurIds)
            ? collect()
            : Tagihan::with([
                'pelanggan.jalur',
                'pelanggan.golongan',
                'pembayaran' => fn ($q) => $q->where('status_dana', '!=', 'dibatalkan')->with('penerima'),
            ])
                ->where('periode', $periode)
                ->whereIn('status', ['lunas', 'menunggu_verifikasi_setoran'])
                ->whereNotIn('id', $paidByThisCaterTagihanIds)
                ->whereHas('pelanggan', fn ($q) => $q->whereIn('jalur_id', $jalurIds))
                ->orderBy('id')
                ->get();

        $alokasiHistory = SetoranCaterAlokasi::with(['setoran.bendahara'])
            ->where('periode', $periode)
            ->whereHas('setoran', fn ($q) => $q->where('cater_id', $caterId))
            ->latest('id')
            ->get();

        return [
            'cater' => $cater,
            'periode' => $periode,
            'period_summary' => $periodRow,
            'sudah_bayar_cater' => $sudahBayarCater,
            'belum_bayar' => $belumBayar,
            'lunas_kanal_lain' => $lunasKanalLain,
            'alokasi_history' => $alokasiHistory,
        ];
    }

    /**
     * Daftar seluruh Cater yang aktif ATAU masih memiliki saldo belum disetor / riwayat setoran.
     */
    public function getAllCatersOverview(?string $activePeriode = null): Collection
    {
        $activePeriode = $activePeriode ?: PeriodePencatatan::active()->periode;

        $caterIdsWithCash = Pembayaran::query()
            ->where('kanal_bayar', 'tunai_cater')
            ->where('status_dana', '!=', 'dibatalkan')
            ->whereNotNull('diterima_oleh')
            ->distinct()
            ->pluck('diterima_oleh');

        $caters = User::with(['role', 'roles', 'penugasanCater' => fn ($q) => $q->where('is_active', true)->with('jalur')])
            ->where(function ($q) use ($caterIdsWithCash) {
                $q->withRole(Role::CATER)
                    ->orWhereIn('id', $caterIdsWithCash);
            })
            ->orderBy('id')
            ->get();

        return $caters->map(function (User $cater) use ($activePeriode) {
            $summary = $this->getCaterSummary($cater->id, $activePeriode);
            $lastSetoran = SetoranCater::where('cater_id', $cater->id)->latest('id')->first();

            return [
                'cater' => $cater,
                'jalur_labels' => $cater->penugasanCater
                    ->map(fn ($p) => $p->jalur ? 'Jalur ' . $p->jalur->kode_jalur : null)
                    ->filter()
                    ->values()
                    ->all(),
                'summary' => $summary,
                'last_setoran' => $lastSetoran,
            ];
        });
    }

    /**
     * Membatalkan (rollback) setoran Bendahara setelah disetujui Pimpinan (Ketua) secara atomik.
     * Menandai setoran -> 'dibatalkan' dan membuka kembali status pembayaran/tagihan pada periode
     * yang tidak lagi tertutup penuh oleh setoran sah lainnya.
     */
    public function rollbackDeposit(
        SetoranCater $setoran,
        User $pimpinan,
        string $catatan,
        ?Request $request = null,
    ): SetoranCater {
        if ($setoran->status === 'dibatalkan') {
            throw new DomainException("Setoran {$setoran->kode_setoran} sudah dibatalkan sebelumnya.");
        }

        return DB::transaction(function () use ($setoran, $pimpinan, $catatan, $request): SetoranCater {
            /** @var SetoranCater $locked */
            $locked = SetoranCater::with('alokasi')->lockForUpdate()->findOrFail($setoran->id);
            if ($locked->status === 'dibatalkan') {
                throw new DomainException("Setoran {$locked->kode_setoran} sudah dibatalkan sebelumnya.");
            }

            $affectedPeriods = $locked->alokasi->pluck('periode')->unique()->values()->all();
            $caterId = (int) $locked->cater_id;

            // 1. Tandai setoran sebagai dibatalkan
            $locked->update([
                'status' => 'dibatalkan',
                'catatan' => trim(($locked->catatan ? $locked->catatan . ' | ' : '') . '[DIBATALKAN PIMPINAN: ' . $catatan . ']'),
            ]);

            // 2. Hitung ulang kecukupan smallest-first pada tiap periode terdampak tanpa setoran yang dibatalkan
            foreach ($affectedPeriods as $per) {
                $this->syncPeriodPaymentCoverage($caterId, $per, null);
            }

            AuditLogger::log('pimpinan_rollback_setoran', $pimpinan->id, 'setoran_cater', $locked->id, [
                'kode_setoran' => $locked->kode_setoran,
                'cater_id' => $caterId,
                'nominal_fisik' => (int) $locked->total_nominal_fisik,
                'affected_periods' => $affectedPeriods,
                'catatan_pimpinan' => $catatan,
            ], $request);

            return $locked->fresh();
        });
    }

    /**
     * Mengubah nominal fisik setoran Cater secara langsung tanpa menunggu ACC Pimpinan
     * (khusus Admin+Pimpinan atau bila Admin mengaktifkan toggle `skip_setoran_approval`).
     * Alokasi FIFO lintas periode & kecukupan smallest-first dihitung ulang secara atomik.
     */
    public function adjustDeposit(
        SetoranCater $setoran,
        User $actor,
        int $newNominalFisik,
        string $catatan,
        ?Request $request = null,
        ?string $activePeriode = null,
    ): SetoranCater {
        if ($newNominalFisik <= 0) {
            throw new DomainException('Nominal fisik baru harus lebih besar dari Rp 0.');
        }

        if ($setoran->status === 'dibatalkan') {
            throw new DomainException("Setoran {$setoran->kode_setoran} sudah dibatalkan sehingga tidak dapat diubah.");
        }

        $activePeriode = $activePeriode ?: PeriodePencatatan::active()->periode;

        return DB::transaction(function () use ($setoran, $actor, $newNominalFisik, $catatan, $request, $activePeriode): SetoranCater {
            /** @var SetoranCater $locked */
            $locked = SetoranCater::with('alokasi')->lockForUpdate()->findOrFail($setoran->id);
            if ($locked->status === 'dibatalkan') {
                throw new DomainException("Setoran {$locked->kode_setoran} sudah dibatalkan.");
            }

            $caterId = (int) $locked->cater_id;
            $oldNominal = (int) $locked->total_nominal_fisik;
            $oldPeriods = $locked->alokasi->pluck('periode')->unique()->values()->all();

            // Kunci seluruh pembayaran tunai milik Cater
            Pembayaran::query()
                ->where('diterima_oleh', $caterId)
                ->where('kanal_bayar', 'tunai_cater')
                ->where('status_dana', '!=', 'dibatalkan')
                ->lockForUpdate()
                ->get();

            // Hapus alokasi lama milik setoran ini sementara untuk menghitung ulang sisa kewajiban bersih
            SetoranCaterAlokasi::where('setoran_cater_id', $locked->id)->delete();

            $preview = $this->previewFifoAllocation($caterId, $newNominalFisik, $activePeriode);
            $sisaSebelum = (int) $preview['total_sisa_sebelum'];

            if ($newNominalFisik > $sisaSebelum) {
                $lebih = number_format($newNominalFisik - $sisaSebelum, 0, ',', '.');
                throw new DomainException(
                    "Nominal baru melebihi total kewajiban tersisa Cater sebesar Rp {$lebih} (maks. Rp " . number_format($sisaSebelum, 0, ',', '.') . ').'
                );
            }

            $sisaSesudah = (int) $preview['sisa_sesudah'];
            $allocations = $preview['allocations'];
            $newPeriods = collect($allocations)->pluck('periode')->unique()->values()->all();
            $targetPeriode = $allocations[0]['periode'] ?? $locked->periode;

            foreach ($allocations as $al) {
                SetoranCaterAlokasi::create([
                    'setoran_cater_id' => $locked->id,
                    'periode' => $al['periode'],
                    'nominal_dialokasikan' => $al['nominal_dialokasikan'],
                    'status_periode_sesudah' => $al['status_sesudah'],
                ]);
            }

            $locked->update([
                'periode' => $targetPeriode,
                'total_nominal_sistem' => $sisaSebelum,
                'total_nominal_fisik' => $newNominalFisik,
                'selisih' => $newNominalFisik - $sisaSebelum,
                'sisa_sebelum_setor' => $sisaSebelum,
                'sisa_sesudah_setor' => $sisaSesudah,
                'status' => $sisaSesudah === 0 ? 'masuk_kas' : 'parsial',
                'catatan' => trim($catatan) !== ''
                    ? trim($catatan)
                    : ('Penyesuaian nominal langsung oleh ' . $actor->name),
            ]);

            $allAffectedPeriods = array_values(array_unique(array_merge($oldPeriods, $newPeriods)));
            foreach ($allAffectedPeriods as $per) {
                $this->syncPeriodPaymentCoverage($caterId, $per, $locked->id);
            }

            // Sinkronkan status setoran parsial lain jika seluruh kewajiban kini lunas
            if ($sisaSesudah === 0) {
                SetoranCater::query()
                    ->where('cater_id', $caterId)
                    ->where('status', 'parsial')
                    ->update(['status' => 'masuk_kas']);
            }

            AuditLogger::log('bendahara_adjust_setoran_direct', $actor->id, 'setoran_cater', $locked->id, [
                'actor_roles' => $actor->roleNames(),
                'kode_setoran' => $locked->kode_setoran,
                'cater_id' => $caterId,
                'nominal_sebelum' => $oldNominal,
                'nominal_sesudah' => $newNominalFisik,
                'sisa_sesudah' => $sisaSesudah,
                'catatan' => $catatan,
            ], $request);

            return $locked->fresh(['alokasi', 'bendahara', 'cater']);
        });
    }
}
