<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\AppSetting;
use App\Models\AuditLog;
use App\Models\Jalur;
use App\Models\JejakKoreksi;
use App\Models\LoginHistory;
use App\Models\Pelanggan;
use App\Models\PembacaanMeter;
use App\Models\Pembayaran;
use App\Models\PeriodePencatatan;
use App\Models\Role;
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
use Illuminate\Http\Request;
use Illuminate\Http\Response;
use Illuminate\Support\Facades\DB;
use PhpOffice\PhpSpreadsheet\Spreadsheet;
use PhpOffice\PhpSpreadsheet\Style\Alignment;
use PhpOffice\PhpSpreadsheet\Style\Fill;
use PhpOffice\PhpSpreadsheet\Writer\Xlsx;
use Symfony\Component\HttpFoundation\StreamedResponse;

class PimpinanApiController extends Controller
{
    public function __construct(
        private readonly CaterCashLedgerService $ledgerService,
        private readonly MidtransService $midtransService,
    ) {}

    public function dashboard(Request $request): JsonResponse
    {
        $activePeriod = PeriodePencatatan::active();
        $mode = trim((string) $request->query('mode', 'bulanan'));
        if (! in_array($mode, ['bulanan', 'tahunan'], true)) {
            $mode = 'bulanan';
        }

        $basis = trim((string) $request->query('basis', 'periode'));
        if (! in_array($basis, ['periode', 'kas'], true)) {
            $basis = 'periode';
        }

        $periode = trim((string) ($request->query('periode') ?: ($activePeriod?->periode ?? now()->format('Y-m'))));
        $allPeriods = PeriodePencatatan::orderByDesc('periode')->pluck('periode')->values()->all();
        $availableYears = collect($allPeriods)
            ->map(fn ($p) => substr((string) $p, 0, 4))
            ->filter(fn ($y) => preg_match('/^\d{4}$/', $y) === 1)
            ->push(substr($periode, 0, 4))
            ->push(now()->format('Y'))
            ->unique()
            ->sortDesc()
            ->values()
            ->all();

        $selectedYear = trim((string) ($request->query('tahun') ?: substr($periode, 0, 4)));
        if (! preg_match('/^\d{4}$/', $selectedYear)) {
            $selectedYear = now()->format('Y');
        }

        $periodFilter = $mode === 'tahunan' ? ($selectedYear . '-%') : $periode;
        $applyPeriodScope = static function ($query, string $column = 'periode') use ($mode, $periodFilter) {
            return $mode === 'tahunan'
                ? $query->where($column, 'like', $periodFilter)
                : $query->where($column, $periodFilter);
        };

        $totalPelangganAktif = Pelanggan::where('status', 'aktif')->count();

        if ($basis === 'kas') {
            $rangeStart = $mode === 'tahunan'
                ? Carbon::create((int) $selectedYear, 1, 1, 0, 0, 0)
                : Carbon::createFromFormat('Y-m', $periode)->startOfMonth();
            $rangeEnd = $mode === 'tahunan'
                ? Carbon::create((int) $selectedYear, 12, 31, 23, 59, 59)
                : Carbon::createFromFormat('Y-m', $periode)->endOfMonth();

            $kasSetoranCaterBulan = (int) SetoranCater::where('status', '!=', 'dibatalkan')
                ->whereBetween('tanggal_serah_terima', [$rangeStart, $rangeEnd])
                ->sum('total_nominal_fisik');

            $kasBendaharaBulan = (int) Pembayaran::where('kanal_bayar', 'tunai_bendahara')
                ->where('status_dana', 'masuk_kas')
                ->whereBetween('tanggal_bayar', [$rangeStart, $rangeEnd])
                ->sum('nominal_bayar');

            $kasMidtransBulan = (int) Pembayaran::where('kanal_bayar', 'midtrans')
                ->where('status_dana', 'masuk_kas')
                ->whereBetween('tanggal_bayar', [$rangeStart, $rangeEnd])
                ->sum('nominal_bayar');

            $penerimaanWargaTotal = (int) Pembayaran::where('status_dana', '!=', 'dibatalkan')
                ->whereBetween('tanggal_bayar', [$rangeStart, $rangeEnd])
                ->sum('nominal_bayar');

            $lintasPeriodeTotal = (int) DB::table('pembayaran')
                ->join('tagihan', 'tagihan.id', '=', 'pembayaran.tagihan_id')
                ->where('pembayaran.status_dana', '!=', 'dibatalkan')
                ->whereBetween('pembayaran.tanggal_bayar', [$rangeStart, $rangeEnd])
                ->where(function ($q) use ($mode, $selectedYear, $periode) {
                    if ($mode === 'tahunan') {
                        $q->where('tagihan.periode', 'not like', $selectedYear . '-%');
                    } else {
                        $q->where('tagihan.periode', '!=', $periode);
                    }
                })
                ->sum('pembayaran.nominal_bayar');
        } else {
            $kasSetoranCaterBulan = (int) $applyPeriodScope(
                SetoranCater::where('status', '!=', 'dibatalkan'),
                'periode'
            )->sum('total_nominal_fisik');

            $kasBendaharaBulan = (int) Pembayaran::where('kanal_bayar', 'tunai_bendahara')
                ->where('status_dana', 'masuk_kas')
                ->whereHas('tagihan', fn ($q) => $applyPeriodScope($q, 'periode'))
                ->sum('nominal_bayar');

            $kasMidtransBulan = (int) Pembayaran::where('kanal_bayar', 'midtrans')
                ->where('status_dana', 'masuk_kas')
                ->whereHas('tagihan', fn ($q) => $applyPeriodScope($q, 'periode'))
                ->sum('nominal_bayar');

            $penerimaanWargaTotal = (int) Pembayaran::where('status_dana', '!=', 'dibatalkan')
                ->whereHas('tagihan', fn ($q) => $applyPeriodScope($q, 'periode'))
                ->sum('nominal_bayar');

            $lintasPeriodeTotal = 0;
        }

        $totalKasMasukBulan = $kasSetoranCaterBulan + $kasBendaharaBulan + $kasMidtransBulan;

        $totalTagihanTerbitBulan = (int) $applyPeriodScope(Tagihan::query(), 'periode')->sum('total_tagihan');
        $totalTagihanTerbayarBulan = (int) $applyPeriodScope(
            Tagihan::whereIn('status', ['lunas', 'menunggu_verifikasi_setoran']),
            'periode'
        )->sum('total_tagihan');
        $kolektibilitasPct = $totalTagihanTerbitBulan > 0
            ? round(($totalTagihanTerbayarBulan / $totalTagihanTerbitBulan) * 100, 1)
            : 0.0;

        $catersOverview = $this->ledgerService->getAllCatersOverview($periode);
        $totalKasDiCater = 0;
        $catersMenunggakKas = 0;
        foreach ($catersOverview as $co) {
            $rincian = collect($co['summary']['rincian_per_periode'] ?? [])->filter(function (array $row) use ($mode, $selectedYear, $periode): bool {
                $p = (string) ($row['periode'] ?? '');
                return $mode === 'tahunan'
                    ? str_starts_with($p, $selectedYear . '-')
                    : $p === $periode;
            });
            $sisaScoped = (int) $rincian->sum('sisa_kewajiban');
            $totalKasDiCater += $sisaScoped;
            if ($sisaScoped > 0) {
                $catersMenunggakKas++;
            }
        }

        $totalTunggakan = (int) $applyPeriodScope(Tagihan::where('status', 'belum_bayar'), 'periode')->sum('total_tagihan');
        $pelangganMenunggak = (int) $applyPeriodScope(Tagihan::where('status', 'belum_bayar'), 'periode')->distinct('pelanggan_id')->count('pelanggan_id');

        if ($mode === 'tahunan') {
            $chartPeriods = collect(range(1, 12))->map(fn (int $m) => sprintf('%s-%02d', $selectedYear, $m));
            $chartLabels = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
        } else {
            $baseMonth = Carbon::createFromFormat('Y-m', $periode)->startOfMonth();
            $chartPeriods = collect(range(5, 0))->map(fn (int $offset) => $baseMonth->copy()->subMonths($offset)->format('Y-m'));
            $chartLabels = $chartPeriods->all();
        }

        $jalurMetrics = $this->buildStrategicJalurRows($periodFilter, null, $mode === 'tahunan');

        $volumeByPeriod = DB::table('pembacaan_meter')
            ->whereIn('periode', $chartPeriods->all())
            ->groupBy('periode')
            ->selectRaw('periode, COALESCE(SUM(pemakaian_m3), 0) as total_m3, COUNT(id) as jumlah_catat')
            ->get()
            ->keyBy('periode');

        $chartVolume = [
            'labels' => $chartLabels,
            'volume_m3' => $chartPeriods->map(fn ($p) => (int) ($volumeByPeriod[$p]->total_m3 ?? 0))->all(),
            'jumlah_catat' => $chartPeriods->map(fn ($p) => (int) ($volumeByPeriod[$p]->jumlah_catat ?? 0))->all(),
        ];

        $chartChannelMix = [
            'labels' => ['Tunai Cater', 'Tunai Bendahara', 'Cashless', 'Belum Bayar'],
            'values' => [
                (int) $jalurMetrics->sum('tunai_cater'),
                (int) $jalurMetrics->sum('tunai_bendahara'),
                (int) $jalurMetrics->sum('digital_midtrans'),
                (int) $jalurMetrics->sum('sisa_tunggakan'),
            ],
        ];

        $agingRows = $applyPeriodScope(
            DB::table('tagihan')->where('status', 'belum_bayar'),
            'periode'
        )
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

        $growthYear = (int) $selectedYear;
        $growthJalurs = Jalur::orderBy('kode_jalur')->get(['id', 'kode_jalur', 'nama_jalur']);

        return response()->json([
            'success' => true,
            'data' => [
                'mode' => $mode,
                'basis' => $basis,
                'periode' => $periode,
                'tahun' => $selectedYear,
                'periods' => $allPeriods,
                'available_years' => $availableYears,
                'kpi' => [
                    'total_pelanggan_aktif' => $totalPelangganAktif,
                    'total_kas_masuk' => $totalKasMasukBulan,
                    'penerimaan_warga_total' => $penerimaanWargaTotal,
                    'lintas_periode_total' => $lintasPeriodeTotal,
                    'kas_setoran_cater' => $kasSetoranCaterBulan,
                    'kas_bendahara' => $kasBendaharaBulan,
                    'kas_cashless' => $kasMidtransBulan,
                    'kolektibilitas_pct' => $kolektibilitasPct,
                    'total_tagihan_terbit' => $totalTagihanTerbitBulan,
                    'total_tagihan_terbayar' => $totalTagihanTerbayarBulan,
                    'total_kas_di_cater' => $totalKasDiCater,
                    'cater_menunggak_kas' => $catersMenunggakKas,
                    'total_tunggakan' => $totalTunggakan,
                    'pelanggan_menunggak' => $pelangganMenunggak,
                    'pending_tarif_count' => VersiTarif::where('status', 'menunggu_persetujuan')->count(),
                    'pending_koreksi_count' => JejakKoreksi::where('status', 'menunggu')->count(),
                ],
                'jalur_metrics' => $jalurMetrics->values()->all(),
                'chart_volume' => $chartVolume,
                'chart_channel_mix' => $chartChannelMix,
                'chart_arrears_aging' => [
                    'labels' => array_column($agingBuckets, 'label'),
                    'counts' => array_column($agingBuckets, 'count'),
                    'totals' => array_column($agingBuckets, 'total_rp'),
                ],
                'chart_customer_growth' => $this->buildCustomerGrowthData($growthYear, null, null),
                'jalurs' => $growthJalurs->map(fn ($j) => [
                    'id' => $j->id,
                    'kode_jalur' => $j->kode_jalur,
                    'nama_jalur' => $j->nama_jalur,
                ])->values()->all(),
            ],
        ]);
    }

    public function customerGrowth(Request $request): JsonResponse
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

    public function tarifIndex(Request $request): JsonResponse
    {
        /** @var User $actor */
        $actor = $request->user();

        $pending = VersiTarif::with(['golongan.activeTarif', 'pengaju'])
            ->where('status', 'menunggu_persetujuan')
            ->latest('id')
            ->get();

        $active = VersiTarif::with(['golongan', 'penyetuju'])
            ->where('status', 'aktif')
            ->orderBy('golongan_id')
            ->get();

        $history = VersiTarif::with(['golongan', 'pengaju', 'penyetuju'])
            ->whereIn('status', ['aktif', 'nonaktif', 'ditolak'])
            ->latest('id')
            ->limit(30)
            ->get();

        $mapTarif = fn (VersiTarif $t) => [
            'id' => $t->id,
            'golongan_id' => $t->golongan_id,
            'kode_golongan' => $t->golongan?->kode_golongan ?? '-',
            'nama_golongan' => $t->golongan?->nama_golongan ?? '-',
            'nomor_versi' => (int) $t->nomor_versi,
            'tarif_per_m3' => (int) $t->tarif_per_m3,
            'biaya_abodemen' => (int) $t->biaya_abodemen,
            'biaya_admin' => (int) $t->biaya_admin,
            'subsidi' => (int) $t->subsidi,
            'berlaku_mulai' => $t->berlaku_mulai?->toDateString() ?? (string) $t->berlaku_mulai,
            'status' => $t->status,
            'diajukan_oleh_id' => $t->diajukan_oleh,
            'diajukan_oleh' => $t->pengaju?->name ?? '-',
            'disetujui_oleh' => $t->penyetuju?->name ?? null,
            'catatan_persetujuan' => $t->catatan_persetujuan,
            'is_self_proposed' => (int) $t->diajukan_oleh === (int) $actor->id,
            'tarif_aktif_saat_ini' => $t->golongan?->activeTarif?->tarif_per_m3 !== null
                ? (int) $t->golongan->activeTarif->tarif_per_m3
                : null,
        ];

        return response()->json([
            'success' => true,
            'data' => [
                'pending' => $pending->map($mapTarif)->values()->all(),
                'active' => $active->map($mapTarif)->values()->all(),
                'history' => $history->map($mapTarif)->values()->all(),
            ],
        ]);
    }

    public function tarifDecide(Request $request, VersiTarif $versiTarif): JsonResponse
    {
        $validated = $request->validate([
            'aksi' => ['required', 'in:setujui,tolak'],
            'catatan_persetujuan' => ['required', 'string', 'min:5', 'max:500'],
        ], [
            'catatan_persetujuan.required' => 'Catatan keputusan Pimpinan wajib diisi untuk jejak audit.',
        ]);

        if ($versiTarif->status !== 'menunggu_persetujuan') {
            return response()->json([
                'success' => false,
                'message' => 'Usulan versi tarif ini sudah diproses sebelumnya.',
            ], 422);
        }

        /** @var User $pimpinan */
        $pimpinan = $request->user();
        $versiTarif->load('golongan');
        $isSelfApproval = (int) $versiTarif->diajukan_oleh === (int) $pimpinan->id;

        DB::transaction(function () use ($versiTarif, $validated, $pimpinan, $request, $isSelfApproval): void {
            /** @var VersiTarif $locked */
            $locked = VersiTarif::lockForUpdate()->findOrFail($versiTarif->id);
            $before = [
                'status' => $locked->status,
                'tarif_per_m3' => (int) $locked->tarif_per_m3,
                'biaya_abodemen' => (int) $locked->biaya_abodemen,
            ];

            if ($validated['aksi'] === 'setujui') {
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
                    'self_approval' => $isSelfApproval,
                ],
                'status' => $validated['aksi'] === 'setujui' ? 'disetujui' : 'ditolak',
                'catatan_pimpinan' => trim($validated['catatan_persetujuan']),
                'disetujui_pada' => now(),
            ]);

            AuditLogger::log('pimpinan_tarif_' . $validated['aksi'], $pimpinan->id, 'versi_tarif', $locked->id, [
                'actor_roles' => $pimpinan->roleNames(),
                'self_approval' => $isSelfApproval,
                'golongan' => $versiTarif->golongan?->nama_golongan,
                'nomor_versi' => $locked->nomor_versi,
                'tarif_per_m3' => (int) $locked->tarif_per_m3,
                'catatan' => trim($validated['catatan_persetujuan']),
            ], $request);
        });

        $msg = $validated['aksi'] === 'setujui'
            ? "Versi tarif v{$versiTarif->nomor_versi} ({$versiTarif->golongan?->nama_golongan}) disetujui & resmi aktif."
            : "Usulan versi tarif v{$versiTarif->nomor_versi} ditolak dengan catatan audit.";

        return response()->json([
            'success' => true,
            'message' => $msg,
        ]);
    }

    public function auditIndex(Request $request): JsonResponse
    {
        /** @var User $actor */
        $actor = $request->user();
        $search = trim((string) $request->query('q', ''));

        $koreksiList = JejakKoreksi::with(['pemohon', 'penyetuju'])
            ->whereIn('entitas_tipe', ['setoran_cater', 'pembacaan_meter', 'pembayaran', 'putus_sementara'])
            ->latest('id')
            ->limit(60)
            ->get();

        $setoranIds = $koreksiList->where('entitas_tipe', 'setoran_cater')->pluck('entitas_id')->unique()->all();
        $setoranMap = empty($setoranIds)
            ? collect()
            : SetoranCater::with(['cater', 'bendahara'])->whereIn('id', $setoranIds)->get()->keyBy('id');

        $readingIds = $koreksiList->where('entitas_tipe', 'pembacaan_meter')->pluck('entitas_id')->unique()->all();
        $readingMap = empty($readingIds)
            ? collect()
            : PembacaanMeter::with(['pelanggan.jalur', 'tagihan', 'fotoMeter', 'cater'])->whereIn('id', $readingIds)->get()->keyBy('id');

        $paymentIds = $koreksiList->where('entitas_tipe', 'pembayaran')->pluck('entitas_id')->unique()->all();
        $paymentMap = empty($paymentIds)
            ? collect()
            : Pembayaran::with(['tagihan.pelanggan', 'penerima'])->whereIn('id', $paymentIds)->get()->keyBy('id');

        $disconnectIds = $koreksiList->where('entitas_tipe', 'putus_sementara')->pluck('entitas_id')->unique()->all();
        $disconnectMap = empty($disconnectIds)
            ? collect()
            : Pelanggan::with(['jalur', 'golongan'])->whereIn('id', $disconnectIds)->get()->keyBy('id');

        $mappedKoreksi = $koreksiList->map(function (JejakKoreksi $k) use ($actor, $setoranMap, $readingMap, $paymentMap, $disconnectMap) {
            $detail = [];
            if ($k->entitas_tipe === 'setoran_cater' && isset($setoranMap[$k->entitas_id])) {
                $s = $setoranMap[$k->entitas_id];
                $detail = [
                    'kode_setoran' => $s->kode_setoran,
                    'cater_name' => $s->cater?->name ?? '-',
                    'bendahara_name' => $s->bendahara?->name ?? '-',
                    'nominal_fisik' => (int) $s->total_nominal_fisik,
                    'periode' => $s->periode,
                ];
            } elseif ($k->entitas_tipe === 'pembacaan_meter' && isset($readingMap[$k->entitas_id])) {
                $r = $readingMap[$k->entitas_id];
                $detail = [
                    'nomor_id_pelanggan' => $r->pelanggan?->nomor_id_pelanggan ?? '-',
                    'nama_pelanggan' => $r->pelanggan?->nama_lengkap ?? '-',
                    'periode' => $r->periode,
                    'stan_lalu' => (int) $r->stan_lalu,
                    'stan_kini' => (int) $r->stan_kini,
                    'pemakaian_m3' => (int) $r->pemakaian_m3,
                    'total_tagihan' => (int) ($r->tagihan?->total_tagihan ?? 0),
                    'photo_url' => $r->fotoMeter?->mediaUrl(),
                ];
            } elseif ($k->entitas_tipe === 'pembayaran' && isset($paymentMap[$k->entitas_id])) {
                $p = $paymentMap[$k->entitas_id];
                $detail = [
                    'nomor_bukti' => $p->nomor_bukti,
                    'nomor_id_pelanggan' => $p->tagihan?->pelanggan?->nomor_id_pelanggan ?? '-',
                    'nama_pelanggan' => $p->tagihan?->pelanggan?->nama_lengkap ?? '-',
                    'periode' => $p->tagihan?->periode ?? '-',
                    'nominal_bayar' => (int) $p->nominal_bayar,
                    'status_dana' => $p->status_dana,
                ];
            } elseif ($k->entitas_tipe === 'putus_sementara' && isset($disconnectMap[$k->entitas_id])) {
                $pel = $disconnectMap[$k->entitas_id];
                $detail = [
                    'pelanggan_id' => $pel->id,
                    'nomor_id_pelanggan' => $pel->nomor_id_pelanggan,
                    'nama_pelanggan' => $pel->nama_lengkap,
                    'nama_jalur' => $pel->jalur?->nama_jalur ?? '-',
                    'status_saat_ini' => $pel->status,
                    'consecutive_unpaid_months' => (int) ($k->nilai_sebelum['consecutive_unpaid_months'] ?? 0),
                    'total_tunggakan' => (int) ($k->nilai_sebelum['total_tunggakan'] ?? 0),
                ];
            }

            return [
                'id' => $k->id,
                'entitas_tipe' => $k->entitas_tipe,
                'entitas_id' => $k->entitas_id,
                'status' => $k->status,
                'alasan_koreksi' => $k->alasan_koreksi,
                'pemohon_id' => $k->pemohon_id,
                'pemohon_name' => $k->pemohon?->name ?? '-',
                'penyetuju_name' => $k->penyetuju?->name ?? null,
                'catatan_pimpinan' => $k->catatan_pimpinan,
                'nilai_sebelum' => $k->nilai_sebelum,
                'nilai_sesudah' => $k->nilai_sesudah,
                'is_self_requested' => (int) $k->pemohon_id === (int) $actor->id,
                'created_at' => $k->created_at?->toIso8601String(),
                'disetujui_pada' => $k->disetujui_pada?->toIso8601String(),
                'detail' => $detail,
            ];
        })->values()->all();

        $auditLogsQuery = AuditLog::with('actor.role')->latest('id');
        if ($search !== '') {
            $auditLogsQuery->where(function ($q) use ($search) {
                $q->where('action', 'like', "%{$search}%")
                    ->orWhere('entity_type', 'like', "%{$search}%")
                    ->orWhereHas('actor', fn ($u) => $u->where('name', 'like', "%{$search}%"));
            });
        }
        $auditLogs = $auditLogsQuery->limit(50)->get()->map(fn (AuditLog $a) => [
            'id' => $a->id,
            'action' => $a->action,
            'entity_type' => $a->entity_type,
            'entity_id' => $a->entity_id,
            'actor_name' => $a->actor?->name ?? 'Sistem',
            'ip_address' => $a->ip_address,
            'metadata' => $a->metadata,
            'created_at' => $a->created_at?->toIso8601String(),
        ])->values()->all();

        $loginHistories = LoginHistory::with('user')->latest('id')->limit(30)->get()->map(fn (LoginHistory $l) => [
            'id' => $l->id,
            'username' => $l->username_attempt,
            'user_name' => $l->user?->name ?? '-',
            'platform' => $l->platform,
            'success' => (bool) $l->success,
            'reason' => $l->reason,
            'ip_address' => $l->ip_address,
            'created_at' => $l->created_at?->toIso8601String(),
        ])->values()->all();

        return response()->json([
            'success' => true,
            'data' => [
                'pending_count' => $koreksiList->where('status', 'menunggu')->count(),
                'koreksi' => $mappedKoreksi,
                'audit_logs' => $auditLogs,
                'login_histories' => $loginHistories,
            ],
        ]);
    }

    public function resolveKoreksi(Request $request, JejakKoreksi $koreksi): JsonResponse
    {
        $validated = $request->validate([
            'aksi' => ['required', 'in:setujui,tolak'],
            'catatan_pimpinan' => ['required', 'string', 'min:5', 'max:500'],
            'stan_kini_baru' => ['nullable', 'integer', 'min:0'],
        ], [
            'catatan_pimpinan.required' => 'Catatan keputusan Pimpinan wajib diisi untuk jejak audit.',
        ]);

        if ($koreksi->status !== 'menunggu') {
            return response()->json([
                'success' => false,
                'message' => 'Permohonan koreksi ini sudah diproses sebelumnya.',
            ], 422);
        }

        /** @var User $pimpinan */
        $pimpinan = $request->user();
        $catatan = trim($validated['catatan_pimpinan']);
        $isSelfApproval = (int) $koreksi->pemohon_id === (int) $pimpinan->id;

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
                    'actor_roles' => $pimpinan->roleNames(),
                    'self_approval' => $isSelfApproval,
                    'aksi' => $validated['aksi'],
                    'setoran_id' => $setoran->id,
                ], $request);

                return response()->json([
                    'success' => true,
                    'message' => $validated['aksi'] === 'setujui'
                        ? "Setoran {$setoran->kode_setoran} berhasil dibatalkan & saldo kewajiban Cater dikembalikan."
                        : "Permohonan pembatalan setoran {$setoran->kode_setoran} ditolak.",
                ]);
            }

            if ($koreksi->entitas_tipe === 'pembayaran') {
                DB::transaction(function () use ($koreksi, $validated, $pimpinan, $catatan, $request, $isSelfApproval): void {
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
                        'actor_roles' => $pimpinan->roleNames(),
                        'self_approval' => $isSelfApproval,
                        'aksi' => $validated['aksi'],
                        'pembayaran_id' => $pay->id,
                    ], $request);
                });

                return response()->json([
                    'success' => true,
                    'message' => $validated['aksi'] === 'setujui'
                        ? 'Pembayaran tunai salah input dibatalkan & tagihan dikembalikan ke Belum Bayar.'
                        : 'Permohonan pembatalan pembayaran ditolak.',
                ]);
            }

            if ($koreksi->entitas_tipe === 'pembacaan_meter') {
                $revisedTagihan = null;
                DB::transaction(function () use ($koreksi, $validated, $pimpinan, $catatan, $request, $isSelfApproval, &$revisedTagihan): void {
                    $reading = PembacaanMeter::with('tagihan')->lockForUpdate()->findOrFail($koreksi->entitas_id);
                    $stanBaru = $validated['stan_kini_baru']
                        ?? ($koreksi->nilai_sesudah['stan_kini_rekomendasi_admin'] ?? null)
                        ?? ($koreksi->nilai_sesudah['stan_kini_usulan'] ?? null);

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
                        'actor_roles' => $pimpinan->roleNames(),
                        'self_approval' => $isSelfApproval,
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

                return response()->json([
                    'success' => true,
                    'message' => $validated['aksi'] === 'setujui'
                        ? 'Koreksi angka meter disetujui Pimpinan & nominal tagihan diperbarui.'
                        : 'Laporan koreksi angka meter ditolak.',
                ]);
            }

            if ($koreksi->entitas_tipe === 'putus_sementara') {
                DB::transaction(function () use ($koreksi, $validated, $pimpinan, $catatan, $request, $isSelfApproval): void {
                    $pelanggan = Pelanggan::lockForUpdate()->findOrFail($koreksi->entitas_id);
                    if ($validated['aksi'] === 'setujui') {
                        $pelanggan->update(['status' => 'putus_sementara']);
                    }

                    $koreksi->update([
                        'penyetuju_id' => $pimpinan->id,
                        'status' => $validated['aksi'] === 'setujui' ? 'disetujui' : 'ditolak',
                        'catatan_pimpinan' => $catatan,
                        'disetujui_pada' => now(),
                    ]);

                    AuditLogger::log('pimpinan_resolve_putus_sementara', $pimpinan->id, 'pelanggan', $pelanggan->id, [
                        'actor_roles' => $pimpinan->roleNames(),
                        'self_approval' => $isSelfApproval,
                        'aksi' => $validated['aksi'],
                        'nomor_id_pelanggan' => $pelanggan->nomor_id_pelanggan,
                        'koreksi_id' => $koreksi->id,
                    ], $request);
                });

                return response()->json([
                    'success' => true,
                    'message' => $validated['aksi'] === 'setujui'
                        ? 'Pengajuan disetujui: status pelanggan diubah menjadi Putus Sementara.'
                        : 'Pengajuan pemutusan sementara ditolak.',
                ]);
            }

            return response()->json(['success' => false, 'message' => 'Tipe koreksi tidak dikenali.'], 422);
        } catch (DomainException $e) {
            return response()->json(['success' => false, 'message' => $e->getMessage()], 422);
        }
    }

    public function laporanIndex(Request $request): JsonResponse
    {
        $periods = PeriodePencatatan::orderByDesc('periode')->pluck('periode')->values()->all();
        $jalurs = Jalur::orderBy('kode_jalur')->get(['id', 'kode_jalur', 'nama_jalur']);
        $selectedPeriode = trim((string) ($request->query('periode') ?: (PeriodePencatatan::active()?->periode ?? now()->format('Y-m'))));
        $selectedJalurId = $request->query('jalur_id') ? (int) $request->query('jalur_id') : null;
        $basis = trim((string) $request->query('basis', 'periode'));
        if (! in_array($basis, ['periode', 'kas'], true)) {
            $basis = 'periode';
        }

        $report = $this->buildStrategicReportData($selectedPeriode, $selectedJalurId, $basis);

        return response()->json([
            'success' => true,
            'data' => [
                'periode' => $selectedPeriode,
                'basis' => $basis,
                'jalur_id' => $selectedJalurId,
                'periods' => $periods,
                'jalurs' => $jalurs->map(fn ($j) => [
                    'id' => $j->id,
                    'kode_jalur' => $j->kode_jalur,
                    'nama_jalur' => $j->nama_jalur,
                ])->values()->all(),
                'rows' => $report['rows']->values()->all(),
                'totals' => $report['totals'],
                'is_empty_period' => $report['isEmptyPeriod'],
                'midtrans_settlement_count' => $report['midtransSettlementCount'],
                'signatories' => AppSetting::signatoryPayload(),
            ],
        ]);
    }

    public function exportLaporanPdf(Request $request): Response
    {
        $periode = trim((string) ($request->query('periode') ?: (PeriodePencatatan::active()?->periode ?? now()->format('Y-m'))));
        $jalurId = $request->query('jalur_id') ? (int) $request->query('jalur_id') : null;
        $basis = trim((string) $request->query('basis', 'periode'));
        if (! in_array($basis, ['periode', 'kas'], true)) {
            $basis = 'periode';
        }
        $ttdPimpinanId = $request->query('ttd_pimpinan_id') ? (int) $request->query('ttd_pimpinan_id') : null;
        $report = $this->buildStrategicReportData($periode, $jalurId, $basis);

        $pimpinanName = AppSetting::resolveSignatoryName(Role::PIMPINAN, $ttdPimpinanId, $request->user());

        $pdf = Pdf::loadView('pdf.laporan-strategis', array_merge($report, [
            'periode' => $periode,
            'pimpinanName' => $pimpinanName,
            'generatedAt' => now()->format('d M Y, H:i') . ' WIB',
        ]))->setPaper('a4', 'landscape');

        $suffix = $basis === 'kas' ? '-kas' : '';
        return $pdf->download("laporan-strategis-kpspams-{$periode}{$suffix}.pdf");
    }

    public function exportLaporanExcel(Request $request): StreamedResponse
    {
        $periode = trim((string) ($request->query('periode') ?: (PeriodePencatatan::active()?->periode ?? now()->format('Y-m'))));
        $jalurId = $request->query('jalur_id') ? (int) $request->query('jalur_id') : null;
        $basis = trim((string) $request->query('basis', 'periode'));
        if (! in_array($basis, ['periode', 'kas'], true)) {
            $basis = 'periode';
        }
        $report = $this->buildStrategicReportData($periode, $jalurId, $basis);

        $spreadsheet = new Spreadsheet();
        $sheet = $spreadsheet->getActiveSheet();
        $sheet->setTitle('Laporan Strategis');

        $org = AppSetting::organizationProfilePayload();
        $basisLabel = $basis === 'kas' ? 'BASIS TANGGAL BAYAR' : 'BASIS PERIODE TAGIHAN';
        $sheet->setCellValue('A1', 'LAPORAN STRATEGIS PIMPINAN — ' . strtoupper($org['org_name']));
        $sheet->setCellValue('A2', trim(($org['kop_line_desa_kec'] ?: '') . ($org['kop_line_kab_prov'] ? ', ' . $org['kop_line_kab_prov'] : '')) . " — Periode: {$periode} ({$basisLabel})");
        $sheet->mergeCells('A1:K1');
        $sheet->mergeCells('A2:K2');
        $sheet->getStyle('A1')->getFont()->setBold(true)->setSize(13);
        $logoFile = AppSetting::resolveOrgLogoFilePath();
        if ($logoFile && is_file($logoFile)) {
            try {
                $drawing = new \PhpOffice\PhpSpreadsheet\Worksheet\Drawing();
                $drawing->setName('Logo KP');
                $drawing->setPath($logoFile);
                $drawing->setHeight(38);
                $drawing->setCoordinates('K1');
                $drawing->setWorksheet($sheet);
                $sheet->getRowDimension(1)->setRowHeight(28);
            } catch (\Throwable) {
                // fallback tanpa gambar jika format tidak didukung GD
            }
        }

        $headers = [
            'A4' => 'Jalur', 'B4' => 'Pengampu Jalur', 'C4' => 'Pelanggan Aktif', 'D4' => 'Volume Air (m³)',
            'E4' => 'Tagihan Terbit (Rp)', 'F4' => 'Tunai Cater (Rp)', 'G4' => 'Tunai Bendahara (Rp)',
            'H4' => 'Cashless (Rp)', 'I4' => 'Sisa Tunggakan (Rp)', 'J4' => 'Saldo Mengendap (Rp)',
            'K4' => 'Kolektibilitas (%)',
        ];
        foreach ($headers as $cell => $label) {
            $sheet->setCellValue($cell, $label);
        }
        $sheet->getStyle('A4:K4')->getFont()->setBold(true);
        $sheet->getStyle('A4:K4')->getFill()->setFillType(Fill::FILL_SOLID)->getStartColor()->setARGB('FFEFF6FF');
        $sheet->getStyle('A4:K4')->getAlignment()->setHorizontal(Alignment::HORIZONTAL_CENTER);

        $rowNum = 5;
        foreach ($report['rows'] as $row) {
            $sheet->setCellValue('A' . $rowNum, $row['nama_jalur'] . ' (Kode ' . $row['kode_jalur'] . ')');
            $sheet->setCellValue('B' . $rowNum, $row['pengampu_label'] ?? '-');
            $sheet->setCellValue('C' . $rowNum, $row['pelanggan_aktif']);
            $sheet->setCellValue('D' . $rowNum, $row['volume_m3']);
            $sheet->setCellValue('E' . $rowNum, $row['total_tagihan']);
            $sheet->setCellValue('F' . $rowNum, $row['tunai_cater']);
            $sheet->setCellValue('G' . $rowNum, $row['tunai_bendahara']);
            $sheet->setCellValue('H' . $rowNum, $row['digital_midtrans']);
            $sheet->setCellValue('I' . $rowNum, $row['sisa_tunggakan']);
            $sheet->setCellValue('J' . $rowNum, $row['saldo_mengendap'] ?? 0);
            $sheet->setCellValue('K' . $rowNum, $row['kolektibilitas_pct']);
            $rowNum++;
        }

        $t = $report['totals'];
        $sheet->setCellValue('A' . $rowNum, 'TOTAL KESELURUHAN');
        $sheet->setCellValue('B' . $rowNum, '-');
        $sheet->setCellValue('C' . $rowNum, $t['pelanggan_aktif']);
        $sheet->setCellValue('D' . $rowNum, $t['volume_m3']);
        $sheet->setCellValue('E' . $rowNum, $t['total_tagihan']);
        $sheet->setCellValue('F' . $rowNum, $t['tunai_cater']);
        $sheet->setCellValue('G' . $rowNum, $t['tunai_bendahara']);
        $sheet->setCellValue('H' . $rowNum, $t['digital_midtrans']);
        $sheet->setCellValue('I' . $rowNum, $t['sisa_tunggakan']);
        $sheet->setCellValue('J' . $rowNum, $t['total_saldo_mengendap'] ?? 0);
        $sheet->setCellValue('K' . $rowNum, $t['kolektibilitas_pct']);
        $sheet->getStyle("A{$rowNum}:K{$rowNum}")->getFont()->setBold(true);

        foreach (range('A', 'K') as $col) {
            $sheet->getColumnDimension($col)->setAutoSize(true);
        }

        return response()->streamDownload(function () use ($spreadsheet): void {
            $writer = new Xlsx($spreadsheet);
            $writer->save('php://output');
        }, "laporan-strategis-kpspams-{$periode}.xlsx", [
            'Content-Type' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        ]);
    }

    private function buildCustomerGrowthData(int $year, ?int $month, ?int $jalurId): array
    {
        $allJalurs = Jalur::orderBy('kode_jalur')->get(['id', 'kode_jalur', 'nama_jalur']);
        $targetJalurs = $jalurId ? $allJalurs->where('id', $jalurId)->values() : $allJalurs;
        $monthLabels = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
        $monthFull = [
            1 => 'Januari', 2 => 'Februari', 3 => 'Maret', 4 => 'April',
            5 => 'Mei', 6 => 'Juni', 7 => 'Juli', 8 => 'Agustus',
            9 => 'September', 10 => 'Oktober', 11 => 'November', 12 => 'Desember',
        ];

        $customers = DB::table('pelanggan')->select('jalur_id', 'tanggal_bergabung', 'created_at')->get();
        $yearsSet = [(int) now()->format('Y') => true, $year => true];
        $monthlyByJalur = [];
        foreach ($allJalurs as $j) {
            $monthlyByJalur[$j->id] = array_fill(1, 12, 0);
        }

        foreach ($customers as $c) {
            $rawDate = $c->tanggal_bergabung ?: ($c->created_at ? substr((string) $c->created_at, 0, 10) : null);
            if (!$rawDate || !preg_match('/^(\d{4})-(\d{2})/', (string) $rawDate, $m)) {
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
        $palette = ['#0959B8', '#0E7AE6', '#0F9D58', '#E67E22', '#6366F1'];

        if ($month !== null) {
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

    private function buildStrategicJalurRows(string $periodeOrLike, ?int $jalurId, bool $isLike = false, string $basis = 'periode')
    {
        $jalurs = Jalur::with(['activePenugasan.cater:id,name'])
            ->when($jalurId, fn ($q) => $q->where('id', $jalurId))
            ->orderBy('kode_jalur')
            ->get();

        // Hitung saldo kas mengendap per petugas cater (scoped ke periode/tahun laporan)
        $scopedPeriode = (! $isLike && preg_match('/^\d{4}-\d{2}$/', $periodeOrLike))
            ? $periodeOrLike
            : (PeriodePencatatan::active()?->periode ?? now()->format('Y-m'));
        $yearPrefix = $isLike ? rtrim($periodeOrLike, '%') : null;
        $catersOverview = $this->ledgerService->getAllCatersOverview($scopedPeriode);
        $saldoByCaterId = [];
        $saldoTotalByCaterId = [];
        foreach ($catersOverview as $co) {
            $cid = (int) ($co['cater']['id'] ?? 0);
            if ($cid <= 0) {
                continue;
            }
            $rincian = collect($co['summary']['rincian_per_periode'] ?? [])->filter(function (array $row) use ($isLike, $yearPrefix, $periodeOrLike): bool {
                $p = (string) ($row['periode'] ?? '');
                return $isLike && $yearPrefix !== null
                    ? str_starts_with($p, $yearPrefix)
                    : $p === $periodeOrLike;
            });
            $saldoByCaterId[$cid] = (int) $rincian->sum('sisa_kewajiban');
            $saldoTotalByCaterId[$cid] = (int) ($co['summary']['total_sisa_belum_disetor'] ?? 0);
        }

        $rangeStart = null;
        $rangeEnd = null;
        if ($basis === 'kas' && ! $isLike && preg_match('/^\d{4}-\d{2}$/', $periodeOrLike)) {
            $rangeStart = Carbon::createFromFormat('Y-m', $periodeOrLike)->startOfMonth();
            $rangeEnd = Carbon::createFromFormat('Y-m', $periodeOrLike)->endOfMonth();
        }

        return $jalurs->map(function (Jalur $j) use ($periodeOrLike, $isLike, $basis, $rangeStart, $rangeEnd, $saldoByCaterId, $saldoTotalByCaterId): array {
            $pelangganAktif = Pelanggan::where('jalur_id', $j->id)->where('status', 'aktif')->count();
            $pengampuItems = $j->activePenugasan
                ->filter(fn ($p) => $p->cater !== null)
                ->map(fn ($p) => [
                    'id' => (int) $p->cater->id,
                    'name' => (string) $p->cater->name,
                    'saldo_periode' => (int) ($saldoByCaterId[(int) $p->cater->id] ?? 0),
                    'saldo_total' => (int) ($saldoTotalByCaterId[(int) $p->cater->id] ?? 0),
                ])
                ->unique('id')
                ->values();
            $pengampuNames = $pengampuItems->pluck('name')->all();
            $saldoMengendap = (int) $pengampuItems->sum('saldo_periode');
            $saldoMengendapAllTime = (int) $pengampuItems->sum('saldo_total');

            $billAggQuery = DB::table('tagihan')
                ->join('pelanggan', 'pelanggan.id', '=', 'tagihan.pelanggan_id')
                ->where('pelanggan.jalur_id', $j->id);
            $billAgg = ($isLike
                ? $billAggQuery->where('tagihan.periode', 'like', $periodeOrLike)
                : $billAggQuery->where('tagihan.periode', $periodeOrLike))
                ->selectRaw("
                    COUNT(tagihan.id) as jumlah_tagihan,
                    COALESCE(SUM(tagihan.pemakaian_m3), 0) as volume_m3,
                    COALESCE(SUM(tagihan.total_tagihan), 0) as total_tagihan,
                    COALESCE(SUM(CASE WHEN tagihan.status = 'belum_bayar' THEN tagihan.total_tagihan ELSE 0 END), 0) as sisa_tunggakan,
                    COALESCE(SUM(CASE WHEN tagihan.status IN ('lunas', 'menunggu_verifikasi_setoran') THEN tagihan.total_tagihan ELSE 0 END), 0) as total_terbayar
                ")
                ->first();

            $payAggQuery = DB::table('pembayaran')
                ->join('tagihan', 'tagihan.id', '=', 'pembayaran.tagihan_id')
                ->join('pelanggan', 'pelanggan.id', '=', 'tagihan.pelanggan_id')
                ->where('pelanggan.jalur_id', $j->id)
                ->where('pembayaran.status_dana', '!=', 'dibatalkan');
            $payAgg = ($basis === 'kas' && $rangeStart && $rangeEnd
                ? $payAggQuery->whereBetween('pembayaran.tanggal_bayar', [$rangeStart, $rangeEnd])
                : ($isLike
                    ? $payAggQuery->where('tagihan.periode', 'like', $periodeOrLike)
                    : $payAggQuery->where('tagihan.periode', $periodeOrLike)))
                ->selectRaw("
                    COALESCE(SUM(CASE WHEN pembayaran.kanal_bayar = 'tunai_cater' THEN pembayaran.nominal_bayar ELSE 0 END), 0) as tunai_cater,
                    COALESCE(SUM(CASE WHEN pembayaran.kanal_bayar = 'tunai_bendahara' THEN pembayaran.nominal_bayar ELSE 0 END), 0) as tunai_bendahara,
                    COALESCE(SUM(CASE WHEN pembayaran.kanal_bayar = 'midtrans' THEN pembayaran.nominal_bayar ELSE 0 END), 0) as digital_midtrans
                ")
                ->first();

            $totalTagihan = (int) ($billAgg->total_tagihan ?? 0);
            $totalTerbayar = (int) ($billAgg->total_terbayar ?? 0);

            return [
                'jalur_id' => $j->id,
                'kode_jalur' => $j->kode_jalur,
                'nama_jalur' => $j->nama_jalur,
                'pengampu_ids' => $pengampuItems->pluck('id')->all(),
                'pengampu_jalur' => $pengampuNames,
                'pengampu_label' => empty($pengampuNames) ? 'Belum ditugaskan' : implode(', ', $pengampuNames),
                'saldo_mengendap' => $saldoMengendap,
                'saldo_mengendap_total' => $saldoMengendapAllTime,
                'pelanggan_aktif' => $pelangganAktif,
                'jumlah_tagihan' => (int) ($billAgg->jumlah_tagihan ?? 0),
                'volume_m3' => (int) ($billAgg->volume_m3 ?? 0),
                'total_tagihan' => $totalTagihan,
                'total_terbayar' => $totalTerbayar,
                'tunai_cater' => (int) ($payAgg->tunai_cater ?? 0),
                'tunai_bendahara' => (int) ($payAgg->tunai_bendahara ?? 0),
                'digital_midtrans' => (int) ($payAgg->digital_midtrans ?? 0),
                'sisa_tunggakan' => (int) ($billAgg->sisa_tunggakan ?? 0),
                'kolektibilitas_pct' => $totalTagihan > 0 ? round(($totalTerbayar / $totalTagihan) * 100, 1) : 0.0,
            ];
        });
    }

    private function buildStrategicReportData(string $periode, ?int $jalurId, string $basis = 'periode'): array
    {
        $rows = $this->buildStrategicJalurRows($periode, $jalurId, false, $basis);
        $totalTagihan = (int) $rows->sum('total_tagihan');
        $totalTerbayar = (int) $rows->sum('total_terbayar');
        $totalJumlahTagihan = (int) $rows->sum('jumlah_tagihan');

        // Hindari double-counting bila 1 petugas mengampu lebih dari 1 jalur
        $countedCaterSaldo = [];
        $countedCaterSaldoTotal = [];
        $catersOverview = $this->ledgerService->getAllCatersOverview($periode);
        $saldoByCid = [];
        $saldoTotalByCid = [];
        foreach ($catersOverview as $co) {
            $cid = (int) ($co['cater']['id'] ?? 0);
            if ($cid <= 0) {
                continue;
            }
            $saldoByCid[$cid] = (int) collect($co['summary']['rincian_per_periode'] ?? [])
                ->filter(fn (array $row) => (string) ($row['periode'] ?? '') === $periode)
                ->sum('sisa_kewajiban');
            $saldoTotalByCid[$cid] = (int) ($co['summary']['total_sisa_belum_disetor'] ?? 0);
        }
        foreach ($rows as $r) {
            foreach ($r['pengampu_ids'] ?? [] as $cid) {
                if (! array_key_exists($cid, $countedCaterSaldo)) {
                    $countedCaterSaldo[$cid] = (int) ($saldoByCid[$cid] ?? 0);
                    $countedCaterSaldoTotal[$cid] = (int) ($saldoTotalByCid[$cid] ?? 0);
                }
            }
        }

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
            'total_saldo_mengendap' => array_sum($countedCaterSaldo),
            'total_saldo_mengendap_all_time' => array_sum($countedCaterSaldoTotal),
            'kolektibilitas_pct' => $totalTagihan > 0 ? round(($totalTerbayar / $totalTagihan) * 100, 1) : 0.0,
        ];

        $isEmptyPeriod = $totalJumlahTagihan === 0;
        $midtransSettlementCount = TransaksiPaymentGateway::whereIn('transaction_status', ['settlement', 'capture'])
            ->whereHas('tagihan', fn ($q) => $q->where('periode', $periode))
            ->count();

        return compact('rows', 'totals', 'isEmptyPeriod', 'midtransSettlementCount');
    }
}
