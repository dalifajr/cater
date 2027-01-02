<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\AppSetting;
use App\Models\Golongan;
use App\Models\Jalur;
use App\Models\JejakKoreksi;
use App\Models\Pelanggan;
use App\Models\PembacaanMeter;
use App\Models\Pembayaran;
use App\Models\PeriodePencatatan;
use App\Models\Role;
use App\Models\SetoranCater;
use App\Models\Tagihan;
use App\Models\TransaksiPaymentGateway;
use App\Models\User;
use App\Services\AndroidListenerGatewayService;
use App\Services\AuditLogger;
use App\Services\BillingService;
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

class BendaharaApiController extends Controller
{
    public function __construct(
        private readonly CaterCashLedgerService $ledgerService,
        private readonly MidtransService $midtransService,
        private readonly AndroidListenerGatewayService $gatewayService,
        private readonly BillingService $billingService,
    ) {}

    public function setoranIndex(Request $request): JsonResponse
    {
        $activePeriod = PeriodePencatatan::active();
        $periode = trim((string) ($request->query('periode') ?: ($activePeriod?->periode ?? now()->format('Y-m'))));
        $catersOverview = $this->ledgerService->getAllCatersOverview($periode);

        $caters = $catersOverview->map(function ($item) {
            /** @var User $c */
            $c = $item['cater'];
            $summary = $item['summary'];
            $riwayat = SetoranCater::with(['bendahara:id,name', 'alokasi'])
                ->where('cater_id', $c->id)
                ->latest('tanggal_serah_terima')
                ->latest('id')
                ->limit(15)
                ->get()
                ->map(fn (SetoranCater $s) => [
                    'id' => $s->id,
                    'kode_setoran' => $s->kode_setoran,
                    'periode' => $s->periode,
                    'nominal_fisik' => (int) $s->total_nominal_fisik,
                    'sisa_sebelum' => (int) $s->sisa_sebelum_setor,
                    'sisa_sesudah' => (int) $s->sisa_sesudah_setor,
                    'status' => $s->status,
                    'bendahara_name' => $s->bendahara?->name ?? '-',
                    'tanggal_serah_terima' => $s->tanggal_serah_terima?->toIso8601String(),
                    'catatan' => $s->catatan,
                ])->values()->all();

            return [
                'cater_id' => $c->id,
                'name' => $c->name,
                'username' => $c->username,
                'jalur_labels' => $item['jalur_labels'],
                'summary' => $summary,
                'riwayat_setoran' => $riwayat,
            ];
        })->values()->all();

        $pendingPaymentErrors = JejakKoreksi::with(['pemohon:id,name,username'])
            ->where('entitas_tipe', 'pembayaran')
            ->where('status', 'menunggu')
            ->latest('id')
            ->get()
            ->map(fn (JejakKoreksi $k) => [
                'id' => $k->id,
                'entitas_id' => $k->entitas_id,
                'pemohon_name' => $k->pemohon?->name ?? '-',
                'alasan_koreksi' => $k->alasan_koreksi,
                'nilai_sebelum' => $k->nilai_sebelum,
                'nilai_sesudah' => $k->nilai_sesudah,
                'created_at' => $k->created_at?->toIso8601String(),
            ])->values()->all();

        return response()->json([
            'success' => true,
            'data' => [
                'periode' => $periode,
                'caters' => $caters,
                'pending_payment_errors' => $pendingPaymentErrors,
            ],
        ]);
    }

    public function setoranCaterDetail(Request $request, User $cater): JsonResponse
    {
        $activePeriode = PeriodePencatatan::active()?->periode ?? now()->format('Y-m');
        $tahunFilter = trim((string) $request->query('tahun', ''));
        $periodeFilter = trim((string) $request->query('periode', ''));

        $cater->load(['penugasanCater' => fn ($q) => $q->where('is_active', true)->with('jalur')]);
        $summary = $this->ledgerService->getCaterSummary($cater->id, $activePeriode);

        $periodDisetorMap = collect($summary['rincian_per_periode'])
            ->pluck('total_sudah_disetor', 'periode');

        $allPayments = Pembayaran::with([
            'tagihan.pelanggan.jalur',
            'tagihan.pelanggan.golongan',
            'tagihan.pembacaanMeter.fotoMeter',
            'tagihan.pembacaanMeter.cater:id,name',
        ])
            ->where('diterima_oleh', $cater->id)
            ->where('kanal_bayar', 'tunai_cater')
            ->where('status_dana', '!=', 'dibatalkan')
            ->orderBy('nominal_bayar')
            ->orderBy('id')
            ->get();

        $coverageByPaymentId = [];
        foreach ($allPayments->groupBy(fn (Pembayaran $p) => (string) ($p->tagihan?->periode ?? '-')) as $per => $group) {
            $covMap = $this->ledgerService->computePaymentCoverageMap(
                $group,
                (int) ($periodDisetorMap->get($per) ?? 0)
            );
            foreach ($covMap as $payId => $cov) {
                $coverageByPaymentId[$payId] = $cov;
            }
        }

        $allSetoran = SetoranCater::with(['bendahara:id,name', 'alokasi'])
            ->where('cater_id', $cater->id)
            ->latest('tanggal_serah_terima')
            ->latest('id')
            ->limit(100)
            ->get();

        $availablePeriodes = $allPayments
            ->map(fn (Pembayaran $p) => (string) ($p->tagihan?->periode ?? ''))
            ->merge($allSetoran->pluck('periode'))
            ->filter(fn ($p) => preg_match('/^\d{4}-\d{2}$/', (string) $p) === 1)
            ->unique()
            ->sortDesc()
            ->values()
            ->all();

        $availableYears = collect($availablePeriodes)
            ->map(fn ($p) => substr((string) $p, 0, 4))
            ->unique()
            ->sortDesc()
            ->values()
            ->all();

        $filteredPayments = $allPayments->filter(function (Pembayaran $p) use ($tahunFilter, $periodeFilter) {
            $per = (string) ($p->tagihan?->periode ?? '');
            if ($periodeFilter !== '' && $per !== $periodeFilter) {
                return false;
            }
            if ($tahunFilter !== '' && ! str_starts_with($per, $tahunFilter . '-')) {
                return false;
            }
            return true;
        })->sortByDesc(fn (Pembayaran $p) => (string) ($p->tagihan?->periode ?? '') . '-' . str_pad((string) $p->id, 10, '0', STR_PAD_LEFT))
            ->values();

        $filteredSetoran = $allSetoran->filter(function (SetoranCater $s) use ($tahunFilter, $periodeFilter) {
            $per = (string) $s->periode;
            if ($periodeFilter !== '' && $per !== $periodeFilter) {
                return false;
            }
            if ($tahunFilter !== '' && ! str_starts_with($per, $tahunFilter . '-')) {
                return false;
            }
            return true;
        })->values();

        $jalurLabels = $cater->penugasanCater
            ->map(fn ($p) => $p->jalur?->nama_jalur)
            ->filter()
            ->values()
            ->all();

        /** @var User $actor */
        $actor = $request->user();
        $canAdjustSetoranDirect = $this->canAdjustSetoranDirect($actor);

        $setoranIds = $filteredSetoran->pluck('id')->all();
        $koreksiBySetoran = empty($setoranIds)
            ? collect()
            : JejakKoreksi::where('entitas_tipe', 'setoran_cater')
                ->whereIn('entitas_id', $setoranIds)
                ->latest('id')
                ->get()
                ->groupBy('entitas_id')
                ->map(fn ($grp) => $grp->first());

        return response()->json([
            'success' => true,
            'data' => [
                'can_adjust_setoran_direct' => $canAdjustSetoranDirect,
                'cater' => [
                    'cater_id' => $cater->id,
                    'name' => $cater->name,
                    'username' => $cater->username,
                    'phone' => $cater->phone,
                    'avatar_url' => $cater->avatarUrl(),
                    'jalur_labels' => $jalurLabels,
                ],
                'summary' => $summary,
                'available_years' => $availableYears,
                'available_periodes' => $availablePeriodes,
                'pembayaran_cash' => $filteredPayments->map(function (Pembayaran $p) use ($coverageByPaymentId) {
                    $cov = $coverageByPaymentId[$p->id] ?? [
                        'coverage_status' => $p->status_dana === 'masuk_kas' ? 'tercukupi' : 'belum',
                        'nominal_tercukupi' => $p->status_dana === 'masuk_kas' ? (int) $p->nominal_bayar : 0,
                        'sisa_belum_tercukupi' => $p->status_dana === 'masuk_kas' ? 0 : (int) $p->nominal_bayar,
                    ];
                    $t = $p->tagihan;
                    $pel = $t?->pelanggan;
                    $r = $t?->pembacaanMeter;

                    return [
                        'id' => $p->id,
                        'nomor_bukti' => $p->nomor_bukti,
                        'periode' => $t?->periode ?? '-',
                        'pelanggan_id' => $t?->pelanggan_id,
                        'nomor_id_pelanggan' => $pel?->nomor_id_pelanggan ?? '-',
                        'nama_pelanggan' => $pel?->nama_lengkap ?? '-',
                        'alamat' => $pel?->alamat ?? '-',
                        'jalur_id' => (int) ($pel?->jalur_id ?? 0),
                        'kode_jalur' => $pel?->jalur?->kode_jalur ?? '',
                        'nama_jalur' => $pel?->jalur?->nama_jalur ?? '-',
                        'golongan_id' => (int) ($pel?->golongan_id ?? 0),
                        'nama_golongan' => $pel?->golongan?->nama_golongan ?? '-',
                        'nominal_bayar' => (int) $p->nominal_bayar,
                        'tanggal_bayar' => $p->tanggal_bayar?->toIso8601String(),
                        'kanal_bayar' => $p->kanal_bayar,
                        'status_dana' => $p->status_dana,
                        'coverage_status' => $cov['coverage_status'],
                        'nominal_tercukupi' => (int) $cov['nominal_tercukupi'],
                        'sisa_belum_tercukupi' => (int) $cov['sisa_belum_tercukupi'],
                        'reading_id' => $r?->id,
                        'stan_lalu' => (int) ($r?->stan_lalu ?? 0),
                        'stan_kini' => (int) ($r?->stan_kini ?? 0),
                        'pemakaian_m3' => (int) ($t?->pemakaian_m3 ?? ($r?->pemakaian_m3 ?? 0)),
                        'biaya_pemakaian' => (int) ($t?->biaya_pemakaian ?? 0),
                        'biaya_abodemen' => (int) ($t?->biaya_abodemen ?? 0),
                        'total_tagihan' => (int) ($t?->total_tagihan ?? $p->nominal_bayar),
                        'status_tagihan' => $t?->status ?? 'lunas',
                        'tanggal_baca' => $r?->tanggal_baca?->toIso8601String(),
                        'cater_name' => $r?->cater?->name ?? '-',
                        'photo_url' => $r?->fotoMeter?->mediaUrl(),
                    ];
                })->values()->all(),
                'riwayat_setoran' => $filteredSetoran->map(function (SetoranCater $s) use ($koreksiBySetoran) {
                    /** @var JejakKoreksi|null $kor */
                    $kor = $koreksiBySetoran->get($s->id);
                    return [
                        'id' => $s->id,
                        'kode_setoran' => $s->kode_setoran,
                        'periode' => $s->periode,
                        'nominal_fisik' => (int) $s->total_nominal_fisik,
                        'sisa_sebelum' => (int) $s->sisa_sebelum_setor,
                        'sisa_sesudah' => (int) $s->sisa_sesudah_setor,
                        'status' => $s->status,
                        'bendahara_name' => $s->bendahara?->name ?? '-',
                        'tanggal_serah_terima' => $s->tanggal_serah_terima?->toIso8601String(),
                        'catatan' => $s->catatan,
                        'koreksi_status' => $kor?->status,
                        'koreksi_alasan' => $kor?->alasan_koreksi,
                        'koreksi_catatan_pimpinan' => $kor?->catatan_pimpinan,
                        'koreksi_created_at' => $kor?->created_at?->toIso8601String(),
                        'alokasi' => $s->alokasi->map(fn ($a) => [
                            'periode' => $a->periode,
                            'nominal_dialokasikan' => (int) $a->nominal_dialokasikan,
                            'status_periode_sesudah' => $a->status_periode_sesudah,
                        ])->values()->all(),
                    ];
                })->values()->all(),
            ],
        ]);
    }

    public function setoranVerify(Request $request, User $cater): JsonResponse
    {
        $validated = $request->validate([
            'nominal_fisik' => ['required', 'integer', 'min:1'],
            'catatan' => ['nullable', 'string', 'max:500'],
        ]);

        $activePeriode = PeriodePencatatan::active()?->periode ?? now()->format('Y-m');
        $summaryBefore = $this->ledgerService->getCaterSummary($cater->id, $activePeriode);
        $nominalFisik = (int) $validated['nominal_fisik'];
        $catatan = trim((string) ($validated['catatan'] ?? ''));

        if ($nominalFisik < (int) $summaryBefore['total_sisa_belum_disetor'] && $catatan === '') {
            return response()->json([
                'success' => false,
                'message' => 'Setoran sebagian wajib menyertakan catatan keterangan.',
            ], 422);
        }

        try {
            $setoran = $this->ledgerService->recordDeposit(
                cater: $cater,
                bendahara: $request->user(),
                nominalFisik: $nominalFisik,
                catatan: $catatan !== '' ? $catatan : 'Verifikasi setoran tunai lapangan cocok.',
                request: $request,
                activePeriode: $activePeriode,
            );
        } catch (DomainException $e) {
            return response()->json(['success' => false, 'message' => $e->getMessage()], 422);
        }

        return response()->json([
            'success' => true,
            'message' => sprintf(
                'Setoran %s sebesar Rp %s dari %s berhasil dicatat (Sisa kewajiban: Rp %s).',
                $setoran->kode_setoran,
                number_format($setoran->total_nominal_fisik, 0, ',', '.'),
                $cater->name,
                number_format($setoran->sisa_sesudah_setor, 0, ',', '.')
            ),
            'data' => [
                'id' => $setoran->id,
                'kode_setoran' => $setoran->kode_setoran,
                'nominal_fisik' => (int) $setoran->total_nominal_fisik,
                'sisa_sesudah' => (int) $setoran->sisa_sesudah_setor,
                'status' => $setoran->status,
            ],
        ]);
    }

    public function setoranPeriodeDetail(User $cater, string $periode): JsonResponse
    {
        $breakdown = $this->ledgerService->getPeriodCustomerBreakdown($cater->id, $periode);
        return response()->json([
            'success' => true,
            'data' => $breakdown,
        ]);
    }

    public function setoranReportError(Request $request, SetoranCater $setoran): JsonResponse
    {
        if ($setoran->status === 'dibatalkan') {
            return response()->json(['success' => false, 'message' => 'Setoran ini sudah dibatalkan.'], 422);
        }

        $validated = $request->validate([
            'nominal_benar' => ['nullable', 'integer', 'min:0'],
            'alasan_koreksi' => ['required', 'string', 'min:5', 'max:500'],
        ]);

        $exists = JejakKoreksi::where('entitas_tipe', 'setoran_cater')
            ->where('entitas_id', $setoran->id)
            ->where('status', 'menunggu')
            ->exists();
        if ($exists) {
            return response()->json([
                'success' => false,
                'message' => 'Pengajuan koreksi setoran ini sedang menunggu persetujuan Pimpinan.',
            ], 422);
        }

        /** @var User $actor */
        $actor = $request->user();
        $koreksi = JejakKoreksi::create([
            'entitas_tipe' => 'setoran_cater',
            'entitas_id' => $setoran->id,
            'pemohon_id' => $actor->id,
            'alasan_koreksi' => trim($validated['alasan_koreksi']),
            'nilai_sebelum' => [
                'kode_setoran' => $setoran->kode_setoran,
                'cater_id' => $setoran->cater_id,
                'total_nominal_fisik' => (int) $setoran->total_nominal_fisik,
                'status' => $setoran->status,
            ],
            'nilai_sesudah' => [
                'aksi' => 'batalkan_setoran',
                'nominal_benar_usulan' => isset($validated['nominal_benar']) ? (int) $validated['nominal_benar'] : null,
            ],
            'status' => 'menunggu',
        ]);

        AuditLogger::log('bendahara_request_setoran_void', $actor->id, 'jejak_koreksi', $koreksi->id, [
            'actor_roles' => $actor->roleNames(),
            'setoran_id' => $setoran->id,
            'kode_setoran' => $setoran->kode_setoran,
        ], $request);

        return response()->json([
            'success' => true,
            'message' => "Pengajuan pembatalan setoran {$setoran->kode_setoran} dikirim ke Pimpinan (Ketua).",
        ]);
    }

    /**
     * PUT /api/v1/bendahara/setoran/{setoran}/adjust
     * Revisi #3: Ubah nominal fisik setoran Cater langsung tanpa ACC Pimpinan
     * apabila aktor memiliki peran Admin+Pimpinan ATAU toggle `skip_setoran_approval` aktif.
     */
    public function setoranAdjust(Request $request, SetoranCater $setoran): JsonResponse
    {
        /** @var User $actor */
        $actor = $request->user();
        if (! $this->canAdjustSetoranDirect($actor)) {
            return response()->json([
                'success' => false,
                'message' => 'Perubahan nominal setoran tanpa persetujuan Pimpinan tidak diaktifkan untuk akun ini. Gunakan menu Ajukan Koreksi.',
            ], 403);
        }

        $validated = $request->validate([
            'nominal_fisik' => ['required', 'integer', 'min:1'],
            'catatan' => ['required', 'string', 'min:3', 'max:500'],
        ]);

        try {
            $updated = $this->ledgerService->adjustDeposit(
                setoran: $setoran,
                actor: $actor,
                newNominalFisik: (int) $validated['nominal_fisik'],
                catatan: trim($validated['catatan']),
                request: $request,
            );
        } catch (DomainException $e) {
            return response()->json([
                'success' => false,
                'message' => $e->getMessage(),
            ], 422);
        }

        return response()->json([
            'success' => true,
            'message' => sprintf(
                'Nominal setoran %s berhasil diubah menjadi Rp %s (Sisa kewajiban Cater: Rp %s).',
                $updated->kode_setoran,
                number_format((int) $updated->total_nominal_fisik, 0, ',', '.'),
                number_format((int) $updated->sisa_sesudah_setor, 0, ',', '.')
            ),
            'data' => [
                'id' => $updated->id,
                'kode_setoran' => $updated->kode_setoran,
                'nominal_fisik' => (int) $updated->total_nominal_fisik,
                'sisa_sesudah' => (int) $updated->sisa_sesudah_setor,
                'status' => $updated->status,
            ],
        ]);
    }

    private function canAdjustSetoranDirect(User $actor): bool
    {
        if (AppSetting::getBool(AppSetting::SKIP_SETORAN_APPROVAL, false)) {
            return true;
        }
        return $actor->hasRole(Role::ADMIN) && $actor->hasRole(Role::PIMPINAN);
    }

    public function resolvePaymentError(Request $request, JejakKoreksi $koreksi): JsonResponse
    {
        if ($koreksi->entitas_tipe !== 'pembayaran' || $koreksi->status !== 'menunggu') {
            return response()->json(['success' => false, 'message' => 'Laporan salah bayar sudah diproses.'], 422);
        }

        $validated = $request->validate([
            'aksi' => ['required', 'in:setujui,tolak'],
            'catatan_bendahara' => ['nullable', 'string', 'max:500'],
        ]);

        $pembayaran = Pembayaran::with('tagihan')->findOrFail($koreksi->entitas_id);
        if ($validated['aksi'] === 'setujui' && $pembayaran->status_dana !== 'diterima_petugas') {
            return response()->json([
                'success' => false,
                'message' => 'Pembayaran sudah masuk kas/dibatalkan.',
            ], 422);
        }

        /** @var User $actor */
        $actor = $request->user();
        $nilaiSesudah = is_array($koreksi->nilai_sesudah) ? $koreksi->nilai_sesudah : [];
        $nilaiSesudah['rekomendasi_bendahara'] = $validated['aksi'];
        $nilaiSesudah['catatan_bendahara'] = trim((string) ($validated['catatan_bendahara'] ?? ''))
            ?: ($validated['aksi'] === 'setujui'
                ? 'Diverifikasi Bendahara: direkomendasikan pembatalan.'
                : 'Diverifikasi Bendahara: direkomendasikan penolakan.');
        $nilaiSesudah['diverifikasi_bendahara_oleh'] = $actor->name;
        $nilaiSesudah['diverifikasi_bendahara_pada'] = now()->toIso8601String();
        $koreksi->update(['nilai_sesudah' => $nilaiSesudah]);

        AuditLogger::log('bendahara_forward_payment_cancel_to_pimpinan', $actor->id, 'jejak_koreksi', $koreksi->id, [
            'actor_roles' => $actor->roleNames(),
            'pembayaran_id' => $pembayaran->id,
            'rekomendasi_bendahara' => $validated['aksi'],
        ], $request);

        return response()->json([
            'success' => true,
            'message' => "Verifikasi Bendahara untuk {$pembayaran->nomor_bukti} diteruskan ke Pimpinan untuk persetujuan final.",
        ]);
    }

    public function pelangganIndex(Request $request): JsonResponse
    {
        $search = trim((string) $request->query('q', ''));
        $jalurId = $request->query('jalur_id') ? (int) $request->query('jalur_id') : null;
        $statusFilter = trim((string) $request->query('status_bayar', ''));
        $periodeFilter = trim((string) $request->query('periode', ''));

        $billScope = function ($q) use ($periodeFilter): void {
            $q->where('status', 'belum_bayar');
            if ($periodeFilter !== '') {
                $q->where('periode', $periodeFilter);
            }
        };

        $query = Pelanggan::with(['jalur', 'golongan'])
            ->withCount(['tagihan as tunggakan_count' => $billScope])
            ->withSum(['tagihan as tunggakan_total' => $billScope], 'total_tagihan')
            ->withAvg('pembacaanMeter as avg_pemakaian_m3', 'pemakaian_m3');

        if ($search !== '') {
            $query->where(function ($q) use ($search) {
                $q->where('nomor_id_pelanggan', 'like', "%{$search}%")
                    ->orWhere('nama_lengkap', 'like', "%{$search}%")
                    ->orWhere('alamat', 'like', "%{$search}%");
            });
        }
        if ($jalurId) {
            $query->where('jalur_id', $jalurId);
        }
        if ($periodeFilter !== '') {
            $query->whereHas('tagihan', function ($q) use ($periodeFilter, $statusFilter) {
                $q->where('periode', $periodeFilter);
                if ($statusFilter === 'menunggak') {
                    $q->where('status', 'belum_bayar');
                }
            });
        } elseif ($statusFilter === 'menunggak') {
            $query->whereHas('tagihan', fn ($q) => $q->where('status', 'belum_bayar'));
        }

        $items = $query->orderBy('nomor_id_pelanggan')->limit(120)->get()->map(fn (Pelanggan $p) => [
            'id' => $p->id,
            'nomor_id_pelanggan' => $p->nomor_id_pelanggan,
            'nama_lengkap' => $p->nama_lengkap,
            'alamat' => $p->alamat,
            'nomor_telepon' => $p->nomor_telepon,
            'status' => $p->status,
            'avg_pemakaian_m3' => round((float) ($p->avg_pemakaian_m3 ?? 0), 1),
            'tanggal_bergabung' => $p->tanggal_bergabung?->toDateString(),
            'jalur_id' => $p->jalur_id,
            'kode_jalur' => $p->jalur?->kode_jalur ?? '',
            'nama_jalur' => $p->jalur?->nama_jalur ?? '',
            'golongan' => $p->golongan?->nama_golongan ?? '-',
            'tunggakan_count' => (int) ($p->tunggakan_count ?? 0),
            'tunggakan_total' => (int) ($p->tunggakan_total ?? 0),
        ])->values()->all();

        $jalurs = Jalur::orderBy('kode_jalur')->get(['id', 'kode_jalur', 'nama_jalur']);
        $periodes = PeriodePencatatan::orderByDesc('periode')->pluck('periode')->values()->all();

        return response()->json([
            'success' => true,
            'data' => [
                'selected_periode' => $periodeFilter !== '' ? $periodeFilter : null,
                'meter_unit_label' => AppSetting::billingConfigPayload()['meter_unit_label'],
                'periodes' => $periodes,
                'items' => $items,
                'jalurs' => $jalurs,
            ],
        ]);
    }

    public function pelangganFormMeta(): JsonResponse
    {
        return response()->json([
            'success' => true,
            'data' => [
                'jalurs' => Jalur::orderBy('kode_jalur')->get(['id', 'kode_jalur', 'nama_jalur']),
                'golongans' => Golongan::orderBy('id')->get(['id', 'kode_golongan', 'nama_golongan']),
            ],
        ]);
    }

    public function pelangganShow(Request $request, Pelanggan $pelanggan): JsonResponse
    {
        /** @var User $actor */
        $actor = $request->user();
        $pelanggan->load(['jalur', 'golongan']);
        $tagihanList = Tagihan::with(['pembacaanMeter.fotoMeter', 'pembacaanMeter.cater:id,name', 'pembayaran.penerima'])
            ->where('pelanggan_id', $pelanggan->id)
            ->orderByDesc('periode')
            ->limit(24)
            ->get();

        $readingsList = PembacaanMeter::with(['cater:id,name', 'fotoMeter', 'tagihan'])
            ->where('pelanggan_id', $pelanggan->id)
            ->orderByDesc('periode')
            ->orderByDesc('id')
            ->limit(24)
            ->get();

        $paymentsList = Pembayaran::with(['tagihan.pembacaanMeter.fotoMeter', 'penerima:id,name'])
            ->whereHas('tagihan', fn ($q) => $q->where('pelanggan_id', $pelanggan->id))
            ->where('status_dana', '!=', 'dibatalkan')
            ->orderByDesc('tanggal_bayar')
            ->orderByDesc('id')
            ->limit(24)
            ->get();

        $usagePoints = $tagihanList->reverse()->take(12)->map(fn (Tagihan $t) => [
            'periode' => $t->periode,
            'pemakaian_m3' => (int) $t->pemakaian_m3,
            'total_tagihan' => (int) $t->total_tagihan,
        ])->values()->all();

        $avgUsage = (float) (PembacaanMeter::where('pelanggan_id', $pelanggan->id)->avg('pemakaian_m3') ?? 0);
        $unpaidBills = $tagihanList->where('status', 'belum_bayar')->values();
        $canManageCustomer = $this->canManageCustomerInAssignedJalur($actor, $pelanggan);

        return response()->json([
            'success' => true,
            'data' => [
                'pelanggan' => [
                    'id' => $pelanggan->id,
                    'nomor_id_pelanggan' => $pelanggan->nomor_id_pelanggan,
                    'nomor_meter' => $pelanggan->nomor_meter,
                    'nama_lengkap' => $pelanggan->nama_lengkap,
                    'alamat' => $pelanggan->alamat,
                    'nomor_telepon' => $pelanggan->nomor_telepon,
                    'status' => $pelanggan->status,
                    'stan_awal' => (int) $pelanggan->stan_awal,
                    'tanggal_bergabung' => $pelanggan->tanggal_bergabung?->toDateString(),
                    'jalur_id' => $pelanggan->jalur_id,
                    'nama_jalur' => $pelanggan->jalur?->nama_jalur ?? '-',
                    'golongan_id' => $pelanggan->golongan_id,
                    'nama_golongan' => $pelanggan->golongan?->nama_golongan ?? '-',
                    'has_history' => $readingsList->isNotEmpty() || $tagihanList->isNotEmpty(),
                    'can_manage_customer' => $canManageCustomer,
                    'rata_rata_pemakaian_m3' => round($avgUsage, 1),
                    'jumlah_tunggakan' => $unpaidBills->count(),
                    'total_tunggakan' => (int) $unpaidBills->sum('total_tagihan'),
                ],
                'tunggakan' => $unpaidBills->map(fn (Tagihan $t) => [
                    'id' => $t->id,
                    'nomor_tagihan' => $t->nomor_tagihan,
                    'periode' => $t->periode,
                    'stan_lalu' => (int) ($t->pembacaanMeter?->stan_lalu ?? 0),
                    'stan_kini' => (int) ($t->pembacaanMeter?->stan_kini ?? 0),
                    'pemakaian_m3' => (int) $t->pemakaian_m3,
                    'biaya_pemakaian' => (int) $t->biaya_pemakaian,
                    'biaya_abodemen' => (int) $t->biaya_abodemen,
                    'total_tagihan' => (int) $t->total_tagihan,
                    'tanggal_baca' => $t->pembacaanMeter?->tanggal_baca?->toIso8601String(),
                    'photo_url' => $t->pembacaanMeter?->fotoMeter?->mediaUrl(),
                ])->values()->all(),
                'usage_chart' => $usagePoints,
                'riwayat_cater' => $readingsList->map(fn (PembacaanMeter $r) => [
                    'id' => $r->id,
                    'periode' => $r->periode,
                    'tanggal_baca' => $r->tanggal_baca?->toIso8601String(),
                    'cater_name' => $r->cater?->name ?? '-',
                    'stan_lalu' => (int) $r->stan_lalu,
                    'stan_kini' => (int) $r->stan_kini,
                    'pemakaian_m3' => (int) $r->pemakaian_m3,
                    'tipe_pembacaan' => $r->tipe_pembacaan,
                    'status_validasi' => $r->status_validasi,
                    'total_tagihan' => (int) ($r->tagihan?->total_tagihan ?? 0),
                    'status_tagihan' => $r->tagihan?->status ?? '-',
                    'tagihan_id' => $r->tagihan?->id,
                    'photo_url' => $r->fotoMeter?->mediaUrl(),
                ])->values()->all(),
                'riwayat_pembayaran' => $paymentsList->map(function (Pembayaran $pay) {
                    $t = $pay->tagihan;
                    $r = $t?->pembacaanMeter;
                    return [
                        'id' => $pay->id,
                        'tagihan_id' => $pay->tagihan_id,
                        'nomor_tagihan' => $t?->nomor_tagihan ?? '-',
                        'periode' => $t?->periode ?? '-',
                        'nomor_bukti' => $pay->nomor_bukti,
                        'kanal_bayar' => $pay->kanal_bayar,
                        'nominal_bayar' => (int) $pay->nominal_bayar,
                        'stan_lalu' => (int) ($r?->stan_lalu ?? 0),
                        'stan_kini' => (int) ($r?->stan_kini ?? 0),
                        'pemakaian_m3' => (int) ($t?->pemakaian_m3 ?? ($r?->pemakaian_m3 ?? 0)),
                        'biaya_pemakaian' => (int) ($t?->biaya_pemakaian ?? 0),
                        'biaya_abodemen' => (int) ($t?->biaya_abodemen ?? 0),
                        'total_tagihan' => (int) ($t?->total_tagihan ?? $pay->nominal_bayar),
                        'tanggal_baca' => $r?->tanggal_baca?->toIso8601String(),
                        'tanggal_bayar' => $pay->tanggal_bayar?->toIso8601String(),
                        'status_dana' => $pay->status_dana,
                        'penerima' => $pay->penerima?->name ?? 'Sistem',
                        'photo_url' => $r?->fotoMeter?->mediaUrl(),
                    ];
                })->values()->all(),
                'tagihan' => $tagihanList->map(function (Tagihan $t) {
                    $pay = $t->pembayaran->where('status_dana', '!=', 'dibatalkan')->first();
                    return [
                        'id' => $t->id,
                        'nomor_tagihan' => $t->nomor_tagihan,
                        'periode' => $t->periode,
                        'stan_lalu' => (int) ($t->pembacaanMeter?->stan_lalu ?? 0),
                        'stan_kini' => (int) ($t->pembacaanMeter?->stan_kini ?? 0),
                        'pemakaian_m3' => (int) $t->pemakaian_m3,
                        'biaya_pemakaian' => (int) $t->biaya_pemakaian,
                        'biaya_abodemen' => (int) $t->biaya_abodemen,
                        'total_tagihan' => (int) $t->total_tagihan,
                        'status' => $t->status,
                        'tanggal_baca' => $t->pembacaanMeter?->tanggal_baca?->toIso8601String(),
                        'photo_url' => $t->pembacaanMeter?->fotoMeter?->mediaUrl(),
                        'pembayaran' => $pay ? [
                            'id' => $pay->id,
                            'nomor_bukti' => $pay->nomor_bukti,
                            'kanal_bayar' => $pay->kanal_bayar,
                            'status_dana' => $pay->status_dana,
                            'tanggal_bayar' => $pay->tanggal_bayar?->toIso8601String(),
                            'penerima' => $pay->penerima?->name ?? 'Sistem',
                        ] : null,
                    ];
                })->values()->all(),
            ],
        ]);
    }

    public function pelangganUpdate(Request $request, Pelanggan $pelanggan): JsonResponse
    {
        /** @var User $actor */
        $actor = $request->user();
        if (! $this->canManageCustomerInAssignedJalur($actor, $pelanggan)) {
            return response()->json([
                'success' => false,
                'message' => 'Akses dibatasi: Anda hanya dapat mengubah data pelanggan yang berada pada jalur penugasan Anda.',
            ], 403);
        }

        $validated = $request->validate([
            'golongan_id' => ['required', 'integer', 'exists:golongan,id'],
            'nama_lengkap' => ['required', 'string', 'max:120'],
            'alamat' => ['required', 'string', 'max:255'],
            'nomor_telepon' => ['nullable', 'string', 'max:25'],
            'nomor_meter' => ['nullable', 'string', 'max:50'],
            'stan_awal' => ['required', 'integer', 'min:0'],
            'status' => ['required', 'in:aktif,nonaktif,putus_sementara'],
            'tanggal_bergabung' => ['nullable', 'date'],
        ]);

        $pelanggan->update($validated);
        AuditLogger::log('bendahara_update_pelanggan', $actor->id, 'pelanggan', $pelanggan->id, [
            'actor_roles' => $actor->roleNames(),
            'nomor_id_pelanggan' => $pelanggan->nomor_id_pelanggan,
        ], $request);

        return response()->json([
            'success' => true,
            'message' => "Data pelanggan {$pelanggan->nomor_id_pelanggan} berhasil diperbarui.",
        ]);
    }

    public function pelangganDestroy(Request $request, Pelanggan $pelanggan): JsonResponse
    {
        /** @var User $actor */
        $actor = $request->user();
        if (! $this->canManageCustomerInAssignedJalur($actor, $pelanggan)) {
            return response()->json([
                'success' => false,
                'message' => 'Akses dibatasi: Anda hanya dapat menghapus/menonaktifkan pelanggan pada jalur penugasan Anda.',
            ], 403);
        }

        if ($pelanggan->tagihan()->exists() || $pelanggan->pembacaanMeter()->exists()) {
            return response()->json([
                'success' => false,
                'message' => 'Pelanggan sudah memiliki riwayat tagihan/meter. Nonaktifkan status alih-alih menghapus.',
            ], 422);
        }

        $nomor = $pelanggan->nomor_id_pelanggan;
        $id = $pelanggan->id;
        $pelanggan->delete();

        AuditLogger::log('bendahara_delete_pelanggan', $actor->id, 'pelanggan', $id, [
            'actor_roles' => $actor->roleNames(),
            'nomor_id_pelanggan' => $nomor,
        ], $request);

        return response()->json([
            'success' => true,
            'message' => "Pelanggan {$nomor} berhasil dihapus.",
        ]);
    }

    /**
     * PUT /api/v1/bendahara/readings/{reading}
     * Ubah angka stan meter (untuk tagihan belum_bayar) dari menu Pelanggan & Bayar.
     */
    public function updateReading(Request $request, PembacaanMeter $reading): JsonResponse
    {
        /** @var User $actor */
        $actor = $request->user();
        $validated = $request->validate([
            'stan_kini' => ['required', 'integer', 'min:0'],
            'tipe_pembacaan' => ['sometimes', 'in:normal,pergantian_meter,pengecualian'],
            'alasan' => ['nullable', 'string', 'max:300'],
        ]);

        $reading->load(['pelanggan.golongan', 'tagihan.pembayaran']);
        $tagihan = $reading->tagihan;
        if ($tagihan && $tagihan->status !== 'belum_bayar') {
            return response()->json([
                'success' => false,
                'message' => "Stan tidak dapat diubah karena tagihan sudah berstatus {$tagihan->status}. Batalkan pelunasan terlebih dahulu bila perlu.",
            ], 422);
        }

        $stanBaru = (int) $validated['stan_kini'];
        $tipe = $validated['tipe_pembacaan'] ?? $reading->tipe_pembacaan ?? 'normal';
        if ($tipe === 'normal' && $stanBaru < (int) $reading->stan_lalu) {
            return response()->json([
                'success' => false,
                'message' => "Stan baru ({$stanBaru}) lebih kecil dari stan lalu ({$reading->stan_lalu}). Gunakan tipe pergantian_meter atau pengecualian.",
            ], 422);
        }

        $pemakaianBaru = $tipe === 'pergantian_meter'
            ? max(0, $stanBaru)
            : max(0, $stanBaru - (int) $reading->stan_lalu);

        $before = [
            'stan_kini' => (int) $reading->stan_kini,
            'pemakaian_m3' => (int) $reading->pemakaian_m3,
            'total_tagihan' => (int) ($tagihan?->total_tagihan ?? 0),
        ];

        $updatedTotal = 0;
        DB::transaction(function () use ($reading, $tagihan, $stanBaru, $pemakaianBaru, $tipe, &$updatedTotal): void {
            $reading->update([
                'stan_kini' => $stanBaru,
                'pemakaian_m3' => $pemakaianBaru,
                'tipe_pembacaan' => $tipe,
                'status_validasi' => 'dikoreksi',
            ]);

            if ($tagihan) {
                $tarif = $tagihan->versiTarif ?? $this->billingService->activeTarifFor($reading->pelanggan->golongan);
                $calc = $this->billingService->calculateComponents($pemakaianBaru, $tarif);
                $tagihan->update([
                    'pemakaian_m3' => $pemakaianBaru,
                    'biaya_pemakaian' => $calc['biaya_pemakaian'],
                    'biaya_abodemen' => $calc['biaya_abodemen'],
                    'total_tagihan' => $calc['total_tagihan'],
                ]);
                $updatedTotal = (int) $calc['total_tagihan'];
            }
        });

        if ($tagihan) {
            $this->midtransService->invalidatePendingTransactionsForBill(
                $tagihan,
                'Nominal tagihan berubah akibat revisi stan meter oleh Bendahara.',
                $request,
            );
        }

        AuditLogger::log('bendahara_edit_reading', $actor->id, 'pembacaan_meter', $reading->id, [
            'actor_roles' => $actor->roleNames(),
            'pelanggan_id' => $reading->pelanggan_id,
            'periode' => $reading->periode,
            'before' => $before,
            'after' => [
                'stan_kini' => $stanBaru,
                'pemakaian_m3' => $pemakaianBaru,
                'total_tagihan' => $updatedTotal,
            ],
            'alasan' => trim((string) ($validated['alasan'] ?? 'Perubahan stan meter oleh Bendahara')),
        ], $request);

        return response()->json([
            'success' => true,
            'message' => "Stan meter {$reading->pelanggan->nomor_id_pelanggan} ({$reading->periode}) diperbarui menjadi {$stanBaru} m³.",
            'data' => [
                'reading_id' => $reading->id,
                'stan_kini' => $stanBaru,
                'pemakaian_m3' => $pemakaianBaru,
                'total_tagihan' => $updatedTotal,
            ],
        ]);
    }

    /**
     * DELETE /api/v1/bendahara/payments/{pembayaran}
     * Membatalkan pelunasan tagihan dari menu Pelanggan & Bayar -> mengembalikan tagihan ke belum_bayar.
     */
    public function cancelPayment(Request $request, Pembayaran $pembayaran): JsonResponse
    {
        /** @var User $actor */
        $actor = $request->user();
        $validated = $request->validate([
            'alasan' => ['nullable', 'string', 'max:400'],
        ]);

        $pembayaran->load('tagihan.pelanggan');
        if ($pembayaran->status_dana === 'dibatalkan') {
            return response()->json([
                'success' => false,
                'message' => 'Pembayaran ini sudah dibatalkan sebelumnya.',
            ], 422);
        }

        $alasan = trim((string) ($validated['alasan'] ?? 'Pembatalan pelunasan oleh Bendahara'));
        $tagihan = $pembayaran->tagihan;
        $caterId = $pembayaran->kanal_bayar === 'tunai_cater' ? (int) $pembayaran->diterima_oleh : null;
        $periode = $tagihan?->periode;

        DB::transaction(function () use ($pembayaran, $tagihan, $caterId, $periode): void {
            /** @var Pembayaran $locked */
            $locked = Pembayaran::lockForUpdate()->findOrFail($pembayaran->id);
            $locked->update([
                'status_dana' => 'dibatalkan',
                'setoran_cater_id' => null,
            ]);

            if ($tagihan) {
                $hasOtherValidPayment = Pembayaran::where('tagihan_id', $tagihan->id)
                    ->where('id', '!=', $locked->id)
                    ->where('status_dana', '!=', 'dibatalkan')
                    ->exists();
                if (! $hasOtherValidPayment) {
                    $tagihan->update(['status' => 'belum_bayar']);
                }
            }

            if ($caterId && $periode) {
                $this->ledgerService->syncPeriodPaymentCoverage($caterId, $periode, null);
            }
        });

        AuditLogger::log('bendahara_cancel_payment', $actor->id, 'pembayaran', $pembayaran->id, [
            'actor_roles' => $actor->roleNames(),
            'nomor_bukti' => $pembayaran->nomor_bukti,
            'tagihan_id' => $pembayaran->tagihan_id,
            'periode' => $periode,
            'kanal_bayar' => $pembayaran->kanal_bayar,
            'nominal_bayar' => (int) $pembayaran->nominal_bayar,
            'alasan' => $alasan,
        ], $request);

        return response()->json([
            'success' => true,
            'message' => "Pelunasan {$pembayaran->nomor_bukti} berhasil dibatalkan. Tagihan dikembalikan ke Belum Bayar.",
        ]);
    }

    private function canManageCustomerInAssignedJalur(User $actor, Pelanggan $pelanggan): bool
    {
        if ($actor->hasRole(Role::ADMIN)) {
            return true;
        }
        return in_array((int) $pelanggan->jalur_id, $actor->activeJalurIds(), true);
    }

    public function tunggakanIndex(Request $request): JsonResponse
    {
        $search = trim((string) $request->query('q', ''));
        $jalurId = $request->query('jalur_id') ? (int) $request->query('jalur_id') : null;
        $periodeFilter = trim((string) $request->query('periode', ''));

        $query = Tagihan::with(['pelanggan.jalur', 'pelanggan.golongan', 'pembacaanMeter'])
            ->where('status', 'belum_bayar');

        if ($search !== '') {
            $query->whereHas('pelanggan', function ($q) use ($search) {
                $q->where('nomor_id_pelanggan', 'like', "%{$search}%")
                    ->orWhere('nama_lengkap', 'like', "%{$search}%");
            });
        }
        if ($jalurId) {
            $query->whereHas('pelanggan', fn ($q) => $q->where('jalur_id', $jalurId));
        }
        if ($periodeFilter !== '') {
            $query->where('periode', $periodeFilter);
        }

        $rawBills = $query->orderByDesc('periode')->orderByDesc('id')->limit(500)->get();

        $items = $rawBills->take(120)->map(fn (Tagihan $t) => [
            'id' => $t->id,
            'nomor_tagihan' => $t->nomor_tagihan,
            'periode' => $t->periode,
            'pemakaian_m3' => (int) $t->pemakaian_m3,
            'total_tagihan' => (int) $t->total_tagihan,
            'pelanggan_id' => $t->pelanggan_id,
            'nomor_id_pelanggan' => $t->pelanggan?->nomor_id_pelanggan ?? '-',
            'nama_lengkap' => $t->pelanggan?->nama_lengkap ?? '-',
            'alamat' => $t->pelanggan?->alamat ?? '-',
            'nomor_telepon' => $t->pelanggan?->nomor_telepon,
            'nama_jalur' => $t->pelanggan?->jalur?->nama_jalur ?? '-',
            'nama_golongan' => $t->pelanggan?->golongan?->nama_golongan ?? '-',
        ])->values()->all();

        $pelangganIds = $rawBills->pluck('pelanggan_id')->unique()->values()->all();

        // Hitung streak bulan menunggak berturut-turut dari SELURUH tagihan belum_bayar tiap pelanggan (tidak terpotong filter periode)
        $allUnpaidPeriodesByPelanggan = empty($pelangganIds)
            ? collect()
            : Tagihan::where('status', 'belum_bayar')
                ->whereIn('pelanggan_id', $pelangganIds)
                ->orderBy('periode')
                ->get(['pelanggan_id', 'periode'])
                ->groupBy('pelanggan_id')
                ->map(fn ($rows) => $rows->pluck('periode')->unique()->values()->all());

        $pendingDisconnectByPelanggan = empty($pelangganIds)
            ? collect()
            : JejakKoreksi::with('pemohon:id,name')
                ->where('entitas_tipe', 'putus_sementara')
                ->where('status', 'menunggu')
                ->whereIn('entitas_id', $pelangganIds)
                ->latest('id')
                ->get()
                ->groupBy('entitas_id')
                ->map(fn ($grp) => $grp->first());

        $customersGrouped = $rawBills
            ->groupBy('pelanggan_id')
            ->map(function ($bills) use ($allUnpaidPeriodesByPelanggan, $pendingDisconnectByPelanggan) {
                /** @var Tagihan $first */
                $first = $bills->first();
                $p = $first->pelanggan;
                $sortedBills = $bills->sortByDesc('periode')->values();
                $pelangganId = (int) $first->pelanggan_id;
                $pelangganStatus = (string) ($p?->status ?? 'aktif');
                $consecutiveMonths = $this->calculateConsecutiveMonths(
                    $allUnpaidPeriodesByPelanggan->get($pelangganId, [])
                );
                $needsAction = $consecutiveMonths >= 3 && $pelangganStatus === 'aktif';
                /** @var JejakKoreksi|null $pendingReq */
                $pendingReq = $pendingDisconnectByPelanggan->get($pelangganId);

                return [
                    'pelanggan_id' => $pelangganId,
                    'nomor_id_pelanggan' => $p?->nomor_id_pelanggan ?? '-',
                    'nama_lengkap' => $p?->nama_lengkap ?? '-',
                    'alamat' => $p?->alamat ?? '-',
                    'nomor_telepon' => $p?->nomor_telepon,
                    'pelanggan_status' => $pelangganStatus,
                    'jalur_id' => $p?->jalur_id,
                    'nama_jalur' => $p?->jalur?->nama_jalur ?? '-',
                    'nama_golongan' => $p?->golongan?->nama_golongan ?? '-',
                    'jumlah_bulan' => $sortedBills->count(),
                    'consecutive_unpaid_months' => $consecutiveMonths,
                    'needs_action' => $needsAction,
                    'pending_disconnect_request' => $pendingReq ? [
                        'id' => $pendingReq->id,
                        'alasan_koreksi' => $pendingReq->alasan_koreksi,
                        'pemohon_name' => $pendingReq->pemohon?->name ?? '-',
                        'created_at' => $pendingReq->created_at?->toIso8601String(),
                    ] : null,
                    'total_tunggakan' => (int) $sortedBills->sum('total_tagihan'),
                    'bills' => $sortedBills->map(fn (Tagihan $t) => [
                        'id' => $t->id,
                        'nomor_tagihan' => $t->nomor_tagihan,
                        'periode' => $t->periode,
                        'stan_lalu' => (int) ($t->pembacaanMeter?->stan_lalu ?? 0),
                        'stan_kini' => (int) ($t->pembacaanMeter?->stan_kini ?? 0),
                        'pemakaian_m3' => (int) $t->pemakaian_m3,
                        'biaya_abodemen' => (int) $t->biaya_abodemen,
                        'total_tagihan' => (int) $t->total_tagihan,
                        'tanggal_baca' => $t->pembacaanMeter?->tanggal_baca?->toIso8601String(),
                    ])->values()->all(),
                ];
            })
            ->sortByDesc(fn ($c) => ($c['needs_action'] ? 100000 : 0) + $c['consecutive_unpaid_months'] * 100)
            ->values()
            ->all();

        $totalTunggakan = (int) $rawBills->sum('total_tagihan');
        $pelangganMenunggak = count($customersGrouped);
        $butuhTindakanCount = collect($customersGrouped)->where('needs_action', true)->count();

        return response()->json([
            'success' => true,
            'data' => [
                'total_tunggakan' => $totalTunggakan,
                'pelanggan_menunggak' => $pelangganMenunggak,
                'butuh_tindakan_count' => $butuhTindakanCount,
                'customers' => $customersGrouped,
                'items' => $items,
                'jalurs' => Jalur::orderBy('kode_jalur')->get(['id', 'kode_jalur', 'nama_jalur']),
                'periodes' => Tagihan::where('status', 'belum_bayar')->distinct()->orderByDesc('periode')->pluck('periode')->values()->all(),
            ],
        ]);
    }

    /**
     * POST /api/v1/bendahara/pelanggan/{pelanggan}/request-disconnect
     * Revisi #4: Khusus Bendahara untuk mengajukan pemutusan sementara atas pelanggan menunggak >= 3 bulan berturut-turut.
     */
    public function requestDisconnect(Request $request, Pelanggan $pelanggan): JsonResponse
    {
        $validated = $request->validate([
            'alasan' => ['nullable', 'string', 'max:400'],
        ]);

        if ($pelanggan->status !== 'aktif') {
            return response()->json([
                'success' => false,
                'message' => "Pelanggan {$pelanggan->nomor_id_pelanggan} sudah berstatus {$pelanggan->status}.",
            ], 422);
        }

        $unpaidBills = Tagihan::where('pelanggan_id', $pelanggan->id)
            ->where('status', 'belum_bayar')
            ->orderBy('periode')
            ->get(['periode', 'total_tagihan']);

        $consecutive = $this->calculateConsecutiveMonths($unpaidBills->pluck('periode')->unique()->values()->all());
        if ($consecutive < 3) {
            return response()->json([
                'success' => false,
                'message' => 'Pengajuan pemutusan sementara hanya berlaku untuk pelanggan dengan tunggakan minimal 3 bulan berturut-turut.',
            ], 422);
        }

        $alreadyPending = JejakKoreksi::where('entitas_tipe', 'putus_sementara')
            ->where('entitas_id', $pelanggan->id)
            ->where('status', 'menunggu')
            ->exists();
        if ($alreadyPending) {
            return response()->json([
                'success' => false,
                'message' => 'Pengajuan pemutusan sementara untuk pelanggan ini sudah dikirim dan menunggu persetujuan.',
            ], 422);
        }

        /** @var User $actor */
        $actor = $request->user();
        $alasan = trim((string) ($validated['alasan'] ?? ''));
        if ($alasan === '') {
            $alasan = "Tunggakan {$consecutive} bulan berturut-turut sebesar Rp " . number_format((int) $unpaidBills->sum('total_tagihan'), 0, ',', '.') . '.';
        }

        $koreksi = JejakKoreksi::create([
            'entitas_tipe' => 'putus_sementara',
            'entitas_id' => $pelanggan->id,
            'pemohon_id' => $actor->id,
            'alasan_koreksi' => $alasan,
            'nilai_sebelum' => [
                'nomor_id_pelanggan' => $pelanggan->nomor_id_pelanggan,
                'nama_lengkap' => $pelanggan->nama_lengkap,
                'status' => $pelanggan->status,
                'consecutive_unpaid_months' => $consecutive,
                'total_tunggakan' => (int) $unpaidBills->sum('total_tagihan'),
            ],
            'nilai_sesudah' => [
                'status_usulan' => 'putus_sementara',
            ],
            'status' => 'menunggu',
        ]);

        AuditLogger::log('bendahara_request_putus_sementara', $actor->id, 'pelanggan', $pelanggan->id, [
            'actor_roles' => $actor->roleNames(),
            'koreksi_id' => $koreksi->id,
            'consecutive_unpaid_months' => $consecutive,
            'alasan' => $alasan,
        ], $request);

        return response()->json([
            'success' => true,
            'message' => "Pengajuan pemutusan sementara untuk {$pelanggan->nama_lengkap} berhasil dikirim ke Pimpinan & Admin.",
            'data' => [
                'id' => $koreksi->id,
                'status' => $koreksi->status,
            ],
        ], 201);
    }

    /**
     * Menghitung panjang streak terpanjang bulan berturut-turut dari daftar periode 'YYYY-MM'.
     *
     * @param  array<int, string>  $periodes
     */
    private function calculateConsecutiveMonths(array $periodes): int
    {
        $monthIndices = [];
        foreach ($periodes as $p) {
            if (preg_match('/^(\d{4})-(\d{2})$/', (string) $p, $m)) {
                $monthIndices[] = ((int) $m[1] * 12) + ((int) $m[2] - 1);
            }
        }
        if (empty($monthIndices)) {
            return 0;
        }
        sort($monthIndices);
        $monthIndices = array_values(array_unique($monthIndices));

        $best = 1;
        $current = 1;
        for ($i = 1, $n = count($monthIndices); $i < $n; $i++) {
            if ($monthIndices[$i] === $monthIndices[$i - 1] + 1) {
                $current++;
                if ($current > $best) {
                    $best = $current;
                }
            } else {
                $current = 1;
            }
        }

        return $best;
    }

    public function payBatchDirectCash(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'tagihan_ids' => ['required', 'array', 'min:1', 'max:36'],
            'tagihan_ids.*' => ['required', 'integer', 'distinct', 'exists:tagihan,id'],
            'tanggal_bayar' => ['nullable', 'date'],
        ]);

        /** @var User $actor */
        $actor = $request->user();
        $ids = array_values(array_unique(array_map('intval', $validated['tagihan_ids'])));
        $paidAt = ! empty($validated['tanggal_bayar']) ? $validated['tanggal_bayar'] : now();

        $result = DB::transaction(function () use ($ids, $actor, $paidAt) {
            $bills = Tagihan::with('pelanggan')
                ->whereIn('id', $ids)
                ->orderBy('periode')
                ->orderBy('id')
                ->lockForUpdate()
                ->get();

            $created = [];
            foreach ($bills as $locked) {
                if ($locked->status !== 'belum_bayar') {
                    continue;
                }
                $nomorBukti = sprintf(
                    'KWB-%s-%s-%s',
                    str_replace('-', '', $locked->periode),
                    $locked->pelanggan->nomor_id_pelanggan,
                    strtoupper(substr(bin2hex(random_bytes(2)), 0, 4))
                );
                $pay = Pembayaran::create([
                    'nomor_bukti' => $nomorBukti,
                    'tagihan_id' => $locked->id,
                    'kanal_bayar' => 'tunai_bendahara',
                    'nominal_bayar' => (int) $locked->total_tagihan,
                    'tanggal_bayar' => $paidAt,
                    'diterima_oleh' => $actor->id,
                    'status_dana' => 'masuk_kas',
                    'is_locked' => true,
                ]);
                $locked->update(['status' => 'lunas']);
                $created[] = [
                    'pembayaran_id' => $pay->id,
                    'tagihan_id' => $locked->id,
                    'periode' => $locked->periode,
                    'nomor_bukti' => $pay->nomor_bukti,
                    'nominal_bayar' => (int) $pay->nominal_bayar,
                ];
            }

            return $created;
        });

        if (empty($result)) {
            return response()->json([
                'success' => false,
                'message' => 'Tidak ada tagihan berstatus belum bayar yang dapat dilunasi.',
            ], 422);
        }

        $paidTagihanIds = array_column($result, 'tagihan_id');
        $this->midtransService->purgeUnpaidTransactionsForBills(
            $paidTagihanIds,
            'Tagihan dilunasi tunai batch di kantor Bendahara',
            $request,
        );

        $totalNominal = array_sum(array_column($result, 'nominal_bayar'));
        AuditLogger::log('bendahara_batch_direct_cash_payment', $actor->id, 'pembayaran', $result[0]['pembayaran_id'], [
            'actor_roles' => $actor->roleNames(),
            'count' => count($result),
            'total_nominal' => $totalNominal,
            'tagihan_ids' => $paidTagihanIds,
        ], $request);

        return response()->json([
            'success' => true,
            'message' => count($result) . ' tagihan berhasil dilunasi tunai (Rp ' . number_format($totalNominal, 0, ',', '.') . ').',
            'data' => [
                'count' => count($result),
                'total_nominal' => $totalNominal,
                'payments' => $result,
            ],
        ]);
    }

    public function payDirectCash(Request $request, Tagihan $tagihan): JsonResponse
    {
        $validated = $request->validate([
            'tanggal_bayar' => ['nullable', 'date'],
            'catatan' => ['nullable', 'string', 'max:300'],
        ]);

        /** @var User $actor */
        $actor = $request->user();

        $result = DB::transaction(function () use ($tagihan, $validated, $actor) {
            /** @var Tagihan $locked */
            $locked = Tagihan::with('pelanggan')->lockForUpdate()->findOrFail($tagihan->id);
            if ($locked->status !== 'belum_bayar') {
                return ['error' => "Tagihan {$locked->nomor_tagihan} sudah berstatus {$locked->status}."];
            }

            $nomorBukti = sprintf(
                'KWB-%s-%s-%s',
                str_replace('-', '', $locked->periode),
                $locked->pelanggan->nomor_id_pelanggan,
                strtoupper(substr(bin2hex(random_bytes(2)), 0, 4))
            );

            $pay = Pembayaran::create([
                'nomor_bukti' => $nomorBukti,
                'tagihan_id' => $locked->id,
                'kanal_bayar' => 'tunai_bendahara',
                'nominal_bayar' => (int) $locked->total_tagihan,
                'tanggal_bayar' => !empty($validated['tanggal_bayar']) ? $validated['tanggal_bayar'] : now(),
                'diterima_oleh' => $actor->id,
                'status_dana' => 'masuk_kas',
                'is_locked' => true,
            ]);

            $locked->update(['status' => 'lunas']);

            return ['pembayaran' => $pay, 'tagihan' => $locked];
        });

        if (isset($result['error'])) {
            return response()->json(['success' => false, 'message' => $result['error']], 422);
        }

        /** @var Pembayaran $pay */
        $pay = $result['pembayaran'];
        /** @var Tagihan $locked */
        $locked = $result['tagihan'];

        $this->midtransService->purgeUnpaidTransactionsForBills(
            [$locked->id],
            'Tagihan dibayar tunai langsung di kantor Bendahara',
            $request,
        );

        AuditLogger::log('bendahara_direct_cash_payment', $actor->id, 'pembayaran', $pay->id, [
            'actor_roles' => $actor->roleNames(),
            'nomor_bukti' => $pay->nomor_bukti,
            'pelanggan' => $locked->pelanggan->nomor_id_pelanggan,
            'periode' => $locked->periode,
            'nominal_bayar' => (int) $pay->nominal_bayar,
        ], $request);

        return response()->json([
            'success' => true,
            'message' => "Tagihan {$locked->pelanggan->nomor_id_pelanggan} ({$locked->periode}) dicatat LUNAS & MASUK KAS.",
            'data' => [
                'pembayaran_id' => $pay->id,
                'nomor_bukti' => $pay->nomor_bukti,
                'nominal_bayar' => (int) $pay->nominal_bayar,
                'tanggal_bayar' => $pay->tanggal_bayar?->toIso8601String(),
                'status_dana' => $pay->status_dana,
            ],
        ]);
    }

    public function tagihanBuktiPdf(Tagihan $tagihan): Response
    {
        $tagihan->load(['pelanggan.jalur', 'pelanggan.golongan', 'pembacaanMeter', 'pembayaran.penerima']);
        $pdf = Pdf::loadView('pdf.bukti-tagihan', compact('tagihan'))->setPaper('a5', 'portrait');
        return $pdf->download('bukti-' . $tagihan->nomor_tagihan . '.pdf');
    }

    public function midtransIndex(Request $request): JsonResponse
    {
        $statusFilter = trim((string) $request->query('status', ''));
        $search = trim((string) $request->query('q', ''));

        $this->gatewayService->expireStaleTransactions();

        $query = TransaksiPaymentGateway::with(['tagihan.pelanggan.jalur', 'pembayaran']);

        if ($statusFilter === 'cancelled_cash') {
            $query->where('transaction_status', 'cancel');
        } elseif ($statusFilter !== '' && $statusFilter !== 'all_with_archive') {
            $query->where('transaction_status', $statusFilter);
        }

        if ($search !== '') {
            $query->where(function ($q) use ($search) {
                $q->where('order_id', 'like', "%{$search}%")
                    ->orWhereHas('tagihan.pelanggan', function ($pq) use ($search) {
                        $pq->where('nomor_id_pelanggan', 'like', "%{$search}%")
                            ->orWhere('nama_lengkap', 'like', "%{$search}%");
                    });
            });
        }

        // Evaluasi flag superseded_by_cash dilakukan di PHP agar 100% aman di MySQL 8.0, MariaDB, dan SQLite
        $isSupersededByCash = static function (TransaksiPaymentGateway $tx): bool {
            $raw = $tx->raw_webhook_payload;
            if (is_array($raw)) {
                return ! empty($raw['superseded_by_cash']);
            }
            if (is_string($raw) && $raw !== '') {
                $decoded = json_decode($raw, true);
                return is_array($decoded) && ! empty($decoded['superseded_by_cash']);
            }
            return false;
        };

        $rawRows = $query->latest('id')->limit(250)->get();
        $filtered = $rawRows->filter(function (TransaksiPaymentGateway $tx) use ($statusFilter, $isSupersededByCash): bool {
            $superseded = $isSupersededByCash($tx);
            if ($statusFilter === 'cancelled_cash') {
                return $tx->transaction_status === 'cancel' && $superseded;
            }
            if ($statusFilter === 'all_with_archive') {
                return true;
            }
            return ! $superseded;
        })->take(80);

        $items = $filtered->map(fn (TransaksiPaymentGateway $tx) => $this->formatGatewayTransaction($tx))->values()->all();

        $settledTotal = (int) TransaksiPaymentGateway::whereIn('transaction_status', ['settlement', 'capture'])->sum('gross_amount');
        $settledCount = TransaksiPaymentGateway::whereIn('transaction_status', ['settlement', 'capture'])->count();
        $pendingCount = TransaksiPaymentGateway::where('transaction_status', 'pending')->count();

        return response()->json([
            'success' => true,
            'data' => [
                'payment_gateway_enabled' => $this->gatewayService->isEnabled(),
                'settled_total' => $settledTotal,
                'settled_count' => $settledCount,
                'pending_count' => $pendingCount,
                'items' => $items,
            ],
        ]);
    }

    public function midtransShow(TransaksiPaymentGateway $transaksi): JsonResponse
    {
        $this->gatewayService->expireStaleTransactions();
        $transaksi->refresh()->load(['tagihan.pelanggan.jalur', 'pembayaran']);

        return response()->json([
            'success' => true,
            'data' => $this->formatGatewayTransaction($transaksi),
        ]);
    }

    private function formatGatewayTransaction(TransaksiPaymentGateway $tx): array
    {
        $meta = is_array($tx->raw_webhook_payload) ? $tx->raw_webhook_payload : [];
        $targetIds = $tx->targetTagihanIds();
        $periodes = empty($targetIds)
            ? array_values(array_filter([$tx->tagihan?->periode]))
            : Tagihan::whereIn('id', $targetIds)->orderBy('periode')->pluck('periode')->values()->all();

        $cancelReason = trim((string) (
            $meta['cancelled_reason']
            ?? $meta['cancel_reason']
            ?? $meta['reason']
            ?? ''
        ));
        if ($cancelReason === '' && $tx->transaction_status === 'expire') {
            $cancelReason = 'QRIS kedaluwarsa karena melewati batas waktu pembayaran.';
        } elseif ($cancelReason === '' && ! empty($meta['superseded_by_cash'])) {
            $cancelReason = 'Dibatalkan otomatis karena tagihan dilunasi melalui pembayaran tunai.';
        }

        return [
            'id' => $tx->id,
            'order_id' => $tx->order_id,
            'provider' => $meta['provider'] ?? 'android_listener',
            'source' => $meta['source'] ?? 'portal',
            'base_amount' => (int) ($meta['base_amount'] ?? $tx->gross_amount),
            'unique_code' => (int) ($meta['unique_code'] ?? 0),
            'gross_amount' => (int) $tx->gross_amount,
            'merchant_name' => (string) ($meta['merchant_name'] ?? AppSetting::getString(AppSetting::QRIS_MERCHANT_NAME, 'KP-SPAMS Tirta Tama')),
            'merchant_city' => (string) ($meta['merchant_city'] ?? AppSetting::getString(AppSetting::QRIS_MERCHANT_CITY, 'OKU')),
            'qr_string' => $tx->qr_string,
            'payment_type' => $tx->payment_type ?? 'qris_android_listener',
            'transaction_status' => $tx->transaction_status,
            'signature_verified' => (bool) $tx->signature_verified,
            'superseded_by_cash' => ! empty($meta['superseded_by_cash']),
            'pelanggan_id' => $tx->tagihan?->pelanggan_id,
            'nomor_id_pelanggan' => $tx->tagihan?->pelanggan?->nomor_id_pelanggan ?? '-',
            'nama_pelanggan' => $tx->tagihan?->pelanggan?->nama_lengkap ?? '-',
            'alamat' => $tx->tagihan?->pelanggan?->alamat ?? '-',
            'nama_jalur' => $tx->tagihan?->pelanggan?->jalur?->nama_jalur ?? '-',
            'periode' => $tx->tagihan?->periode ?? '-',
            'periodes' => $periodes,
            'nomor_bukti' => $tx->pembayaran?->nomor_bukti,
            'cancelled_reason' => $cancelReason !== '' ? $cancelReason : null,
            'cancelled_by' => isset($meta['cancelled_by']) ? (string) $meta['cancelled_by'] : null,
            'listener_log' => [
                'settled_via' => $meta['settled_via'] ?? null,
                'confirmed_by' => $meta['confirmed_by'] ?? null,
                'manual_note' => $meta['manual_note'] ?? null,
                'listener_package' => $meta['listener_package'] ?? null,
                'listener_app' => $meta['listener_app'] ?? null,
                'listener_reference' => $meta['listener_reference'] ?? null,
                'listener_title' => $meta['listener_title'] ?? null,
                'listener_text' => $meta['listener_text'] ?? null,
                'received_at' => $meta['received_at'] ?? null,
            ],
            'expired_at' => $tx->expired_at?->toIso8601String(),
            'settled_at' => $tx->settled_at?->toIso8601String(),
            'created_at' => $tx->created_at?->toIso8601String(),
        ];
    }

    public function midtransSync(Request $request, TransaksiPaymentGateway $transaksi): JsonResponse
    {
        $this->gatewayService->expireStaleTransactions();
        $transaksi->refresh();

        if ($transaksi->payment_type === 'qris_android_listener') {
            return response()->json([
                'success' => true,
                'message' => 'Status QRIS Cashless diperbarui: ' . strtoupper($transaksi->transaction_status),
                'data' => [
                    'transaction_status' => $transaksi->transaction_status,
                ],
            ]);
        }

        try {
            $res = $this->midtransService->syncTransactionStatus($transaksi, $request);
            $ok = (bool) ($res['ok'] ?? $res['success'] ?? true);
            return response()->json([
                'success' => $ok,
                'message' => $res['message'] ?? 'Status transaksi diperbarui.',
                'data' => [
                    'transaction_status' => $transaksi->fresh()?->transaction_status,
                ],
            ], $ok ? 200 : 502);
        } catch (\Throwable $e) {
            return response()->json([
                'success' => false,
                'message' => 'Gagal menyinkronkan transaksi: ' . $e->getMessage(),
            ], 502);
        }
    }

    public function midtransConfirm(Request $request, TransaksiPaymentGateway $transaksi): JsonResponse
    {
        if (! $transaksi->isPending()) {
            return response()->json([
                'success' => false,
                'message' => "Transaksi {$transaksi->order_id} sudah berstatus {$transaksi->transaction_status}.",
            ], 422);
        }

        $res = $this->gatewayService->settleTransaction($transaksi, $request->user(), $request, [
            'manual_note' => trim((string) $request->input('catatan', 'Konfirmasi mutasi QRIS oleh Bendahara')),
        ]);

        return response()->json([
            'success' => true,
            'message' => "Transaksi {$transaksi->order_id} dikonfirmasi LUNAS ({$res['bills_paid']} tagihan).",
        ]);
    }

    public function midtransCancel(Request $request, TransaksiPaymentGateway $transaksi): JsonResponse
    {
        if (! $transaksi->isPending()) {
            return response()->json([
                'success' => false,
                'message' => "Transaksi {$transaksi->order_id} sudah berstatus {$transaksi->transaction_status}.",
            ], 422);
        }

        $reason = trim((string) $request->input('alasan', 'Dibatalkan oleh Bendahara'));
        $this->gatewayService->cancelPending($transaksi, $request->user(), $request, $reason !== '' ? $reason : 'Dibatalkan oleh Bendahara');

        return response()->json([
            'success' => true,
            'message' => "Transaksi {$transaksi->order_id} dibatalkan.",
        ]);
    }

    public function rekapIndex(Request $request): JsonResponse
    {
        $periode = trim((string) ($request->query('periode') ?: (PeriodePencatatan::active()?->periode ?? now()->format('Y-m'))));
        $basis = trim((string) $request->query('basis', 'periode'));
        if (! in_array($basis, ['periode', 'kas'], true)) {
            $basis = 'periode';
        }
        $data = $this->buildRekapData($periode, $basis);
        return response()->json([
            'success' => true,
            'data' => [
                'periode' => $periode,
                'basis' => $basis,
                'available_periods' => PeriodePencatatan::orderByDesc('periode')->pluck('periode')->values()->all(),
                'rows' => $data['rows'],
                'totals' => $data['totals'],
                'signatories' => AppSetting::signatoryPayload(),
            ],
        ]);
    }

    public function exportRekapPdf(Request $request): Response
    {
        $periode = trim((string) ($request->query('periode') ?: (PeriodePencatatan::active()?->periode ?? now()->format('Y-m'))));
        $basis = trim((string) $request->query('basis', 'periode'));
        if (! in_array($basis, ['periode', 'kas'], true)) {
            $basis = 'periode';
        }
        $ttdPimpinanId = $request->query('ttd_pimpinan_id') ? (int) $request->query('ttd_pimpinan_id') : null;
        $ttdBendaharaId = $request->query('ttd_bendahara_id') ? (int) $request->query('ttd_bendahara_id') : null;

        $data = $this->buildRekapData($periode, $basis);
        $data['pimpinanName'] = AppSetting::resolveSignatoryName(Role::PIMPINAN, $ttdPimpinanId);
        $data['bendaharaName'] = AppSetting::resolveSignatoryName(Role::BENDAHARA, $ttdBendaharaId, $request->user());

        $pdf = Pdf::loadView('pdf.rekap-bulanan', $data)->setPaper('a4', 'landscape');
        $suffix = $basis === 'kas' ? '-kas' : '';
        return $pdf->download("rekap-keuangan-kpspams-{$periode}{$suffix}.pdf");
    }

    public function exportRekapExcel(Request $request): StreamedResponse
    {
        $periode = trim((string) ($request->query('periode') ?: (PeriodePencatatan::active()?->periode ?? now()->format('Y-m'))));
        $basis = trim((string) $request->query('basis', 'periode'));
        if (! in_array($basis, ['periode', 'kas'], true)) {
            $basis = 'periode';
        }
        $data = $this->buildRekapData($periode, $basis);

        $spreadsheet = new Spreadsheet();
        $sheet = $spreadsheet->getActiveSheet();
        $sheet->setTitle('Rekap ' . $periode);
        $org = AppSetting::organizationProfilePayload();
        $basisLabel = $basis === 'kas' ? 'BASIS TANGGAL BAYAR' : 'BASIS PERIODE TAGIHAN';
        $sheet->setCellValue('A1', strtoupper($org['org_name']) . ' — ' . strtoupper($org['kop_line_desa_kec'] ?: $org['org_village']));
        $sheet->setCellValue('A2', "REKAPITULASI PENERIMAAN & PIUTANG AIR BERSIH PERIODE {$periode} ({$basisLabel})");
        $sheet->mergeCells('A1:I1');
        $sheet->mergeCells('A2:I2');
        $sheet->getStyle('A1')->getFont()->setBold(true)->setSize(13);
        $logoFile = AppSetting::resolveOrgLogoFilePath();
        if ($logoFile && is_file($logoFile)) {
            try {
                $drawing = new \PhpOffice\PhpSpreadsheet\Worksheet\Drawing();
                $drawing->setName('Logo KP');
                $drawing->setPath($logoFile);
                $drawing->setHeight(38);
                $drawing->setCoordinates('I1');
                $drawing->setWorksheet($sheet);
                $sheet->getRowDimension(1)->setRowHeight(28);
            } catch (\Throwable) {
                // fallback tanpa gambar jika format tidak didukung GD
            }
        }

        $headers = [
            'No', 'Jalur Operasional', 'Petugas Cater', 'Pelanggan Aktif', 'Tercatat',
            'Total Tagihan Terbit (Rp)', 'Tunai Masuk Kas (Rp)', 'Cashless Masuk Kas (Rp)',
            'Sisa Piutang / Tunggakan (Rp)',
        ];
        foreach ($headers as $idx => $h) {
            $col = chr(ord('A') + $idx);
            $sheet->setCellValue($col . '4', $h);
        }
        $sheet->getStyle('A4:I4')->getFont()->setBold(true);
        $sheet->getStyle('A4:I4')->getFill()->setFillType(Fill::FILL_SOLID)->getStartColor()->setARGB('FFEFF6FF');
        $sheet->getStyle('A4:I4')->getAlignment()->setHorizontal(Alignment::HORIZONTAL_CENTER);

        $rowNum = 5;
        foreach ($data['rows'] as $i => $row) {
            $sheet->setCellValue('A' . $rowNum, $i + 1);
            $sheet->setCellValue('B' . $rowNum, $row['nama_jalur']);
            $sheet->setCellValue('C' . $rowNum, $row['cater_name']);
            $sheet->setCellValue('D' . $rowNum, $row['pelanggan_aktif']);
            $sheet->setCellValue('E' . $rowNum, $row['tercatat']);
            $sheet->setCellValue('F' . $rowNum, $row['total_tagihan']);
            $sheet->setCellValue('G' . $rowNum, $row['tunai_masuk_kas']);
            $sheet->setCellValue('H' . $rowNum, $row['cashless_masuk_kas']);
            $sheet->setCellValue('I' . $rowNum, $row['sisa_piutang']);
            $rowNum++;
        }

        $t = $data['totals'];
        $sheet->setCellValue('B' . $rowNum, 'TOTAL KESELURUHAN');
        $sheet->setCellValue('D' . $rowNum, $t['pelanggan_aktif']);
        $sheet->setCellValue('E' . $rowNum, $t['tercatat']);
        $sheet->setCellValue('F' . $rowNum, $t['total_tagihan']);
        $sheet->setCellValue('G' . $rowNum, $t['tunai_masuk_kas']);
        $sheet->setCellValue('H' . $rowNum, $t['cashless_masuk_kas']);
        $sheet->setCellValue('I' . $rowNum, $t['sisa_piutang']);
        $sheet->getStyle("A{$rowNum}:I{$rowNum}")->getFont()->setBold(true);

        foreach (range('A', 'I') as $col) {
            $sheet->getColumnDimension($col)->setAutoSize(true);
        }

        return response()->streamDownload(function () use ($spreadsheet): void {
            $writer = new Xlsx($spreadsheet);
            $writer->save('php://output');
        }, "rekap-keuangan-kpspams-{$periode}.xlsx", [
            'Content-Type' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        ]);
    }

    private function buildRekapData(string $periode, string $basis = 'periode'): array
    {
        $jalurs = Jalur::with(['activePenugasan.cater'])->orderBy('kode_jalur')->get();
        $rangeStart = Carbon::createFromFormat('Y-m', $periode)->startOfMonth();
        $rangeEnd = Carbon::createFromFormat('Y-m', $periode)->endOfMonth();
        $rows = [];
        $totals = [
            'pelanggan_aktif' => 0,
            'tercatat' => 0,
            'total_tagihan' => 0,
            'tunai_masuk_kas' => 0,
            'tunai_riil_cash_basis' => 0,
            'cashless_masuk_kas' => 0,
            'midtrans_masuk_kas' => 0,
            'sisa_piutang' => 0,
            'kas_di_cater' => 0,
            'tunai_di_cater' => 0,
        ];

        foreach ($jalurs as $j) {
            $pelangganAktif = Pelanggan::where('jalur_id', $j->id)->where('status', 'aktif')->count();
            $tercatat = DB::table('pembacaan_meter')
                ->join('pelanggan', 'pelanggan.id', '=', 'pembacaan_meter.pelanggan_id')
                ->where('pelanggan.jalur_id', $j->id)
                ->where('pembacaan_meter.periode', $periode)
                ->count();

            $billAgg = DB::table('tagihan')
                ->join('pelanggan', 'pelanggan.id', '=', 'tagihan.pelanggan_id')
                ->where('pelanggan.jalur_id', $j->id)
                ->where('tagihan.periode', $periode)
                ->selectRaw("
                    COALESCE(SUM(tagihan.total_tagihan), 0) as total_tagihan,
                    COALESCE(SUM(CASE WHEN tagihan.status = 'belum_bayar' THEN tagihan.total_tagihan ELSE 0 END), 0) as sisa_piutang
                ")
                ->first();

            $payQuery = DB::table('pembayaran')
                ->join('tagihan', 'tagihan.id', '=', 'pembayaran.tagihan_id')
                ->join('pelanggan', 'pelanggan.id', '=', 'tagihan.pelanggan_id')
                ->where('pelanggan.jalur_id', $j->id)
                ->where('pembayaran.status_dana', '!=', 'dibatalkan');
            $payAgg = ($basis === 'kas'
                ? $payQuery->whereBetween('pembayaran.tanggal_bayar', [$rangeStart, $rangeEnd])
                : $payQuery->where('tagihan.periode', $periode))
                ->selectRaw("
                    COALESCE(SUM(CASE WHEN pembayaran.kanal_bayar IN ('tunai_cater', 'tunai_bendahara') AND pembayaran.status_dana = 'masuk_kas' THEN pembayaran.nominal_bayar ELSE 0 END), 0) as tunai_masuk_kas,
                    COALESCE(SUM(CASE WHEN pembayaran.kanal_bayar = 'tunai_cater' AND pembayaran.status_dana = 'diterima_petugas' THEN pembayaran.nominal_bayar ELSE 0 END), 0) as kas_di_cater,
                    COALESCE(SUM(CASE WHEN pembayaran.kanal_bayar = 'midtrans' AND pembayaran.status_dana = 'masuk_kas' THEN pembayaran.nominal_bayar ELSE 0 END), 0) as cashless_masuk_kas
                ")
                ->first();

            $caterNames = $j->activePenugasan
                ->map(fn ($p) => $p->cater?->name)
                ->filter()
                ->values()
                ->all();
            $caterNama = empty($caterNames) ? '-' : implode(', ', $caterNames);
            $tunaiMasuk = (int) ($payAgg->tunai_masuk_kas ?? 0);
            $kasCater = (int) ($payAgg->kas_di_cater ?? 0);
            $cashlessMasuk = (int) ($payAgg->cashless_masuk_kas ?? 0);

            $row = [
                'jalur_id' => $j->id,
                'kode_jalur' => $j->kode_jalur,
                'nama_jalur' => $j->nama_jalur,
                'cater_name' => $caterNama,
                'cater_nama' => $caterNama,
                'pelanggan_aktif' => $pelangganAktif,
                'tercatat' => $tercatat,
                'total_tagihan' => (int) ($billAgg->total_tagihan ?? 0),
                'tunai_masuk_kas' => $tunaiMasuk,
                'tunai_riil_cash_basis' => $tunaiMasuk,
                'kas_di_cater' => $kasCater,
                'tunai_di_cater' => $kasCater,
                'cashless_masuk_kas' => $cashlessMasuk,
                'midtrans_masuk_kas' => $cashlessMasuk,
                'sisa_piutang' => (int) ($billAgg->sisa_piutang ?? 0),
            ];
            $rows[] = $row;
            foreach (array_keys($totals) as $k) {
                $totals[$k] += $row[$k];
            }
        }

        return [
            'periode' => $periode,
            'rows' => $rows,
            'perJalur' => $rows,
            'totals' => $totals,
            'generatedAt' => now()->format('d M Y, H:i') . ' WIB',
        ];
    }
}
