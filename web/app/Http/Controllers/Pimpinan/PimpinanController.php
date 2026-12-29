<?php

namespace App\Http\Controllers\Pimpinan;

use App\Http\Controllers\Controller;
use App\Models\AuditLog;
use App\Models\Jalur;
use App\Models\JejakKoreksi;
use App\Models\LoginHistory;
use App\Models\Pelanggan;
use App\Models\PembacaanMeter;
use App\Models\Pembayaran;
use App\Models\PeriodePencatatan;
use App\Models\SetoranCater;
use App\Models\Tagihan;
use App\Models\TransaksiPaymentGateway;
use App\Models\User;
use App\Models\VersiTarif;
use App\Services\AuditLogger;
use App\Services\CaterCashLedgerService;
use App\Services\MidtransService;
use Barryvdh\DomPDF\Facade\Pdf;
use Carbon\Carbon;
use DomainException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\View\View;
use PhpOffice\PhpSpreadsheet\Spreadsheet;
use PhpOffice\PhpSpreadsheet\Style\Alignment;
use PhpOffice\PhpSpreadsheet\Style\Fill;
use PhpOffice\PhpSpreadsheet\Writer\Xlsx;
use Symfony\Component\HttpFoundation\StreamedResponse;

class PimpinanController extends Controller
{
    public function __construct(
        protected CaterCashLedgerService $ledgerService,
        protected MidtransService $midtransService,
    ) {
    }

    /**
     * Dashboard Eksekutif Pimpinan: 4 KPI, Grafik Chart.js (Tunai vs Digital 6 bulan + Kolektibilitas Jalur),
     * dan Panel Antrean Persetujuan Cepat.
     */
    public function dashboard(): View
    {
        $activePeriod = PeriodePencatatan::active();
        $periode = $activePeriod->periode;

        $totalPelangganAktif = Pelanggan::where('status', 'aktif')->count();

        // Kas Riil Masuk Periode Ini: Setoran Cater fisik + Tunai Bendahara + Midtrans Settlement
        $kasSetoranCaterBulan = (int) SetoranCater::where('status', '!=', 'dibatalkan')
            ->where('periode', $periode)
            ->sum('total_nominal_fisik');
        $kasBendaharaBulan = (int) Pembayaran::where('kanal_bayar', 'tunai_bendahara')
            ->where('status_dana', 'masuk_kas')
            ->whereHas('tagihan', fn ($q) => $q->where('periode', $periode))
            ->sum('nominal_bayar');
        $kasMidtransBulan = (int) Pembayaran::where('kanal_bayar', 'midtrans')
            ->where('status_dana', 'masuk_kas')
            ->whereHas('tagihan', fn ($q) => $q->where('periode', $periode))
            ->sum('nominal_bayar');
        $totalKasMasukBulan = $kasSetoranCaterBulan + $kasBendaharaBulan + $kasMidtransBulan;

        // Rasio Kolektibilitas Periode Aktif
        $totalTagihanTerbitBulan = (int) Tagihan::where('periode', $periode)->sum('total_tagihan');
        $totalTagihanTerbayarBulan = (int) Tagihan::where('periode', $periode)
            ->whereIn('status', ['lunas', 'menunggu_verifikasi_setoran'])
            ->sum('total_tagihan');
        $kolektibilitasPct = $totalTagihanTerbitBulan > 0
            ? round(($totalTagihanTerbayarBulan / $totalTagihanTerbitBulan) * 100, 1)
            : 0.0;

        // Kas Tunai di Tangan Cater (lintas periode)
        $catersOverview = $this->ledgerService->getAllCatersOverview($periode);
        $totalKasDiCater = (int) $catersOverview->sum(fn ($c) => $c['summary']['total_sisa_belum_disetor']);
        $catersMenunggakKas = $catersOverview->filter(fn ($c) => $c['summary']['has_tunggakan_lama'])->count();

        // Total Piutang / Tunggakan Pelanggan
        $totalTunggakan = (int) Tagihan::where('status', 'belum_bayar')->sum('total_tagihan');
        $pelangganMenunggak = (int) Tagihan::where('status', 'belum_bayar')->distinct('pelanggan_id')->count('pelanggan_id');

        // ── Data Chart 1: Tren Total Pemakaian Air Desa (m³) 6 Bulan Terakhir ──
        $baseMonth = Carbon::createFromFormat('Y-m', $periode)->startOfMonth();
        $sixPeriods = collect(range(5, 0))->map(fn (int $offset) => $baseMonth->copy()->subMonths($offset)->format('Y-m'));

        // ── Data Chart 2: Kolektibilitas & Pemakaian per Jalur (Periode Aktif) ──
        $jalurMetrics = $this->buildStrategicJalurRows($periode, null);
        $chartJalur = [
            'labels' => $jalurMetrics->pluck('nama_jalur')->all(),
            'tertagih' => $jalurMetrics->pluck('total_tagihan')->all(),
            'terbayar' => $jalurMetrics->pluck('total_terbayar')->all(),
            'kolektibilitas' => $jalurMetrics->pluck('kolektibilitas_pct')->all(),
        ];

        // ── Data Chart 3: Tren Total Pemakaian Air Desa (m³) 6 Bulan Terakhir ──
        $volumeByPeriod = DB::table('pembacaan_meter')
            ->whereIn('periode', $sixPeriods->all())
            ->groupBy('periode')
            ->selectRaw('periode, COALESCE(SUM(pemakaian_m3), 0) as total_m3, COUNT(id) as jumlah_catat')
            ->get()
            ->keyBy('periode');

        $chartVolume = [
            'labels' => $sixPeriods->all(),
            'volume_m3' => $sixPeriods->map(fn ($p) => (int) ($volumeByPeriod[$p]->total_m3 ?? 0))->all(),
            'jumlah_catat' => $sixPeriods->map(fn ($p) => (int) ($volumeByPeriod[$p]->jumlah_catat ?? 0))->all(),
            'avg_m3' => $sixPeriods->map(function ($p) use ($volumeByPeriod): float {
                $row = $volumeByPeriod[$p] ?? null;
                if (! $row || (int) $row->jumlah_catat === 0) {
                    return 0.0;
                }
                return round(((int) $row->total_m3) / ((int) $row->jumlah_catat), 1);
            })->all(),
        ];

        // ── Data Chart 4: Komposisi Kanal Pembayaran & Piutang (Periode Aktif) ──
        $chartChannelMix = [
            'labels' => ['Tunai Cater', 'Tunai Bendahara', 'Digital (Midtrans)', 'Belum Bayar'],
            'values' => [
                (int) $jalurMetrics->sum('tunai_cater'),
                (int) $jalurMetrics->sum('tunai_bendahara'),
                (int) $jalurMetrics->sum('digital_midtrans'),
                (int) $jalurMetrics->sum('sisa_tunggakan'),
            ],
        ];

        // ── Data Chart 5: Distribusi Umur Tunggakan Pelanggan (Aging Analysis) ──
        $agingRows = DB::table('tagihan')
            ->where('status', 'belum_bayar')
            ->groupBy('pelanggan_id')
            ->selectRaw('pelanggan_id, COUNT(id) as bulan_tunggak, COALESCE(SUM(total_tagihan), 0) as total_rp')
            ->get();

        $agingBuckets = [
            '1' => ['label' => '1 Bulan', 'count' => 0, 'total_rp' => 0],
            '2' => ['label' => '2 Bulan', 'count' => 0, 'total_rp' => 0],
            '3' => ['label' => '3 Bulan', 'count' => 0, 'total_rp' => 0],
            '4+' => ['label' => '≥ 4 Bulan', 'count' => 0, 'total_rp' => 0],
        ];
        foreach ($agingRows as $ar) {
            $cnt = (int) $ar->bulan_tunggak;
            $key = $cnt >= 4 ? '4+' : (string) max(1, $cnt);
            $agingBuckets[$key]['count']++;
            $agingBuckets[$key]['total_rp'] += (int) $ar->total_rp;
        }
        $chartArrearsAging = [
            'labels' => array_column($agingBuckets, 'label'),
            'counts' => array_column($agingBuckets, 'count'),
            'totals' => array_column($agingBuckets, 'total_rp'),
        ];

        // Antrean Persetujuan Cepat (Tarif + Koreksi)
        $pendingTarifs = VersiTarif::with(['golongan', 'pengaju'])
            ->where('status', 'menunggu_persetujuan')
            ->latest('id')
            ->limit(5)
            ->get();

        $pendingKoreksi = JejakKoreksi::with(['pemohon'])
            ->where('status', 'menunggu')
            ->latest('id')
            ->limit(6)
            ->get();

        // ── Data Chart 5: Penambahan Pelanggan per Jalur & Semua Jalur (Filter Bulan & Tahun) ──
        $defaultYear = (int) now()->format('Y');
        $growthJalurs = Jalur::orderBy('kode_jalur')->get(['id', 'kode_jalur', 'nama_jalur']);
        $chartCustomerGrowth = $this->buildCustomerGrowthData($defaultYear, null, null);

        return view('pimpinan.dashboard', compact(
            'periode',
            'totalPelangganAktif',
            'totalKasMasukBulan',
            'kasSetoranCaterBulan',
            'kasBendaharaBulan',
            'kasMidtransBulan',
            'kolektibilitasPct',
            'totalTagihanTerbitBulan',
            'totalTagihanTerbayarBulan',
            'totalKasDiCater',
            'catersMenunggakKas',
            'catersOverview',
            'totalTunggakan',
            'pelangganMenunggak',
            'chartJalur',
            'chartVolume',
            'chartChannelMix',
            'chartArrearsAging',
            'chartCustomerGrowth',
            'growthJalurs',
            'pendingTarifs',
            'pendingKoreksi',
        ));
    }

    /**
     * Endpoint JSON untuk filter dinamis Grafik Penambahan Pelanggan (Tahun, Bulan, Jalur).
     */
    public function customerGrowthApi(Request $request): JsonResponse
    {
        $year = (int) ($request->query('tahun') ?: now()->format('Y'));
        $monthRaw = trim((string) $request->query('bulan', ''));
        $month = ($monthRaw !== '' && ctype_digit($monthRaw) && (int) $monthRaw >= 1 && (int) $monthRaw <= 12)
            ? (int) $monthRaw
            : null;
        $jalurRaw = trim((string) $request->query('jalur_id', ''));
        $jalurId = ($jalurRaw !== '' && ctype_digit($jalurRaw)) ? (int) $jalurRaw : null;

        return response()->json([
            'success' => true,
            'data' => $this->buildCustomerGrowthData($year, $month, $jalurId),
        ]);
    }

    private function buildCustomerGrowthData(int $year, ?int $month, ?int $jalurId): array
    {
        $allJalurs = Jalur::orderBy('kode_jalur')->get(['id', 'kode_jalur', 'nama_jalur']);
        $targetJalurs = $jalurId
            ? $allJalurs->where('id', $jalurId)->values()
            : $allJalurs;

        $monthLabels = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
        $monthFull = [
            1 => 'Januari', 2 => 'Februari', 3 => 'Maret', 4 => 'April',
            5 => 'Mei', 6 => 'Juni', 7 => 'Juli', 8 => 'Agustus',
            9 => 'September', 10 => 'Oktober', 11 => 'November', 12 => 'Desember',
        ];

        // Ambil data tanggal bergabung minimal agar 100% kompatibel MySQL 8.0 & SQLite
        $customers = DB::table('pelanggan')
            ->select('jalur_id', 'tanggal_bergabung', 'created_at')
            ->get();

        $yearsSet = [(int) now()->format('Y') => true, $year => true];
        $monthlyByJalur = [];
        foreach ($allJalurs as $j) {
            $monthlyByJalur[$j->id] = array_fill(1, 12, 0);
        }

        foreach ($customers as $c) {
            $rawDate = $c->tanggal_bergabung ?: ($c->created_at ? substr((string) $c->created_at, 0, 10) : null);
            if (! $rawDate || ! preg_match('/^(\d{4})-(\d{2})/', (string) $rawDate, $m)) {
                continue;
            }
            $cYear = (int) $m[1];
            $cMonth = (int) $m[2];
            $yearsSet[$cYear] = true;

            if ($cYear === $year && $cMonth >= 1 && $cMonth <= 12 && isset($monthlyByJalur[$c->jalur_id])) {
                $monthlyByJalur[$c->jalur_id][$cMonth]++;
            }
        }

        $availableYears = array_keys($yearsSet);
        rsort($availableYears);

        $palette = ['#0369a1', '#0ea5e9', '#10b981', '#f59e0b', '#6366f1'];

        if ($month !== null) {
            // Mode Bulan Spesifik: tampilkan perbandingan per jalur + total semua jalur pada bulan tersebut
            $labels = [];
            $values = [];
            $colors = [];
            $perJalur = [];
            $totalMonth = 0;

            foreach ($targetJalurs as $idx => $j) {
                $cnt = (int) ($monthlyByJalur[$j->id][$month] ?? 0);
                $labels[] = $j->nama_jalur;
                $values[] = $cnt;
                $colors[] = $palette[$idx % count($palette)];
                $perJalur[] = ['nama_jalur' => $j->nama_jalur, 'kode_jalur' => $j->kode_jalur, 'count' => $cnt];
                $totalMonth += $cnt;
            }

            if ($jalurId === null && $targetJalurs->count() > 1) {
                $labels[] = 'Semua Jalur';
                $values[] = $totalMonth;
                $colors[] = '#0b2239';
            }

            return [
                'mode' => 'single_month',
                'year' => $year,
                'month' => $month,
                'month_label' => $monthFull[$month] ?? (string) $month,
                'jalur_id' => $jalurId,
                'available_years' => $availableYears,
                'total_penambahan' => $totalMonth,
                'per_jalur' => $perJalur,
                'labels' => $labels,
                'values' => $values,
                'colors' => $colors,
                'series' => [],
                'totals_monthly' => [],
            ];
        }

        // Mode 1 Tahun Penuh (Jan–Des): batang per jalur + garis Total Semua Jalur
        $series = [];
        $perJalur = [];
        $totalsMonthly = array_fill(0, 12, 0);

        foreach ($targetJalurs as $idx => $j) {
            $dataArr = [];
            $sumJalur = 0;
            for ($mo = 1; $mo <= 12; $mo++) {
                $cnt = (int) ($monthlyByJalur[$j->id][$mo] ?? 0);
                $dataArr[] = $cnt;
                $totalsMonthly[$mo - 1] += $cnt;
                $sumJalur += $cnt;
            }
            $series[] = [
                'label' => $j->nama_jalur,
                'data' => $dataArr,
                'color' => $palette[$idx % count($palette)],
            ];
            $perJalur[] = ['nama_jalur' => $j->nama_jalur, 'kode_jalur' => $j->kode_jalur, 'count' => $sumJalur];
        }

        return [
            'mode' => 'yearly',
            'year' => $year,
            'month' => null,
            'month_label' => 'Semua Bulan',
            'jalur_id' => $jalurId,
            'available_years' => $availableYears,
            'total_penambahan' => array_sum($totalsMonthly),
            'per_jalur' => $perJalur,
            'labels' => $monthLabels,
            'values' => [],
            'colors' => [],
            'series' => $series,
            'totals_monthly' => $totalsMonthly,
        ];
    }

    public function notificationsReadAll(Request $request): RedirectResponse
    {
        $request->user()->unreadNotifications()->update(['read_at' => now()]);
        return back()->with('success', 'Semua notifikasi Pimpinan ditandai sudah dibaca.');
    }

    /**
     * Menu 2: Persetujuan Perubahan Tarif Berversi.
     */
    public function tarifIndex(): View
    {
        $pendingTarifs = VersiTarif::with(['golongan.activeTarif', 'pengaju'])
            ->where('status', 'menunggu_persetujuan')
            ->latest('id')
            ->get();

        $activeTarifs = VersiTarif::with(['golongan', 'penyetuju'])
            ->where('status', 'aktif')
            ->orderBy('golongan_id')
            ->get();

        $historyTarifs = VersiTarif::with(['golongan', 'pengaju', 'penyetuju'])
            ->whereIn('status', ['aktif', 'nonaktif', 'ditolak'])
            ->latest('id')
            ->limit(30)
            ->get();

        return view('pimpinan.tarif', compact('pendingTarifs', 'activeTarifs', 'historyTarifs'));
    }

    public function tarifDecide(Request $request, VersiTarif $versiTarif): RedirectResponse
    {
        $validated = $request->validate([
            'aksi' => ['required', 'in:setujui,tolak'],
            'catatan_persetujuan' => ['required', 'string', 'min:5', 'max:500'],
        ], [
            'catatan_persetujuan.required' => 'Catatan keputusan Pimpinan wajib diisi untuk jejak audit.',
        ]);

        if ($versiTarif->status !== 'menunggu_persetujuan') {
            return back()->with('error', 'Usulan versi tarif ini sudah diproses sebelumnya.');
        }

        /** @var User $pimpinan */
        $pimpinan = $request->user();
        $versiTarif->load('golongan');

        DB::transaction(function () use ($versiTarif, $validated, $pimpinan, $request): void {
            /** @var VersiTarif $locked */
            $locked = VersiTarif::lockForUpdate()->findOrFail($versiTarif->id);

            $before = [
                'status' => $locked->status,
                'tarif_per_m3' => (int) $locked->tarif_per_m3,
                'biaya_abodemen' => (int) $locked->biaya_abodemen,
            ];

            if ($validated['aksi'] === 'setujui') {
                // Nonaktifkan versi tarif aktif sebelumnya pada golongan yang sama
                // (Riwayat tagihan lama tetap menyimpan snapshot tarif_per_m3_snapshot & versi_tarif_id)
                VersiTarif::where('golongan_id', $locked->golongan_id)
                    ->where('status', 'aktif')
                    ->where('id', '!=', $locked->id)
                    ->update(['status' => 'nonaktif']);

                $locked->update([
                    'status' => 'aktif',
                    'disetujui_oleh' => $pimpinan->id,
                    'catatan_persetujuan' => trim($validated['catatan_persetujuan']),
                ]);
            } else {
                $locked->update([
                    'status' => 'ditolak',
                    'disetujui_oleh' => $pimpinan->id,
                    'catatan_persetujuan' => trim($validated['catatan_persetujuan']),
                ]);
            }

            JejakKoreksi::create([
                'entitas_tipe' => 'versi_tarif',
                'entitas_id' => $locked->id,
                'pemohon_id' => $locked->diajukan_oleh ?: $pimpinan->id,
                'penyetuju_id' => $pimpinan->id,
                'alasan_koreksi' => 'Keputusan Pimpinan atas Usulan Tarif v' . $locked->nomor_versi . ' (' . ($versiTarif->golongan?->nama_golongan ?? '-') . ')',
                'nilai_sebelum' => $before,
                'nilai_sesudah' => [
                    'status' => $locked->status,
                    'tarif_per_m3' => (int) $locked->tarif_per_m3,
                    'biaya_abodemen' => (int) $locked->biaya_abodemen,
                ],
                'status' => $validated['aksi'] === 'setujui' ? 'disetujui' : 'ditolak',
                'catatan_pimpinan' => trim($validated['catatan_persetujuan']),
                'disetujui_pada' => now(),
            ]);

            AuditLogger::log('pimpinan_tarif_' . $validated['aksi'], $pimpinan->id, 'versi_tarif', $locked->id, [
                'golongan' => $versiTarif->golongan?->nama_golongan,
                'nomor_versi' => $locked->nomor_versi,
                'tarif_per_m3' => (int) $locked->tarif_per_m3,
                'catatan' => trim($validated['catatan_persetujuan']),
            ], $request);
        });

        $msg = $validated['aksi'] === 'setujui'
            ? "Versi tarif v{$versiTarif->nomor_versi} ({$versiTarif->golongan?->nama_golongan}) disetujui & resmi aktif untuk tagihan baru."
            : "Usulan versi tarif v{$versiTarif->nomor_versi} ditolak dengan catatan audit.";

        return back()->with('success', $msg);
    }

    /**
     * Menu 3: Koreksi & Jejak Audit (Persetujuan Penuh 3 Jenis Koreksi + Lightbox Foto + Audit Logs + Login Histories).
     */
    public function auditIndex(Request $request): View
    {
        $tab = (string) $request->query('tab', 'setoran');
        if (! in_array($tab, ['setoran', 'koreksi', 'logs'], true)) {
            $tab = 'setoran';
        }
        $search = trim((string) $request->query('q', ''));

        // Tab 1: Permohonan Pembatalan Setoran Bendahara (entitas_tipe = setoran_cater)
        $setoranKoreksiList = JejakKoreksi::with(['pemohon', 'penyetuju'])
            ->where('entitas_tipe', 'setoran_cater')
            ->latest('id')
            ->limit(40)
            ->get();

        $setoranIds = $setoranKoreksiList->pluck('entitas_id')->unique()->all();
        $setoranMap = empty($setoranIds)
            ? collect()
            : SetoranCater::with(['cater', 'bendahara', 'alokasi'])->whereIn('id', $setoranIds)->get()->keyBy('id');

        // Tab 2: Seluruh Koreksi Baca Meter & Pembayaran Tunai (bisa disetujui/ditolak langsung oleh Pimpinan)
        $opKoreksiList = JejakKoreksi::with(['pemohon', 'penyetuju'])
            ->whereIn('entitas_tipe', ['pembacaan_meter', 'pembayaran'])
            ->latest('id')
            ->limit(50)
            ->get();

        $readingIds = $opKoreksiList->where('entitas_tipe', 'pembacaan_meter')->pluck('entitas_id')->unique()->all();
        $readingMap = empty($readingIds)
            ? collect()
            : PembacaanMeter::with(['pelanggan.jalur', 'tagihan', 'fotoMeter', 'cater'])->whereIn('id', $readingIds)->get()->keyBy('id');

        $paymentIds = $opKoreksiList->where('entitas_tipe', 'pembayaran')->pluck('entitas_id')->unique()->all();
        $paymentMap = empty($paymentIds)
            ? collect()
            : Pembayaran::with(['tagihan.pelanggan', 'penerima'])->whereIn('id', $paymentIds)->get()->keyBy('id');

        // Tab 3: Jejak Audit & Riwayat Login
        $auditLogsQuery = AuditLog::with('actor.role')->latest('id');
        if ($search !== '') {
            $auditLogsQuery->where(function ($q) use ($search) {
                $q->where('action', 'like', "%{$search}%")
                    ->orWhere('entity_type', 'like', "%{$search}%")
                    ->orWhereHas('actor', fn ($u) => $u->where('name', 'like', "%{$search}%"));
            });
        }
        $auditLogs = $auditLogsQuery->paginate(25, ['*'], 'audit_page')->withQueryString();

        $loginHistories = LoginHistory::with('user.role')->latest('id')->limit(30)->get();

        $pendingSetoranCount = $setoranKoreksiList->where('status', 'menunggu')->count();
        $pendingOpCount = $opKoreksiList->where('status', 'menunggu')->count();

        return view('pimpinan.audit', compact(
            'tab',
            'search',
            'setoranKoreksiList',
            'setoranMap',
            'opKoreksiList',
            'readingMap',
            'paymentMap',
            'auditLogs',
            'loginHistories',
            'pendingSetoranCount',
            'pendingOpCount',
        ));
    }

    /**
     * Pimpinan menyetujui / menolak permohonan koreksi (setoran_cater, pembacaan_meter, atau pembayaran)
     * sesuai kewenangan persetujuan penuh pada Bab 3.5.3 Proposal v62.
     */
    public function resolveKoreksi(Request $request, JejakKoreksi $koreksi): RedirectResponse
    {
        $validated = $request->validate([
            'aksi' => ['required', 'in:setujui,tolak'],
            'catatan_pimpinan' => ['required', 'string', 'min:5', 'max:500'],
            'stan_kini_baru' => ['nullable', 'integer', 'min:0'],
        ], [
            'catatan_pimpinan.required' => 'Catatan keputusan Pimpinan wajib diisi untuk jejak audit.',
        ]);

        if ($koreksi->status !== 'menunggu') {
            return back()->with('error', 'Permohonan koreksi ini sudah diproses sebelumnya.');
        }

        /** @var User $pimpinan */
        $pimpinan = $request->user();
        $catatan = trim($validated['catatan_pimpinan']);

        try {
            if ($koreksi->entitas_tipe === 'setoran_cater') {
                $setoran = SetoranCater::findOrFail($koreksi->entitas_id);
                if ($validated['aksi'] === 'setujui') {
                    $this->ledgerService->rollbackDeposit($setoran, $pimpinan, $catatan, $request);
                }

                $koreksi->update([
                    'penyetuju_id' => $pimpinan->id,
                    'status' => $validated['aksi'] === 'setujui' ? 'disetujui' : 'ditolak',
                    'catatan_pimpinan' => $catatan,
                    'disetujui_pada' => now(),
                ]);

                AuditLogger::log('pimpinan_resolve_koreksi_setoran', $pimpinan->id, 'jejak_koreksi', $koreksi->id, [
                    'aksi' => $validated['aksi'],
                    'setoran_id' => $setoran->id,
                ], $request);

                return back()->with(
                    'success',
                    $validated['aksi'] === 'setujui'
                        ? "Setoran {$setoran->kode_setoran} berhasil dibatalkan & saldo kewajiban Cater dikembalikan."
                        : "Permohonan pembatalan setoran {$setoran->kode_setoran} ditolak."
                );
            }

            if ($koreksi->entitas_tipe === 'pembayaran') {
                DB::transaction(function () use ($koreksi, $validated, $pimpinan, $catatan, $request): void {
                    $pay = Pembayaran::with('tagihan')->lockForUpdate()->findOrFail($koreksi->entitas_id);
                    if ($validated['aksi'] === 'setujui') {
                        if ($pay->status_dana === 'masuk_kas') {
                            throw new DomainException('Pembayaran ini sudah masuk kas setoran; batalkan setoran terkait terlebih dahulu.');
                        }
                        $pay->update(['status_dana' => 'dibatalkan']);
                        if ($pay->tagihan && $pay->tagihan->status === 'menunggu_verifikasi_setoran') {
                            $pay->tagihan->update(['status' => 'belum_bayar']);
                        }
                    }

                    $koreksi->update([
                        'penyetuju_id' => $pimpinan->id,
                        'status' => $validated['aksi'] === 'setujui' ? 'disetujui' : 'ditolak',
                        'catatan_pimpinan' => $catatan,
                        'disetujui_pada' => now(),
                    ]);

                    AuditLogger::log('pimpinan_resolve_koreksi_pembayaran', $pimpinan->id, 'jejak_koreksi', $koreksi->id, [
                        'aksi' => $validated['aksi'],
                        'pembayaran_id' => $pay->id,
                    ], $request);
                });

                return back()->with(
                    'success',
                    $validated['aksi'] === 'setujui'
                        ? 'Pembayaran tunai salah input disetujui dibatalkan & tagihan dikembalikan ke Belum Bayar.'
                        : 'Permohonan pembatalan pembayaran ditolak.'
                );
            }

            if ($koreksi->entitas_tipe === 'pembacaan_meter') {
                $revisedTagihan = null;

                DB::transaction(function () use ($koreksi, $validated, $pimpinan, $catatan, $request, &$revisedTagihan): void {
                    $reading = PembacaanMeter::with('tagihan')->lockForUpdate()->findOrFail($koreksi->entitas_id);
                    $stanBaru = $validated['stan_kini_baru'] ?? ($koreksi->nilai_sesudah['stan_kini_usulan'] ?? null);

                    if ($validated['aksi'] === 'setujui') {
                        if ($stanBaru === null) {
                            throw new DomainException('Masukkan angka stan meter baru yang benar untuk menyetujui koreksi.');
                        }
                        $stanBaru = (int) $stanBaru;
                        $pemakaianBaru = max(0, $stanBaru - (int) $reading->stan_lalu);
                        $reading->update([
                            'stan_kini' => $stanBaru,
                            'pemakaian_m3' => $pemakaianBaru,
                            'status_validasi' => 'tervalidasi',
                        ]);

                        $totalBaru = null;
                        if ($reading->tagihan) {
                            $t = $reading->tagihan;
                            $biayaPemakaian = $pemakaianBaru * (int) $t->tarif_per_m3_snapshot;
                            $totalBaru = max(0, $biayaPemakaian + (int) $t->biaya_abodemen + (int) $t->biaya_tambahan - (int) $t->subsidi);
                            $t->update([
                                'pemakaian_m3' => $pemakaianBaru,
                                'biaya_pemakaian' => $biayaPemakaian,
                                'total_tagihan' => $totalBaru,
                            ]);
                            $revisedTagihan = $t->fresh();
                        }

                        $koreksi->update([
                            'penyetuju_id' => $pimpinan->id,
                            'nilai_sesudah' => [
                                'stan_kini' => $stanBaru,
                                'pemakaian_m3' => $pemakaianBaru,
                                'total_tagihan' => $totalBaru,
                            ],
                            'status' => 'disetujui',
                            'catatan_pimpinan' => $catatan,
                            'disetujui_pada' => now(),
                        ]);
                    } else {
                        $reading->update(['status_validasi' => 'tervalidasi']);
                        $koreksi->update([
                            'penyetuju_id' => $pimpinan->id,
                            'status' => 'ditolak',
                            'catatan_pimpinan' => $catatan,
                            'disetujui_pada' => now(),
                        ]);
                    }

                    AuditLogger::log('pimpinan_resolve_koreksi_meter', $pimpinan->id, 'jejak_koreksi', $koreksi->id, [
                        'aksi' => $validated['aksi'],
                        'reading_id' => $reading->id,
                    ], $request);
                });

                if ($revisedTagihan) {
                    $this->midtransService->invalidatePendingTransactionsForBill(
                        $revisedTagihan,
                        'Koreksi angka meter disetujui Pimpinan (nominal tagihan diperbarui)',
                        $request
                    );
                }

                return back()->with(
                    'success',
                    $validated['aksi'] === 'setujui'
                        ? 'Koreksi angka meter disetujui Pimpinan, nominal tagihan diperbarui & transaksi Midtrans pending lama dibatalkan otomatis.'
                        : 'Laporan koreksi angka meter ditolak.'
                );
            }

            return back()->with('error', 'Tipe koreksi tidak dikenali.');
        } catch (DomainException $e) {
            return back()->with('error', $e->getMessage());
        }
    }

    /**
     * Menu 4: Laporan Strategis (Menangani filter periode kosong tanpa error / div-by-zero).
     */
    public function laporanIndex(Request $request): View
    {
        $periods = PeriodePencatatan::orderByDesc('periode')->pluck('periode');
        $jalurs = Jalur::orderBy('kode_jalur')->get();

        $selectedPeriode = trim((string) $request->query('periode', PeriodePencatatan::active()->periode));
        if ($selectedPeriode === '') {
            $selectedPeriode = PeriodePencatatan::active()->periode;
        }
        $selectedJalurId = $request->query('jalur_id') ? (int) $request->query('jalur_id') : null;

        $report = $this->buildStrategicReportData($selectedPeriode, $selectedJalurId);

        return view('pimpinan.laporan', array_merge($report, [
            'periods' => $periods,
            'jalurs' => $jalurs,
            'selectedPeriode' => $selectedPeriode,
            'selectedJalurId' => $selectedJalurId,
        ]));
    }

    public function exportLaporanPdf(Request $request)
    {
        $periode = trim((string) $request->query('periode', PeriodePencatatan::active()->periode));
        $jalurId = $request->query('jalur_id') ? (int) $request->query('jalur_id') : null;
        $report = $this->buildStrategicReportData($periode, $jalurId);

        $pdf = Pdf::loadView('pdf.laporan-strategis', array_merge($report, [
            'periode' => $periode,
            'pimpinanName' => $request->user()->name,
            'generatedAt' => now()->format('d M Y, H:i') . ' WIB',
        ]))->setPaper('a4', 'landscape');

        return $pdf->download("laporan-strategis-kpspams-{$periode}.pdf");
    }

    public function exportLaporanExcel(Request $request): StreamedResponse
    {
        $periode = trim((string) $request->query('periode', PeriodePencatatan::active()->periode));
        $jalurId = $request->query('jalur_id') ? (int) $request->query('jalur_id') : null;
        $report = $this->buildStrategicReportData($periode, $jalurId);

        $spreadsheet = new Spreadsheet();
        $sheet = $spreadsheet->getActiveSheet();
        $sheet->setTitle('Laporan Strategis');

        $sheet->setCellValue('A1', 'LAPORAN STRATEGIS PIMPINAN — KP-SPAMS TIRTA TAMA');
        $sheet->setCellValue('A2', 'Desa Tanjung Makmur, Kec. Sinar Peninjauan, Kab. OKU — Periode: ' . $periode);
        $sheet->mergeCells('A1:I1');
        $sheet->mergeCells('A2:I2');
        $sheet->getStyle('A1')->getFont()->setBold(true)->setSize(13);
        $sheet->getStyle('A2')->getFont()->setSize(10);

        $headers = [
            'A4' => 'Jalur',
            'B4' => 'Pelanggan Aktif',
            'C4' => 'Volume Air (m³)',
            'D4' => 'Tagihan Terbit (Rp)',
            'E4' => 'Tunai Cater (Rp)',
            'F4' => 'Tunai Bendahara (Rp)',
            'G4' => 'Digital Midtrans (Rp)',
            'H4' => 'Sisa Tunggakan (Rp)',
            'I4' => 'Kolektibilitas (%)',
        ];
        foreach ($headers as $cell => $label) {
            $sheet->setCellValue($cell, $label);
        }
        $sheet->getStyle('A4:I4')->getFont()->setBold(true);
        $sheet->getStyle('A4:I4')->getFill()->setFillType(Fill::FILL_SOLID)->getStartColor()->setARGB('FFEFF6FF');
        $sheet->getStyle('A4:I4')->getAlignment()->setHorizontal(Alignment::HORIZONTAL_CENTER);

        $rowNum = 5;
        foreach ($report['rows'] as $row) {
            $sheet->setCellValue('A' . $rowNum, $row['nama_jalur'] . ' (Kode ' . $row['kode_jalur'] . ')');
            $sheet->setCellValue('B' . $rowNum, $row['pelanggan_aktif']);
            $sheet->setCellValue('C' . $rowNum, $row['volume_m3']);
            $sheet->setCellValue('D' . $rowNum, $row['total_tagihan']);
            $sheet->setCellValue('E' . $rowNum, $row['tunai_cater']);
            $sheet->setCellValue('F' . $rowNum, $row['tunai_bendahara']);
            $sheet->setCellValue('G' . $rowNum, $row['digital_midtrans']);
            $sheet->setCellValue('H' . $rowNum, $row['sisa_tunggakan']);
            $sheet->setCellValue('I' . $rowNum, $row['kolektibilitas_pct']);
            $rowNum++;
        }

        $t = $report['totals'];
        $sheet->setCellValue('A' . $rowNum, 'TOTAL KESELURUHAN');
        $sheet->setCellValue('B' . $rowNum, $t['pelanggan_aktif']);
        $sheet->setCellValue('C' . $rowNum, $t['volume_m3']);
        $sheet->setCellValue('D' . $rowNum, $t['total_tagihan']);
        $sheet->setCellValue('E' . $rowNum, $t['tunai_cater']);
        $sheet->setCellValue('F' . $rowNum, $t['tunai_bendahara']);
        $sheet->setCellValue('G' . $rowNum, $t['digital_midtrans']);
        $sheet->setCellValue('H' . $rowNum, $t['sisa_tunggakan']);
        $sheet->setCellValue('I' . $rowNum, $t['kolektibilitas_pct']);
        $sheet->getStyle("A{$rowNum}:I{$rowNum}")->getFont()->setBold(true);

        foreach (range('A', 'I') as $col) {
            $sheet->getColumnDimension($col)->setAutoSize(true);
        }

        $filename = "laporan-strategis-kpspams-{$periode}.xlsx";

        return response()->streamDownload(function () use ($spreadsheet): void {
            $writer = new Xlsx($spreadsheet);
            $writer->save('php://output');
        }, $filename, [
            'Content-Type' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        ]);
    }

    private function buildStrategicJalurRows(string $periode, ?int $jalurId)
    {
        $jalurs = Jalur::when($jalurId, fn ($q) => $q->where('id', $jalurId))
            ->orderBy('kode_jalur')
            ->get();

        return $jalurs->map(function (Jalur $j) use ($periode): array {
            $pelangganAktif = Pelanggan::where('jalur_id', $j->id)->where('status', 'aktif')->count();

            $billAgg = DB::table('tagihan')
                ->join('pelanggan', 'pelanggan.id', '=', 'tagihan.pelanggan_id')
                ->where('pelanggan.jalur_id', $j->id)
                ->where('tagihan.periode', $periode)
                ->selectRaw('
                    COUNT(tagihan.id) as jumlah_tagihan,
                    COALESCE(SUM(tagihan.pemakaian_m3), 0) as volume_m3,
                    COALESCE(SUM(tagihan.total_tagihan), 0) as total_tagihan,
                    COALESCE(SUM(CASE WHEN tagihan.status = "belum_bayar" THEN tagihan.total_tagihan ELSE 0 END), 0) as sisa_tunggakan,
                    COALESCE(SUM(CASE WHEN tagihan.status IN ("lunas", "menunggu_verifikasi_setoran") THEN tagihan.total_tagihan ELSE 0 END), 0) as total_terbayar
                ')
                ->first();

            $payAgg = DB::table('pembayaran')
                ->join('tagihan', 'tagihan.id', '=', 'pembayaran.tagihan_id')
                ->join('pelanggan', 'pelanggan.id', '=', 'tagihan.pelanggan_id')
                ->where('pelanggan.jalur_id', $j->id)
                ->where('tagihan.periode', $periode)
                ->where('pembayaran.status_dana', '!=', 'dibatalkan')
                ->selectRaw('
                    COALESCE(SUM(CASE WHEN pembayaran.kanal_bayar = "tunai_cater" THEN pembayaran.nominal_bayar ELSE 0 END), 0) as tunai_cater,
                    COALESCE(SUM(CASE WHEN pembayaran.kanal_bayar = "tunai_bendahara" THEN pembayaran.nominal_bayar ELSE 0 END), 0) as tunai_bendahara,
                    COALESCE(SUM(CASE WHEN pembayaran.kanal_bayar = "midtrans" THEN pembayaran.nominal_bayar ELSE 0 END), 0) as digital_midtrans
                ')
                ->first();

            $totalTagihan = (int) ($billAgg->total_tagihan ?? 0);
            $totalTerbayar = (int) ($billAgg->total_terbayar ?? 0);
            $kolektibilitas = $totalTagihan > 0 ? round(($totalTerbayar / $totalTagihan) * 100, 1) : 0.0;

            return [
                'jalur_id' => $j->id,
                'kode_jalur' => $j->kode_jalur,
                'nama_jalur' => $j->nama_jalur,
                'pelanggan_aktif' => $pelangganAktif,
                'jumlah_tagihan' => (int) ($billAgg->jumlah_tagihan ?? 0),
                'volume_m3' => (int) ($billAgg->volume_m3 ?? 0),
                'total_tagihan' => $totalTagihan,
                'total_terbayar' => $totalTerbayar,
                'tunai_cater' => (int) ($payAgg->tunai_cater ?? 0),
                'tunai_bendahara' => (int) ($payAgg->tunai_bendahara ?? 0),
                'digital_midtrans' => (int) ($payAgg->digital_midtrans ?? 0),
                'sisa_tunggakan' => (int) ($billAgg->sisa_tunggakan ?? 0),
                'kolektibilitas_pct' => $kolektibilitas,
            ];
        });
    }

    private function buildStrategicReportData(string $periode, ?int $jalurId): array
    {
        $rows = $this->buildStrategicJalurRows($periode, $jalurId);
        $totalTagihan = (int) $rows->sum('total_tagihan');
        $totalTerbayar = (int) $rows->sum('total_terbayar');
        $totalJumlahTagihan = (int) $rows->sum('jumlah_tagihan');

        $totals = [
            'pelanggan_aktif' => (int) $rows->sum('pelanggan_aktif'),
            'jumlah_tagihan' => $totalJumlahTagihan,
            'volume_m3' => (int) $rows->sum('volume_m3'),
            'total_tagihan' => $totalTagihan,
            'total_terbayar' => $totalTerbayar,
            'tunai_cater' => (int) $rows->sum('tunai_cater'),
            'tunai_bendahara' => (int) $rows->sum('tunai_bendahara'),
            'digital_midtrans' => (int) $rows->sum('digital_midtrans'),
            'sisa_tunggakan' => (int) $rows->sum('sisa_tunggakan'),
            'kolektibilitas_pct' => $totalTagihan > 0 ? round(($totalTerbayar / $totalTagihan) * 100, 1) : 0.0,
        ];

        $isEmptyPeriod = $totalJumlahTagihan === 0;
        $midtransSettlementCount = TransaksiPaymentGateway::whereIn('transaction_status', ['settlement', 'capture'])
            ->whereHas('tagihan', fn ($q) => $q->where('periode', $periode))
            ->count();

        return compact('rows', 'totals', 'isEmptyPeriod', 'midtransSettlementCount');
    }
}
