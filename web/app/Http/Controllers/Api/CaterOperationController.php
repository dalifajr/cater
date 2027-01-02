<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\AppSetting;
use App\Models\BiayaLain;
use App\Models\FotoMeter;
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
use App\Notifications\CaterMisreadReportNotification;
use App\Notifications\CaterPaymentErrorNotification;
use App\Services\AndroidListenerGatewayService;
use App\Services\AuditLogger;
use App\Services\BillingService;
use App\Services\CaterCashLedgerService;
use App\Services\CustomerNumberService;
use App\Services\MidtransService;
use Barryvdh\DomPDF\Facade\Pdf;
use DomainException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Response;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Notification;
use Illuminate\Support\Facades\Storage;

class CaterOperationController extends Controller
{
    public function __construct(
        protected BillingService $billingService,
        protected CaterCashLedgerService $ledgerService,
        protected MidtransService $midtransService,
        protected CustomerNumberService $customerNumberService,
        protected AndroidListenerGatewayService $gatewayService,
    ) {
    }

    private function meterPhotoUrl(?FotoMeter $foto, Request $request): ?string
    {
        if (! $foto || ! $foto->file_path) {
            return null;
        }

        return rtrim($request->getSchemeAndHttpHost(), '/') . '/api/v1/media/meter-photos/' . $foto->id;
    }

    public function dashboard(Request $request): JsonResponse
    {
        /** @var User $cater */
        $cater = $request->user();
        $activePeriod = PeriodePencatatan::active();
        $periode = (string) ($request->query('periode') ?: $activePeriod->periode);
        $jalurIds = $cater->activeJalurIds();

        $totalPelanggan = Pelanggan::whereIn('jalur_id', $jalurIds)->where('status', 'aktif')->count();
        $sudahDicatat = PembacaanMeter::query()
            ->where('periode', $periode)
            ->whereHas('pelanggan', fn ($q) => $q->whereIn('jalur_id', $jalurIds)->where('status', 'aktif'))
            ->count();

        $tunaiDipegang = (int) Pembayaran::query()
            ->where('diterima_oleh', $cater->id)
            ->where('kanal_bayar', 'tunai_cater')
            ->where('status_dana', 'diterima_petugas')
            ->sum('nominal_bayar');

        $jumlahTransaksiTunai = Pembayaran::query()
            ->where('diterima_oleh', $cater->id)
            ->where('kanal_bayar', 'tunai_cater')
            ->where('status_dana', 'diterima_petugas')
            ->count();

        return response()->json([
            'success' => true,
            'message' => 'Ringkasan dashboard cater.',
            'data' => [
                'periode' => $periode,
                'periode_aktif' => $activePeriod->toApiPayload(),
                'total_pelanggan' => $totalPelanggan,
                'sudah_dicatat' => $sudahDicatat,
                'belum_dicatat' => max(0, $totalPelanggan - $sudahDicatat),
                'persentase_selesai' => $totalPelanggan > 0 ? round(($sudahDicatat / $totalPelanggan) * 100, 1) : 0.0,
                'akumulasi_tunai_belum_disetor' => $tunaiDipegang,
                'jumlah_transaksi_tunai_belum_disetor' => $jumlahTransaksiTunai,
            ],
        ]);
    }

    /**
     * Pull-Sync untuk mengisi cache lokal perangkat Cater (khusus jalur penugasan).
     * Mendukung pemilihan periode yang dibuka Admin (?periode=YYYY-MM) + mengirim daftar_periode.
     */
    public function pullSync(Request $request): JsonResponse
    {
        /** @var User $cater */
        $cater = $request->user();
        $defaultActive = PeriodePencatatan::active();
        $requestedPeriode = trim((string) $request->query('periode', ''));
        $selectedPeriod = ($requestedPeriode !== '' && preg_match('/^\d{4}-\d{2}$/', $requestedPeriode))
            ? (PeriodePencatatan::where('periode', $requestedPeriode)->first() ?? $defaultActive)
            : $defaultActive;
        $periode = $selectedPeriod->periode;
        $jalurIds = $cater->activeJalurIds();

        $allPeriods = PeriodePencatatan::orderByDesc('periode')->get();

        $assignedJalurs = $cater->hasRole(Role::ADMIN)
            ? Jalur::where('is_active', true)
                ->orderBy('kode_jalur')
                ->get(['id', 'kode_jalur', 'nama_jalur'])
                ->map(fn (Jalur $j) => [
                    'jalur_id' => $j->id,
                    'kode_jalur' => $j->kode_jalur,
                    'nama_jalur' => $j->nama_jalur,
                ])->values()
            : $cater->penugasanCater()
                ->where('is_active', true)
                ->with('jalur:id,kode_jalur,nama_jalur')
                ->get()
                ->filter(fn ($p) => $p->jalur !== null)
                ->map(fn ($p) => [
                    'jalur_id' => $p->jalur->id,
                    'kode_jalur' => $p->jalur->kode_jalur,
                    'nama_jalur' => $p->jalur->nama_jalur,
                ])
                ->sortBy('kode_jalur')
                ->values();

        $customers = Pelanggan::with([
            'jalur:id,kode_jalur,nama_jalur',
            'golongan:id,kode_golongan,nama_golongan',
            'pembacaanMeter' => fn ($q) => $q->where('periode', '<=', $periode)
                ->with([
                    'cater:id,name',
                    'tagihan.pembayaran' => fn ($pq) => $pq->where('status_dana', '!=', 'dibatalkan')->latest('id'),
                    'fotoMeter',
                ])
                ->orderByDesc('periode')
                ->orderByDesc('id'),
            'tagihan' => fn ($q) => $q->whereIn('status', ['belum_bayar', 'menunggu_verifikasi_setoran'])->orderBy('periode'),
        ])
            ->withAvg('pembacaanMeter as avg_pemakaian_m3', 'pemakaian_m3')
            ->whereIn('jalur_id', $jalurIds)
            ->where('status', 'aktif')
            ->orderBy('nomor_id_pelanggan')
            ->get();

        // Peta laporan salah catat terbaru per pembacaan_meter_id untuk periode ini
        $readingIds = $customers
            ->map(fn (Pelanggan $p) => $p->pembacaanMeter->firstWhere('periode', $periode)?->id)
            ->filter()
            ->values();

        $koreksiByReading = $readingIds->isEmpty()
            ? collect()
            : JejakKoreksi::where('entitas_tipe', 'pembacaan_meter')
                ->whereIn('entitas_id', $readingIds)
                ->latest('id')
                ->get()
                ->groupBy('entitas_id')
                ->map(fn ($grp) => $grp->first());

        $tarifs = Golongan::with('activeTarif')->get()->map(fn ($g) => [
            'golongan_id' => $g->id,
            'kode_golongan' => $g->kode_golongan,
            'nama_golongan' => $g->nama_golongan,
            'versi_tarif_id' => $g->activeTarif?->id,
            'nomor_versi' => $g->activeTarif?->nomor_versi ?? 1,
            'tarif_per_m3' => (int) ($g->activeTarif?->tarif_per_m3 ?? 0),
            'biaya_abodemen' => BiayaLain::resolveAbodemen((int) $g->id, (int) ($g->activeTarif?->biaya_abodemen ?? 5000)),
            'biaya_admin' => (int) ($g->activeTarif?->biaya_admin ?? 0) + BiayaLain::resolveAdditionalBillFees((int) $g->id),
            'subsidi' => (int) ($g->activeTarif?->subsidi ?? 0),
        ])->values();

        // Statistik pencatatan, pembayaran, pendapatan (kotor & diterima), & volume air per periode untuk jalur penugasan cater ini
        $totalActiveCustomers = $customers->count();
        $recordedByPeriode = PembacaanMeter::query()
            ->selectRaw('periode, COUNT(DISTINCT pelanggan_id) as cnt, COALESCE(SUM(pemakaian_m3), 0) as volume_m3')
            ->whereHas('pelanggan', fn ($q) => $q->whereIn('jalur_id', $jalurIds)->where('status', 'aktif'))
            ->groupBy('periode')
            ->get()
            ->keyBy('periode');

        $billingStatsByPeriode = Tagihan::query()
            ->selectRaw("
                periode,
                COUNT(DISTINCT CASE WHEN status IN ('menunggu_verifikasi_setoran', 'lunas') THEN pelanggan_id END) as sudah_bayar,
                COALESCE(SUM(total_tagihan), 0) as pendapatan_kotor,
                COALESCE(SUM(CASE WHEN status IN ('menunggu_verifikasi_setoran', 'lunas') THEN total_tagihan ELSE 0 END), 0) as pendapatan_diterima,
                COALESCE(SUM(pemakaian_m3), 0) as total_pemakaian_m3
            ")
            ->whereHas('pelanggan', fn ($q) => $q->whereIn('jalur_id', $jalurIds)->where('status', 'aktif'))
            ->groupBy('periode')
            ->get()
            ->keyBy('periode');

        // Rincian penerimaan Cash (tunai_cater + tunai_bendahara) vs Cashless (midtrans) per periode
        $channelStatsByPeriode = Pembayaran::query()
            ->join('tagihan', 'tagihan.id', '=', 'pembayaran.tagihan_id')
            ->join('pelanggan', 'pelanggan.id', '=', 'tagihan.pelanggan_id')
            ->whereIn('pelanggan.jalur_id', $jalurIds)
            ->where('pelanggan.status', 'aktif')
            ->where('pembayaran.status_dana', '!=', 'dibatalkan')
            ->selectRaw("
                tagihan.periode as periode,
                COALESCE(SUM(CASE WHEN pembayaran.kanal_bayar = 'midtrans' THEN pembayaran.nominal_bayar ELSE 0 END), 0) as diterima_cashless,
                COALESCE(SUM(CASE WHEN pembayaran.kanal_bayar != 'midtrans' THEN pembayaran.nominal_bayar ELSE 0 END), 0) as diterima_cash
            ")
            ->groupBy('tagihan.periode')
            ->get()
            ->keyBy('periode');

        $enrichPeriod = function (PeriodePencatatan $pp) use ($totalActiveCustomers, $recordedByPeriode, $billingStatsByPeriode, $channelStatsByPeriode): array {
            $rec = $recordedByPeriode->get($pp->periode);
            $bill = $billingStatsByPeriode->get($pp->periode);
            $chan = $channelStatsByPeriode->get($pp->periode);
            $volumeM3 = (int) ($rec?->volume_m3 ?? ($bill?->total_pemakaian_m3 ?? 0));

            return array_merge($pp->toApiPayload(), [
                'total_pelanggan' => $totalActiveCustomers,
                'sudah_dicatat' => (int) ($rec?->cnt ?? 0),
                'sudah_bayar' => (int) ($bill?->sudah_bayar ?? 0),
                'pendapatan_kotor' => (int) ($bill?->pendapatan_kotor ?? 0),
                'pendapatan_diterima' => (int) ($bill?->pendapatan_diterima ?? 0),
                'pendapatan_diterima_cash' => (int) ($chan?->diterima_cash ?? 0),
                'pendapatan_diterima_cashless' => (int) ($chan?->diterima_cashless ?? 0),
                'total_pemakaian_m3' => $volumeM3,
            ]);
        };

        return response()->json([
            'success' => true,
            'message' => 'Data jalur penugasan siap disinkronkan ke perangkat lokal.',
            'data' => [
                'synced_at' => now()->toIso8601String(),
                'periode' => $periode,
                'periode_aktif' => $enrichPeriod($selectedPeriod),
                'daftar_periode' => $allPeriods->map($enrichPeriod)->values(),
                'jalur_penugasan' => $assignedJalurs,
                'cater_customer_write_enabled' => $cater->hasRole(Role::ADMIN) || AppSetting::getBool(AppSetting::CATER_CUSTOMER_WRITE_ENABLED, false),
                'payment_gateway_enabled' => $this->gatewayService->isEnabled(),
                'billing_config' => AppSetting::billingConfigPayload(),
                'meter_unit' => AppSetting::billingConfigPayload()['meter_unit'],
                'meter_unit_label' => AppSetting::billingConfigPayload()['meter_unit_label'],
                'require_meter_photo' => AppSetting::billingConfigPayload()['require_meter_photo'],
                'tarif_aktif' => $tarifs,
                'pelanggan' => $customers->map(function (Pelanggan $p) use ($periode, $koreksiByReading, $request) {
                    $periodReading = $p->pembacaanMeter->firstWhere('periode', $periode);
                    $prevReading = $p->pembacaanMeter->first(fn ($r) => $r->periode < $periode);
                    $sudahBaca = $periodReading !== null;
                    $tunggakan = $p->tagihan->where('status', 'belum_bayar');

                    $stanLalu = $sudahBaca
                        ? (int) $periodReading->stan_lalu
                        : ($prevReading ? (int) $prevReading->stan_kini : (int) $p->stan_awal);

                    $catatanPeriodeIni = null;
                    if ($periodReading) {
                        $bill = $periodReading->tagihan;
                        $billPay = $bill?->pembayaran?->first();
                        $foto = $periodReading->fotoMeter;
                        /** @var JejakKoreksi|null $koreksi */
                        $koreksi = $koreksiByReading->get($periodReading->id);

                        $catatanPeriodeIni = [
                            'reading_id' => $periodReading->id,
                            'cater_id' => $periodReading->cater_id,
                            'cater_name' => $periodReading->cater?->name ?? 'Petugas',
                            'stan_lalu' => (int) $periodReading->stan_lalu,
                            'stan_kini' => (int) $periodReading->stan_kini,
                            'pemakaian_m3' => (int) $periodReading->pemakaian_m3,
                            'biaya_pemakaian' => (int) ($bill?->biaya_pemakaian ?? 0),
                            'biaya_abodemen' => (int) ($bill?->biaya_abodemen ?? 5000),
                            'total_tagihan' => (int) ($bill?->total_tagihan ?? 0),
                            'status_tagihan' => (string) ($bill?->status ?? 'belum_bayar'),
                            'tanggal_baca' => $periodReading->tanggal_baca?->toIso8601String(),
                            'tanggal_bayar' => $billPay?->tanggal_bayar?->toIso8601String(),
                            'kanal_bayar' => $billPay?->kanal_bayar,
                            'photo_url' => $this->meterPhotoUrl($foto, $request),
                            'laporan_salah_catat' => $koreksi ? [
                                'id' => $koreksi->id,
                                'status' => $koreksi->status,
                                'alasan_koreksi' => $koreksi->alasan_koreksi,
                                'stan_usulan' => $koreksi->nilai_sesudah['stan_kini_usulan'] ?? null,
                                'catatan_admin' => $koreksi->catatan_pimpinan,
                                'created_at' => $koreksi->created_at?->toIso8601String(),
                            ] : null,
                        ];
                    }

                    return [
                        'id' => $p->id,
                        'nomor_id_pelanggan' => $p->nomor_id_pelanggan,
                        'nama_lengkap' => $p->nama_lengkap,
                        'alamat' => $p->alamat,
                        'nomor_telepon' => $p->nomor_telepon,
                        'status' => $p->status,
                        'avg_pemakaian_m3' => round((float) ($p->avg_pemakaian_m3 ?? 0), 1),
                        'jalur_id' => $p->jalur_id,
                        'kode_jalur' => $p->jalur?->kode_jalur,
                        'nama_jalur' => $p->jalur?->nama_jalur,
                        'golongan_id' => $p->golongan_id,
                        'nama_golongan' => $p->golongan?->nama_golongan,
                        'stan_lalu' => $stanLalu,
                        'sudah_dicatat_periode_ini' => $sudahBaca,
                        'catatan_periode_ini' => $catatanPeriodeIni,
                        'jumlah_tunggakan' => $tunggakan->count(),
                        'total_tunggakan' => (int) $tunggakan->sum('total_tagihan'),
                    ];
                })->values(),
            ],
        ]);
    }

    public function customers(Request $request): JsonResponse
    {
        /** @var User $cater */
        $cater = $request->user();
        $activePeriod = PeriodePencatatan::active();
        $periode = (string) ($request->query('periode') ?: $activePeriod->periode);
        $search = trim((string) ($request->query('search') ?: $request->query('q', '')));
        $statusBaca = (string) $request->query('status_baca', '');
        $statusFilter = trim((string) $request->query('status', ''));
        $includeAllStatus = $request->boolean('include_all_status');
        $jalurFilter = $request->query('jalur_id') ? (int) $request->query('jalur_id') : null;
        $jalurIds = $cater->activeJalurIds();

        $query = Pelanggan::with(['jalur:id,kode_jalur,nama_jalur', 'golongan:id,kode_golongan,nama_golongan', 'latestReading'])
            ->withAvg('pembacaanMeter as avg_pemakaian_m3', 'pemakaian_m3')
            ->whereIn('jalur_id', $jalurIds);

        if ($jalurFilter && in_array($jalurFilter, $jalurIds, true)) {
            $query->where('jalur_id', $jalurFilter);
        }

        if ($statusFilter !== '' && in_array($statusFilter, ['aktif', 'nonaktif', 'putus_sementara'], true)) {
            $query->where('status', $statusFilter);
        } elseif (! $includeAllStatus) {
            $query->where('status', 'aktif');
        }

        if ($search !== '') {
            $query->where(function ($q) use ($search) {
                $q->where('nomor_id_pelanggan', 'like', "%{$search}%")
                    ->orWhere('nama_lengkap', 'like', "%{$search}%")
                    ->orWhere('alamat', 'like', "%{$search}%")
                    ->orWhere('nomor_telepon', 'like', "%{$search}%");
            });
        }

        if ($statusBaca === 'sudah') {
            $query->whereHas('pembacaanMeter', fn ($q) => $q->where('periode', $periode));
        } elseif ($statusBaca === 'belum') {
            $query->whereDoesntHave('pembacaanMeter', fn ($q) => $q->where('periode', $periode));
        }

        $perPage = $includeAllStatus ? 150 : 30;
        $paginated = $query->orderBy('nomor_id_pelanggan')->paginate($perPage);

        $mapped = collect($paginated->items())->map(function (Pelanggan $p): array {
            $arr = $p->toArray();
            $arr['avg_pemakaian_m3'] = round((float) ($p->avg_pemakaian_m3 ?? 0), 1);
            $arr['kode_jalur'] = $p->jalur?->kode_jalur ?? '';
            $arr['nama_jalur'] = $p->jalur?->nama_jalur ?? '';
            $arr['nama_golongan'] = $p->golongan?->nama_golongan ?? '-';
            $arr['tanggal_bergabung'] = $p->tanggal_bergabung?->toDateString();
            return $arr;
        })->values()->all();

        $assignedJalurs = Jalur::whereIn('id', $jalurIds)
            ->orderBy('kode_jalur')
            ->get(['id', 'kode_jalur', 'nama_jalur']);

        return response()->json([
            'success' => true,
            'message' => 'Daftar pelanggan jalur penugasan.',
            'data' => $mapped,
            'meta' => [
                'current_page' => $paginated->currentPage(),
                'last_page' => $paginated->lastPage(),
                'total' => $paginated->total(),
                'cater_customer_write_enabled' => $cater->hasRole(Role::ADMIN) || AppSetting::getBool(AppSetting::CATER_CUSTOMER_WRITE_ENABLED, false),
                'meter_unit_label' => AppSetting::billingConfigPayload()['meter_unit_label'],
                'jalurs' => $assignedJalurs,
            ],
        ]);
    }

    public function customerDetail(Request $request, string $nomorId): JsonResponse
    {
        /** @var User $cater */
        $cater = $request->user();
        $jalurIds = $cater->activeJalurIds();

        $pelanggan = Pelanggan::with([
            'jalur',
            'golongan.activeTarif',
            'pembacaanMeter' => fn ($q) => $q->with('fotoMeter')->latest('id')->limit(6),
            'tagihan' => fn ($q) => $q->latest('periode')->limit(6),
        ])->where('nomor_id_pelanggan', $nomorId)->first();

        if (!$pelanggan) {
            return response()->json([
                'success' => false,
                'message' => 'Pelanggan tidak ditemukan.',
            ], 404);
        }

        if ($pelanggan->status !== 'aktif') {
            $statusLabel = $pelanggan->status === 'putus_sementara' ? 'Putus Sementara' : 'Nonaktif';
            return response()->json([
                'success' => false,
                'message' => "Pelanggan {$pelanggan->nomor_id_pelanggan} berstatus {$statusLabel} dan tidak ditampilkan pada layanan Cater.",
            ], 404);
        }

        if (!in_array($pelanggan->jalur_id, $jalurIds, true)) {
            AuditLogger::log('access_denied_outside_jalur', $cater->id, 'pelanggan', $pelanggan->id, [
                'nomor_id_pelanggan' => $nomorId,
            ], $request);

            return response()->json([
                'success' => false,
                'message' => 'Akses ditolak: pelanggan ini berada di luar jalur penugasan Anda.',
            ], 403);
        }

        return response()->json([
            'success' => true,
            'message' => 'Detail pelanggan.',
            'data' => $pelanggan,
        ]);
    }

    /**
     * Simpan angka meter (idempotent via client_submission_id UUID) + bentuk tagihan otomatis.
     */
    public function storeReading(Request $request): JsonResponse
    {
        /** @var User $cater */
        $cater = $request->user();

        $validated = $request->validate([
            'client_submission_id' => ['required', 'uuid'],
            'pelanggan_id' => ['required', 'integer', 'exists:pelanggan,id'],
            'periode' => ['required', 'regex:/^\d{4}-\d{2}$/'],
            'stan_kini' => ['required', 'integer', 'min:0'],
            'tanggal_baca' => ['nullable', 'date'],
            'tipe_pembacaan' => ['nullable', 'in:normal,pergantian_meter,pengecualian'],
            'catatan_pengecualian' => ['nullable', 'string', 'max:500'],
        ]);

        // Pastikan pelanggan memang berada di jalur penugasan cater ini & berstatus aktif
        $pelanggan = Pelanggan::findOrFail($validated['pelanggan_id']);
        if (!in_array($pelanggan->jalur_id, $cater->activeJalurIds(), true)) {
            AuditLogger::log('reading_denied_outside_jalur', $cater->id, 'pelanggan', $pelanggan->id, [], $request);
            return response()->json([
                'success' => false,
                'message' => 'Akses ditolak: pelanggan bukan bagian dari jalur penugasan Anda.',
            ], 403);
        }

        if ($pelanggan->status !== 'aktif') {
            $statusLabel = $pelanggan->status === 'putus_sementara' ? 'Putus Sementara' : 'Nonaktif';
            return response()->json([
                'success' => false,
                'message' => "Pelanggan {$pelanggan->nomor_id_pelanggan} berstatus {$statusLabel} sehingga tidak dapat dicatat oleh Cater.",
            ], 422);
        }

        $result = $this->billingService->recordReadingAndGenerateBill($validated, $cater->id);

        if (!$result['idempotent_replay']) {
            AuditLogger::log('cater_record_reading', $cater->id, 'pembacaan_meter', $result['reading']->id, [
                'pelanggan' => $pelanggan->nomor_id_pelanggan,
                'periode' => $validated['periode'],
                'pemakaian_m3' => $result['reading']->pemakaian_m3,
                'total_tagihan' => $result['bill']->total_tagihan,
            ], $request);
        }

        return response()->json([
            'success' => true,
            'message' => $result['idempotent_replay']
                ? 'Catatan meter sudah tersimpan sebelumnya (idempotent).'
                : 'Catatan meter tersimpan dan tagihan bulan berjalan berhasil dibentuk otomatis.',
            'data' => [
                'idempotent_replay' => $result['idempotent_replay'],
                'reading' => $result['reading'],
                'bill' => $result['bill'],
            ],
        ], $result['idempotent_replay'] ? 200 : 201);
    }

    /**
     * Unggah foto bukti meter secara terpisah dari JSON baca meter (Proposal Bab 2.8.6).
     */
    public function uploadPhoto(Request $request, int $id): JsonResponse
    {
        /** @var User $cater */
        $cater = $request->user();
        $reading = PembacaanMeter::with('pelanggan')->find($id);

        if (!$reading) {
            return response()->json(['success' => false, 'message' => 'Data pembacaan meter tidak ditemukan.'], 404);
        }

        if (!in_array($reading->pelanggan->jalur_id, $cater->activeJalurIds(), true)) {
            return response()->json(['success' => false, 'message' => 'Akses ditolak di luar jalur penugasan.'], 403);
        }

        $validated = $request->validate([
            'photo' => ['required', 'file', 'image', 'mimes:jpg,jpeg,png,webp', 'max:2048'],
        ]);

        $file = $validated['photo'];
        $dir = 'meter-photos/' . $reading->periode;
        $ext = strtolower($file->getClientOriginalExtension() ?: 'jpg');
        $filename = sprintf('%s_%s_%d.%s', $reading->pelanggan->nomor_id_pelanggan, $reading->periode, $reading->id, $ext);
        $storedPath = $file->storeAs($dir, $filename, 'public');
        $sizeKb = (int) max(1, round($file->getSize() / 1024));

        $foto = FotoMeter::updateOrCreate(
            ['pembacaan_meter_id' => $reading->id],
            [
                'file_path' => $storedPath,
                'file_size_kb' => $sizeKb,
                'status_upload' => 'uploaded',
                'uploaded_at' => now(),
            ]
        );

        return response()->json([
            'success' => true,
            'message' => 'Foto meter berhasil diunggah.',
            'data' => [
                'id' => $foto->id,
                'pembacaan_meter_id' => $reading->id,
                'file_path' => $storedPath,
                'file_size_kb' => $sizeKb,
                'photo_url' => $this->meterPhotoUrl($foto, $request),
                'status_upload' => $foto->status_upload,
            ],
        ], 201);
    }

    /**
     * Laporan Salah Catat oleh Petugas Cater -> membuat jejak_koreksi & mengirim notifikasi ke semua Admin.
     * Cater tidak dapat mengubah angka secara langsung (anti-manipulasi Proposal v62).
     */
    public function reportError(Request $request, int $id): JsonResponse
    {
        /** @var User $cater */
        $cater = $request->user();
        $reading = PembacaanMeter::with(['pelanggan', 'tagihan'])->find($id);

        if (!$reading) {
            return response()->json(['success' => false, 'message' => 'Data pembacaan meter tidak ditemukan.'], 404);
        }

        if (!in_array($reading->pelanggan->jalur_id, $cater->activeJalurIds(), true)) {
            return response()->json(['success' => false, 'message' => 'Akses ditolak di luar jalur penugasan Anda.'], 403);
        }

        $validated = $request->validate([
            'alasan_koreksi' => ['required', 'string', 'min:5', 'max:500'],
            'stan_usulan' => ['nullable', 'integer', 'min:0'],
        ]);

        $alreadyPending = JejakKoreksi::where('entitas_tipe', 'pembacaan_meter')
            ->where('entitas_id', $reading->id)
            ->where('status', 'menunggu')
            ->exists();

        if ($alreadyPending) {
            return response()->json([
                'success' => false,
                'message' => 'Laporan salah catat untuk pembacaan ini sudah dikirim dan sedang menunggu tinjauan Admin.',
            ], 422);
        }

        $koreksi = JejakKoreksi::create([
            'entitas_tipe' => 'pembacaan_meter',
            'entitas_id' => $reading->id,
            'pemohon_id' => $cater->id,
            'alasan_koreksi' => trim($validated['alasan_koreksi']),
            'nilai_sebelum' => [
                'periode' => $reading->periode,
                'stan_lalu' => (int) $reading->stan_lalu,
                'stan_kini' => (int) $reading->stan_kini,
                'pemakaian_m3' => (int) $reading->pemakaian_m3,
                'total_tagihan' => (int) ($reading->tagihan?->total_tagihan ?? 0),
            ],
            'nilai_sesudah' => [
                'stan_kini_usulan' => isset($validated['stan_usulan']) ? (int) $validated['stan_usulan'] : null,
            ],
            'status' => 'menunggu',
        ]);

        $reading->update(['status_validasi' => 'butuh_tinjauan']);

        // Kirim notifikasi In-App ke seluruh Admin aktif
        $admins = User::withRole(Role::ADMIN)
            ->where('is_active', true)
            ->get();

        if ($admins->isNotEmpty()) {
            Notification::send($admins, new CaterMisreadReportNotification($koreksi, $reading, $cater));
        }

        AuditLogger::log('cater_report_misread', $cater->id, 'jejak_koreksi', $koreksi->id, [
            'reading_id' => $reading->id,
            'pelanggan' => $reading->pelanggan->nomor_id_pelanggan,
            'periode' => $reading->periode,
            'stan_tercatat' => (int) $reading->stan_kini,
            'stan_usulan' => $validated['stan_usulan'] ?? null,
        ], $request);

        return response()->json([
            'success' => true,
            'message' => 'Laporan salah catat berhasil dikirim ke Admin untuk ditinjau.',
            'data' => [
                'id' => $koreksi->id,
                'status' => $koreksi->status,
                'alasan_koreksi' => $koreksi->alasan_koreksi,
                'stan_usulan' => $koreksi->nilai_sesudah['stan_kini_usulan'] ?? null,
                'created_at' => $koreksi->created_at?->toIso8601String(),
            ],
        ], 201);
    }

    /**
     * Daftar tagihan pelanggan (belum bayar urut FIFO terlama + riwayat bayar terakhir) untuk penagihan tunai Cater.
     */
    public function customerBills(Request $request, Pelanggan $pelanggan): JsonResponse
    {
        /** @var User $cater */
        $cater = $request->user();
        if (! in_array($pelanggan->jalur_id, $cater->activeJalurIds(), true)) {
            return response()->json(['success' => false, 'message' => 'Akses ditolak di luar jalur penugasan Anda.'], 403);
        }

        $tagihanList = Tagihan::with([
            'pembacaanMeter.fotoMeter',
            'pembayaran' => fn ($q) => $q->where('status_dana', '!=', 'dibatalkan')->latest('id'),
        ])
            ->where('pelanggan_id', $pelanggan->id)
            ->orderByDesc('periode')
            ->get();

        $paymentIds = $tagihanList->flatMap(fn (Tagihan $t) => $t->pembayaran->pluck('id'))->all();
        $koreksiByPayment = empty($paymentIds)
            ? collect()
            : JejakKoreksi::where('entitas_tipe', 'pembayaran')
                ->whereIn('entitas_id', $paymentIds)
                ->latest('id')
                ->get()
                ->groupBy('entitas_id')
                ->map(fn ($grp) => $grp->first());

        $unpaid = $tagihanList->where('status', 'belum_bayar')->values();
        $recentPaid = $tagihanList->whereIn('status', ['menunggu_verifikasi_setoran', 'lunas'])->sortByDesc('periode')->take(12)->values();

        $mapBill = function (Tagihan $t) use ($koreksiByPayment, $request): array {
            $pay = $t->pembayaran->first();
            $kor = $pay ? $koreksiByPayment->get($pay->id) : null;
            $foto = $t->pembacaanMeter?->fotoMeter;
            return [
                'tagihan_id' => $t->id,
                'nomor_tagihan' => $t->nomor_tagihan,
                'periode' => $t->periode,
                'stan_lalu' => (int) ($t->pembacaanMeter?->stan_lalu ?? 0),
                'stan_kini' => (int) ($t->pembacaanMeter?->stan_kini ?? 0),
                'pemakaian_m3' => (int) $t->pemakaian_m3,
                'biaya_pemakaian' => (int) $t->biaya_pemakaian,
                'biaya_abodemen' => (int) $t->biaya_abodemen,
                'total_tagihan' => (int) $t->total_tagihan,
                'status' => $t->status,
                'jatuh_tempo' => $t->jatuh_tempo?->toDateString(),
                'tanggal_baca' => $t->pembacaanMeter?->tanggal_baca?->toIso8601String(),
                'photo_url' => $this->meterPhotoUrl($foto, $request),
                'pembayaran' => $pay ? [
                    'id' => $pay->id,
                    'nomor_bukti' => $pay->nomor_bukti,
                    'kanal_bayar' => $pay->kanal_bayar,
                    'nominal_bayar' => (int) $pay->nominal_bayar,
                    'status_dana' => $pay->status_dana,
                    'is_locked' => (bool) $pay->is_locked,
                    'tanggal_bayar' => $pay->tanggal_bayar?->toIso8601String(),
                    'laporan_salah_bayar' => $kor ? [
                        'id' => $kor->id,
                        'status' => $kor->status,
                        'alasan_koreksi' => $kor->alasan_koreksi,
                    ] : null,
                ] : null,
            ];
        };

        return response()->json([
            'success' => true,
            'message' => 'Daftar tagihan pelanggan.',
            'data' => [
                'pelanggan' => [
                    'id' => $pelanggan->id,
                    'nomor_id_pelanggan' => $pelanggan->nomor_id_pelanggan,
                    'nama_lengkap' => $pelanggan->nama_lengkap,
                    'alamat' => $pelanggan->alamat,
                    'nomor_telepon' => $pelanggan->nomor_telepon,
                ],
                'tagihan_belum_bayar' => $unpaid->map($mapBill)->all(),
                'riwayat_pembayaran' => $recentPaid->map($mapBill)->all(),
            ],
        ]);
    }

    /**
     * Mencatat pembayaran tunai lapangan oleh Cater (Terkunci is_locked=true, anti-double-payment, idempoten).
     */
    public function storeCashPayment(Request $request): JsonResponse
    {
        /** @var User $cater */
        $cater = $request->user();

        $validated = $request->validate([
            'client_submission_id' => ['required', 'uuid'],
            'tagihan_id' => ['required', 'integer', 'exists:tagihan,id'],
        ]);

        // 1. Idempotency check
        $existing = Pembayaran::with('tagihan.pelanggan')
            ->where('client_submission_id', $validated['client_submission_id'])
            ->first();

        if ($existing) {
            return response()->json([
                'success' => true,
                'message' => 'Pembayaran tunai sudah tercatat sebelumnya (idempotent).',
                'data' => [
                    'idempotent_replay' => true,
                    'pembayaran' => [
                        'id' => $existing->id,
                        'nomor_bukti' => $existing->nomor_bukti,
                        'tagihan_id' => $existing->tagihan_id,
                        'nominal_bayar' => (int) $existing->nominal_bayar,
                        'status_dana' => $existing->status_dana,
                        'is_locked' => (bool) $existing->is_locked,
                        'tanggal_bayar' => $existing->tanggal_bayar?->toIso8601String(),
                    ],
                ],
            ]);
        }

        $result = DB::transaction(function () use ($validated, $cater) {
            /** @var Tagihan $tagihan */
            $tagihan = Tagihan::with('pelanggan')->lockForUpdate()->findOrFail($validated['tagihan_id']);

            if (! in_array($tagihan->pelanggan->jalur_id, $cater->activeJalurIds(), true)) {
                return ['error' => 403, 'message' => 'Akses ditolak: pelanggan berada di luar jalur penugasan Anda.'];
            }

            if ($tagihan->status !== 'belum_bayar') {
                $existingPay = Pembayaran::where('tagihan_id', $tagihan->id)
                    ->where('status_dana', '!=', 'dibatalkan')
                    ->latest('id')
                    ->first();
                $kanal = match ($existingPay?->kanal_bayar) {
                    'midtrans' => 'Midtrans (Nontunai)',
                    'tunai_bendahara' => 'Kantor Bendahara',
                    'tunai_cater' => 'Petugas Cater',
                    default => 'Sistem',
                };
                return [
                    'error' => 409,
                    'code' => 'ALREADY_PAID',
                    'message' => "Tagihan periode {$tagihan->periode} sudah dibayar melalui {$kanal}. Jangan terima uang tunai ganda!",
                ];
            }

            $nomorBukti = sprintf(
                'KW-%s-%s-%s',
                str_replace('-', '', $tagihan->periode),
                $tagihan->pelanggan->nomor_id_pelanggan,
                strtoupper(substr(bin2hex(random_bytes(2)), 0, 4))
            );

            $pembayaran = Pembayaran::create([
                'client_submission_id' => $validated['client_submission_id'],
                'nomor_bukti' => $nomorBukti,
                'tagihan_id' => $tagihan->id,
                'kanal_bayar' => 'tunai_cater',
                'nominal_bayar' => (int) $tagihan->total_tagihan,
                'tanggal_bayar' => now(),
                'diterima_oleh' => $cater->id,
                'status_dana' => 'diterima_petugas',
                'is_locked' => true,
            ]);

            $tagihan->update(['status' => 'menunggu_verifikasi_setoran']);

            return ['pembayaran' => $pembayaran, 'tagihan' => $tagihan];
        });

        if (isset($result['error'])) {
            return response()->json([
                'success' => false,
                'code' => $result['code'] ?? null,
                'message' => $result['message'],
            ], $result['error']);
        }

        /** @var Pembayaran $pembayaran */
        $pembayaran = $result['pembayaran'];
        /** @var Tagihan $tagihan */
        $tagihan = $result['tagihan'];

        // Batalkan & hapus QRIS/Midtrans yang belum dibayar dari log rekonsiliasi karena tagihan telah dibayar Tunai
        $this->midtransService->purgeUnpaidTransactionsForBills(
            [$tagihan->id],
            'Tagihan dibayar tunai melalui Petugas Cater (' . $cater->name . ')',
            $request,
        );

        AuditLogger::log('cater_cash_payment', $cater->id, 'pembayaran', $pembayaran->id, [
            'nomor_bukti' => $pembayaran->nomor_bukti,
            'pelanggan' => $tagihan->pelanggan->nomor_id_pelanggan,
            'periode' => $tagihan->periode,
            'nominal_bayar' => (int) $pembayaran->nominal_bayar,
        ], $request);

        return response()->json([
            'success' => true,
            'message' => 'Pembayaran tunai berhasil disimpan & terkunci (menunggu setoran ke Bendahara).',
            'data' => [
                'idempotent_replay' => false,
                'pembayaran' => [
                    'id' => $pembayaran->id,
                    'nomor_bukti' => $pembayaran->nomor_bukti,
                    'tagihan_id' => $pembayaran->tagihan_id,
                    'periode' => $tagihan->periode,
                    'nominal_bayar' => (int) $pembayaran->nominal_bayar,
                    'status_dana' => $pembayaran->status_dana,
                    'is_locked' => true,
                    'tanggal_bayar' => $pembayaran->tanggal_bayar?->toIso8601String(),
                ],
            ],
        ], 201);
    }

    /**
     * Laporan Salah Input Bayar Tunai oleh Cater -> masuk jejak_koreksi & notifikasi Bendahara.
     */
    public function reportPaymentError(Request $request, Pembayaran $pembayaran): JsonResponse
    {
        /** @var User $cater */
        $cater = $request->user();
        $pembayaran->load('tagihan.pelanggan');

        if ((int) $pembayaran->diterima_oleh !== (int) $cater->id) {
            return response()->json(['success' => false, 'message' => 'Pembayaran ini bukan milik akun Anda.'], 403);
        }

        if ($pembayaran->status_dana !== 'diterima_petugas') {
            return response()->json([
                'success' => false,
                'message' => 'Pembayaran sudah masuk kas / dibatalkan dan tidak dapat diajukan pembatalan langsung.',
            ], 422);
        }

        $validated = $request->validate([
            'alasan_koreksi' => ['required', 'string', 'min:5', 'max:500'],
        ]);

        $exists = JejakKoreksi::where('entitas_tipe', 'pembayaran')
            ->where('entitas_id', $pembayaran->id)
            ->where('status', 'menunggu')
            ->exists();

        if ($exists) {
            return response()->json([
                'success' => false,
                'message' => 'Laporan salah input bayar sudah dikirim dan sedang menunggu tinjauan Bendahara.',
            ], 422);
        }

        $koreksi = JejakKoreksi::create([
            'entitas_tipe' => 'pembayaran',
            'entitas_id' => $pembayaran->id,
            'pemohon_id' => $cater->id,
            'alasan_koreksi' => trim($validated['alasan_koreksi']),
            'nilai_sebelum' => [
                'nomor_bukti' => $pembayaran->nomor_bukti,
                'nominal_bayar' => (int) $pembayaran->nominal_bayar,
                'periode' => $pembayaran->tagihan?->periode,
                'nomor_id_pelanggan' => $pembayaran->tagihan?->pelanggan?->nomor_id_pelanggan,
                'status_dana' => $pembayaran->status_dana,
            ],
            'nilai_sesudah' => ['usulan' => 'batalkan_pembayaran'],
            'status' => 'menunggu',
        ]);

        $bendaharas = User::withRole(Role::BENDAHARA)
            ->where('is_active', true)
            ->get();
        if ($bendaharas->isNotEmpty()) {
            Notification::send($bendaharas, new CaterPaymentErrorNotification($koreksi, $pembayaran, $cater));
        }

        AuditLogger::log('cater_report_payment_error', $cater->id, 'jejak_koreksi', $koreksi->id, [
            'pembayaran_id' => $pembayaran->id,
            'nomor_bukti' => $pembayaran->nomor_bukti,
        ], $request);

        return response()->json([
            'success' => true,
            'message' => 'Laporan salah input pembayaran dikirim ke Bendahara untuk diverifikasi.',
            'data' => [
                'id' => $koreksi->id,
                'status' => $koreksi->status,
                'alasan_koreksi' => $koreksi->alasan_koreksi,
            ],
        ], 201);
    }

    /**
     * Ringkasan Buku Besar Setoran Cater (Sisa Periode Ini, Sisa Periode Sebelumnya, Total Sisa,
     * Daftar Belum Disetor, & Riwayat Setoran Lintas Periode lengkap dengan alokasi FIFO).
     */
    public function setoranOverview(Request $request): JsonResponse
    {
        /** @var User $cater */
        $cater = $request->user();
        // Selalu gunakan periode aktif server sebagai acuan buku besar setoran
        // (agar browsing periode historis di Tab Catat tidak menggeser angka Periode Sebelumnya jadi Rp 0)
        $activePeriode = PeriodePencatatan::active()->periode;

        $summary = $this->ledgerService->getCaterSummary($cater->id, $activePeriode);

        // Ambil seluruh transaksi tunai Cater dari periode yang masih memiliki sisa kewajiban (> 0),
        // termasuk yang sudah berstatus 'tercukupi' (masuk_kas) di periode parsial agar tampil dengan badge Tercukupi.
        $openPeriodDisetor = collect($summary['rincian_per_periode'])
            ->filter(fn (array $r) => (int) $r['sisa_kewajiban'] > 0)
            ->pluck('total_sudah_disetor', 'periode');

        $openPeriods = $openPeriodDisetor->keys()->all();

        $pendingPayments = empty($openPeriods)
            ? collect()
            : Pembayaran::with(['tagihan.pelanggan'])
                ->where('diterima_oleh', $cater->id)
                ->where('kanal_bayar', 'tunai_cater')
                ->where('status_dana', '!=', 'dibatalkan')
                ->whereHas('tagihan', fn ($q) => $q->whereIn('periode', $openPeriods))
                ->orderBy('nominal_bayar')
                ->orderBy('id')
                ->get();

        // Hitung kecukupan per transaksi (tagihan terkecil lebih dahulu) di tiap periode terbuka
        $coverageByPaymentId = [];
        foreach ($pendingPayments->groupBy(fn (Pembayaran $p) => (string) ($p->tagihan?->periode ?? '-')) as $per => $group) {
            $covMap = $this->ledgerService->computePaymentCoverageMap(
                $group,
                (int) ($openPeriodDisetor->get($per) ?? 0)
            );
            foreach ($covMap as $payId => $cov) {
                $coverageByPaymentId[$payId] = $cov;
            }
        }

        $pendingIds = $pendingPayments->pluck('id')->all();
        $koreksiMap = empty($pendingIds)
            ? collect()
            : JejakKoreksi::where('entitas_tipe', 'pembayaran')
                ->whereIn('entitas_id', $pendingIds)
                ->latest('id')
                ->get()
                ->groupBy('entitas_id')
                ->map(fn ($grp) => $grp->first());

        $history = SetoranCater::with(['bendahara:id,name', 'alokasi'])
            ->where('cater_id', $cater->id)
            ->latest('tanggal_serah_terima')
            ->latest('id')
            ->limit(30)
            ->get();

        $historyIds = $history->pluck('id')->all();
        $koreksiBySetoran = empty($historyIds)
            ? collect()
            : JejakKoreksi::where('entitas_tipe', 'setoran_cater')
                ->whereIn('entitas_id', $historyIds)
                ->latest('id')
                ->get()
                ->groupBy('entitas_id')
                ->map(fn ($grp) => $grp->first());

        return response()->json([
            'success' => true,
            'message' => 'Ringkasan setoran & riwayat kas Cater.',
            'data' => [
                'summary' => $summary,
                'belum_disetor' => $pendingPayments->map(function (Pembayaran $p) use ($koreksiMap, $coverageByPaymentId) {
                    $kor = $koreksiMap->get($p->id);
                    $cov = $coverageByPaymentId[$p->id] ?? [
                        'coverage_status' => $p->status_dana === 'masuk_kas' ? 'tercukupi' : 'belum',
                        'nominal_tercukupi' => $p->status_dana === 'masuk_kas' ? (int) $p->nominal_bayar : 0,
                        'sisa_belum_tercukupi' => $p->status_dana === 'masuk_kas' ? 0 : (int) $p->nominal_bayar,
                    ];

                    return [
                        'id' => $p->id,
                        'nomor_bukti' => $p->nomor_bukti,
                        'tagihan_id' => $p->tagihan_id,
                        'periode' => $p->tagihan?->periode ?? '-',
                        'pelanggan_id' => $p->tagihan?->pelanggan_id,
                        'nomor_id_pelanggan' => $p->tagihan?->pelanggan?->nomor_id_pelanggan ?? '-',
                        'nama_pelanggan' => $p->tagihan?->pelanggan?->nama_lengkap ?? '-',
                        'alamat' => $p->tagihan?->pelanggan?->alamat ?? '-',
                        'nominal_bayar' => (int) $p->nominal_bayar,
                        'tanggal_bayar' => $p->tanggal_bayar?->toIso8601String(),
                        'is_locked' => (bool) $p->is_locked,
                        'status_dana' => $p->status_dana,
                        'coverage_status' => $cov['coverage_status'],
                        'nominal_tercukupi' => (int) $cov['nominal_tercukupi'],
                        'sisa_belum_tercukupi' => (int) $cov['sisa_belum_tercukupi'],
                        'laporan_salah_bayar' => $kor ? [
                            'id' => $kor->id,
                            'status' => $kor->status,
                            'alasan_koreksi' => $kor->alasan_koreksi,
                        ] : null,
                    ];
                })->values(),
                'riwayat_setoran' => $history->map(function (SetoranCater $s) use ($koreksiBySetoran) {
                    /** @var JejakKoreksi|null $kor */
                    $kor = $koreksiBySetoran->get($s->id);
                    return [
                        'id' => $s->id,
                        'kode_setoran' => $s->kode_setoran,
                        'periode_utama' => $s->periode,
                        'tanggal_serah_terima' => $s->tanggal_serah_terima?->toIso8601String(),
                        'nominal_fisik' => (int) $s->total_nominal_fisik,
                        'sisa_sebelum_setor' => (int) $s->sisa_sebelum_setor,
                        'sisa_sesudah_setor' => (int) $s->sisa_sesudah_setor,
                        'status' => $s->status,
                        'bendahara_nama' => $s->bendahara?->name ?? 'Bendahara',
                        'catatan' => $s->catatan,
                        'koreksi_status' => $kor?->status,
                        'koreksi_alasan' => $kor?->alasan_koreksi,
                        'koreksi_catatan_pimpinan' => $kor?->catatan_pimpinan,
                        'koreksi_created_at' => $kor?->created_at?->toIso8601String(),
                        'alokasi' => $s->alokasi->map(fn ($a) => [
                            'periode' => $a->periode,
                            'nominal_dialokasikan' => (int) $a->nominal_dialokasikan,
                            'status_periode_sesudah' => $a->status_periode_sesudah,
                        ])->values(),
                    ];
                })->values(),
            ],
        ]);
    }

    /**
     * Daftar Pelanggan Menunggak (terisolasi jalur penugasan Cater) + filter q, bulan, tahun, jalur_id.
     */
    public function arrears(Request $request): JsonResponse
    {
        /** @var User $cater */
        $cater = $request->user();
        $dataset = $this->buildArrearsDataset($cater, $request);

        return response()->json([
            'success' => true,
            'message' => 'Daftar tunggakan pelanggan jalur penugasan.',
            'data' => [
                'summary' => $dataset['summary'],
                'available_years' => $dataset['available_years'],
                'pelanggan' => $dataset['customers'],
            ],
        ]);
    }

    /**
     * Pelunasan Multi-Bulan Sekaligus (Batch) oleh Cater dalam 1 DB::transaction + lockForUpdate().
     * Anti-double-payment & terisolasi jalur penugasan.
     */
    public function storeBatchCashPayment(Request $request): JsonResponse
    {
        /** @var User $cater */
        $cater = $request->user();

        $validated = $request->validate([
            'client_batch_id' => ['required', 'uuid'],
            'tagihan_ids' => ['required', 'array', 'min:1', 'max:36'],
            'tagihan_ids.*' => ['required', 'integer', 'distinct', 'exists:tagihan,id'],
        ]);

        $jalurIds = $cater->activeJalurIds();
        $batchId = (string) $validated['client_batch_id'];
        $tagihanIds = array_values(array_unique(array_map('intval', $validated['tagihan_ids'])));

        $result = DB::transaction(function () use ($tagihanIds, $batchId, $cater, $jalurIds) {
            $bills = Tagihan::with(['pelanggan', 'pembacaanMeter'])
                ->whereIn('id', $tagihanIds)
                ->orderBy('periode')
                ->orderBy('id')
                ->lockForUpdate()
                ->get();

            if ($bills->count() !== count($tagihanIds)) {
                return ['error' => 404, 'message' => 'Sebagian tagihan yang dipilih tidak ditemukan.'];
            }

            foreach ($bills as $b) {
                if (! in_array($b->pelanggan->jalur_id, $jalurIds, true)) {
                    return ['error' => 403, 'message' => 'Akses ditolak: terdapat tagihan di luar jalur penugasan Anda.'];
                }
            }

            $now = now();
            $createdPayments = [];
            $idempotentCount = 0;

            foreach ($bills as $tagihan) {
                // Deterministic per-item UUID berdasarkan batchId + tagihan_id untuk idempotensi penuh
                $hash = md5($batchId . ':' . $tagihan->id);
                $deterministicKey = sprintf(
                    '%s-%s-4%s-8%s-%s',
                    substr($hash, 0, 8),
                    substr($hash, 8, 4),
                    substr($hash, 13, 3),
                    substr($hash, 17, 3),
                    substr($hash, 20, 12),
                );

                $existing = Pembayaran::where('client_submission_id', $deterministicKey)->first();
                if ($existing) {
                    $idempotentCount++;
                    $createdPayments[] = [
                        'id' => $existing->id,
                        'nomor_bukti' => $existing->nomor_bukti,
                        'tagihan_id' => $existing->tagihan_id,
                        'periode' => $tagihan->periode,
                        'stan_lalu' => (int) ($tagihan->pembacaanMeter?->stan_lalu ?? 0),
                        'stan_kini' => (int) ($tagihan->pembacaanMeter?->stan_kini ?? 0),
                        'pemakaian_m3' => (int) $tagihan->pemakaian_m3,
                        'nominal_bayar' => (int) $existing->nominal_bayar,
                        'tanggal_bayar' => $existing->tanggal_bayar?->toIso8601String(),
                    ];
                    continue;
                }

                if ($tagihan->status !== 'belum_bayar') {
                    $existingPay = Pembayaran::where('tagihan_id', $tagihan->id)
                        ->where('status_dana', '!=', 'dibatalkan')
                        ->latest('id')
                        ->first();
                    $kanal = match ($existingPay?->kanal_bayar) {
                        'midtrans' => 'Midtrans (Nontunai)',
                        'tunai_bendahara' => 'Kantor Bendahara',
                        'tunai_cater' => 'Petugas Cater',
                        default => 'Sistem',
                    };
                    return [
                        'error' => 409,
                        'code' => 'ALREADY_PAID',
                        'message' => "Tagihan periode {$tagihan->periode} ({$tagihan->pelanggan->nomor_id_pelanggan}) sudah dibayar via {$kanal}. Muat ulang daftar tunggakan terlebih dahulu.",
                    ];
                }

                $nomorBukti = sprintf(
                    'KW-%s-%s-%s',
                    str_replace('-', '', $tagihan->periode),
                    $tagihan->pelanggan->nomor_id_pelanggan,
                    strtoupper(substr(bin2hex(random_bytes(2)), 0, 4))
                );

                $pembayaran = Pembayaran::create([
                    'client_submission_id' => $deterministicKey,
                    'nomor_bukti' => $nomorBukti,
                    'tagihan_id' => $tagihan->id,
                    'kanal_bayar' => 'tunai_cater',
                    'nominal_bayar' => (int) $tagihan->total_tagihan,
                    'tanggal_bayar' => $now,
                    'diterima_oleh' => $cater->id,
                    'status_dana' => 'diterima_petugas',
                    'is_locked' => true,
                ]);

                $tagihan->update(['status' => 'menunggu_verifikasi_setoran']);

                $createdPayments[] = [
                    'id' => $pembayaran->id,
                    'nomor_bukti' => $pembayaran->nomor_bukti,
                    'tagihan_id' => $pembayaran->tagihan_id,
                    'periode' => $tagihan->periode,
                    'stan_lalu' => (int) ($tagihan->pembacaanMeter?->stan_lalu ?? 0),
                    'stan_kini' => (int) ($tagihan->pembacaanMeter?->stan_kini ?? 0),
                    'pemakaian_m3' => (int) $tagihan->pemakaian_m3,
                    'nominal_bayar' => (int) $pembayaran->nominal_bayar,
                    'tanggal_bayar' => $pembayaran->tanggal_bayar?->toIso8601String(),
                ];
            }

            return [
                'payments' => $createdPayments,
                'total_nominal' => array_sum(array_column($createdPayments, 'nominal_bayar')),
                'tanggal_bayar' => $now->toIso8601String(),
                'idempotent_replay' => $idempotentCount === count($createdPayments),
                'customer' => $bills->first()->pelanggan,
            ];
        });

        if (isset($result['error'])) {
            return response()->json([
                'success' => false,
                'code' => $result['code'] ?? null,
                'message' => $result['message'],
            ], $result['error']);
        }

        if (! $result['idempotent_replay']) {
            // Batalkan & hapus QRIS/Midtrans yang belum dibayar dari log rekonsiliasi karena tagihan telah dibayar Tunai
            $this->midtransService->purgeUnpaidTransactionsForBills(
                array_map('intval', array_column($result['payments'], 'tagihan_id')),
                'Tagihan multi-bulan dibayar tunai melalui Petugas Cater (' . $cater->name . ')',
                $request,
            );

            AuditLogger::log('cater_batch_cash_payment', $cater->id, 'pembayaran', $result['payments'][0]['id'] ?? null, [
                'client_batch_id' => $batchId,
                'jumlah_tagihan' => count($result['payments']),
                'total_nominal' => (int) $result['total_nominal'],
                'periodes' => array_column($result['payments'], 'periode'),
            ], $request);
        }

        return response()->json([
            'success' => true,
            'message' => sprintf(
                '%d tagihan bulanan (Rp %s) berhasil dilunasi sekaligus & terkunci.',
                count($result['payments']),
                number_format((int) $result['total_nominal'], 0, ',', '.')
            ),
            'data' => [
                'idempotent_replay' => $result['idempotent_replay'],
                'jumlah_tagihan' => count($result['payments']),
                'total_nominal' => (int) $result['total_nominal'],
                'tanggal_bayar' => $result['tanggal_bayar'],
                'pembayaran' => $result['payments'],
            ],
        ], $result['idempotent_replay'] ? 200 : 201);
    }

    /**
     * Ekspor PDF Laporan Tunggakan (daftar sesuai filter) atau Surat Tagihan Tunggakan per Pelanggan.
     */
    public function exportArrearsPdf(Request $request): Response|JsonResponse
    {
        /** @var User $cater */
        $cater = $request->user();
        $dataset = $this->buildArrearsDataset($cater, $request);

        $pelangganId = $request->query('pelanggan_id') ? (int) $request->query('pelanggan_id') : null;
        $selectedTagihanIds = collect(explode(',', (string) $request->query('tagihan_ids', '')))
            ->map(fn ($v) => (int) trim($v))
            ->filter(fn ($v) => $v > 0)
            ->values()
            ->all();

        $singleCustomer = null;
        $customers = $dataset['customers'];
        $summary = $dataset['summary'];

        if ($pelangganId) {
            $found = collect($customers)->firstWhere('id', $pelangganId);
            if (! $found) {
                return response()->json([
                    'success' => false,
                    'message' => 'Data tunggakan pelanggan tidak ditemukan pada jalur penugasan Anda.',
                ], 404);
            }
            if (! empty($selectedTagihanIds)) {
                $filteredBills = array_values(array_filter(
                    $found['tagihan'],
                    fn ($b) => in_array((int) $b['tagihan_id'], $selectedTagihanIds, true)
                ));
                if (! empty($filteredBills)) {
                    $found['tagihan'] = $filteredBills;
                    $found['jumlah_tunggakan'] = count($filteredBills);
                    $found['total_tunggakan'] = array_sum(array_column($filteredBills, 'total_tagihan'));
                }
            }
            $singleCustomer = $found;
            $summary = [
                'total_pelanggan_menunggak' => 1,
                'total_tagihan_belum_bayar' => $found['jumlah_tunggakan'],
                'total_nominal_tunggakan' => $found['total_tunggakan'],
            ];
        }

        $filterParts = [];
        if ($dataset['filters']['jalur_label']) {
            $filterParts[] = 'Jalur: ' . $dataset['filters']['jalur_label'];
        } else {
            $filterParts[] = 'Semua Jalur Penugasan';
        }
        if ($dataset['filters']['tahun']) {
            $filterParts[] = 'Tahun ' . $dataset['filters']['tahun'];
        }
        if ($dataset['filters']['bulan']) {
            $filterParts[] = 'Bulan ' . $dataset['filters']['bulan'];
        }
        if ($dataset['filters']['q'] !== '') {
            $filterParts[] = 'Kata kunci "' . $dataset['filters']['q'] . '"';
        }

        $title = $singleCustomer
            ? 'SURAT TAGIHAN TUNGGAKAN AIR — ' . $singleCustomer['nomor_id_pelanggan']
            : 'DAFTAR TUNGGAKAN PELANGGAN LAPANGAN';

        $pdf = Pdf::loadView('pdf.tunggakan-cater', [
            'title' => $title,
            'caterName' => $cater->name,
            'generatedAt' => now()->timezone('Asia/Jakarta')->format('d M Y, H:i') . ' WIB',
            'filterSummary' => implode(' • ', $filterParts),
            'summary' => $summary,
            'customers' => $customers,
            'singleCustomer' => $singleCustomer,
        ])->setPaper('a4', 'portrait');

        $filename = $singleCustomer
            ? 'tagihan-tunggakan-' . $singleCustomer['nomor_id_pelanggan'] . '.pdf'
            : 'daftar-tunggakan-cater-' . now()->format('Ymd') . '.pdf';

        return $pdf->download($filename);
    }

    /**
     * Helper bersama membangun dataset tunggakan pelanggan yang terisolasi jalur Cater + filter.
     */
    private function buildArrearsDataset(User $cater, Request $request): array
    {
        $jalurIds = $cater->activeJalurIds();
        $search = trim((string) $request->query('q', ''));
        $jalurFilter = $request->query('jalur_id') ? (int) $request->query('jalur_id') : null;
        $tahun = trim((string) $request->query('tahun', ''));
        $bulan = trim((string) $request->query('bulan', ''));

        if ($bulan !== '' && preg_match('/^\d{1,2}$/', $bulan)) {
            $bulan = str_pad($bulan, 2, '0', STR_PAD_LEFT);
        } else {
            $bulan = '';
        }
        if (! preg_match('/^\d{4}$/', $tahun)) {
            $tahun = '';
        }

        $allowedJalurIds = ($jalurFilter && in_array($jalurFilter, $jalurIds, true))
            ? [$jalurFilter]
            : $jalurIds;

        // Kumpulkan semua tahun unik dari tagihan belum bayar (khusus pelanggan aktif di jalur penugasan cater ini)
        $allUnpaidPeriodes = Tagihan::query()
            ->where('status', 'belum_bayar')
            ->whereHas('pelanggan', fn ($q) => $q->whereIn('jalur_id', $jalurIds)->where('status', 'aktif'))
            ->distinct()
            ->pluck('periode');

        $availableYears = $allUnpaidPeriodes
            ->map(fn ($p) => substr((string) $p, 0, 4))
            ->filter(fn ($y) => preg_match('/^\d{4}$/', $y))
            ->unique()
            ->sortDesc()
            ->values()
            ->all();

        $billQuery = Tagihan::with([
            'pelanggan.jalur:id,kode_jalur,nama_jalur',
            'pelanggan.golongan:id,kode_golongan,nama_golongan',
            'pembacaanMeter.fotoMeter',
        ])
            ->where('status', 'belum_bayar')
            ->whereHas('pelanggan', function ($q) use ($allowedJalurIds, $search) {
                $q->whereIn('jalur_id', $allowedJalurIds)
                    ->where('status', 'aktif');
                if ($search !== '') {
                    $q->where(function ($sq) use ($search) {
                        $sq->where('nomor_id_pelanggan', 'like', "%{$search}%")
                            ->orWhere('nama_lengkap', 'like', "%{$search}%")
                            ->orWhere('alamat', 'like', "%{$search}%");
                    });
                }
            });

        if ($tahun !== '' && $bulan !== '') {
            $billQuery->where('periode', "{$tahun}-{$bulan}");
        } elseif ($tahun !== '') {
            $billQuery->where('periode', 'like', "{$tahun}-%");
        } elseif ($bulan !== '') {
            $billQuery->where('periode', 'like', "%-{$bulan}");
        }

        $bills = $billQuery->orderByDesc('periode')->orderByDesc('id')->get();

        $grouped = $bills->groupBy('pelanggan_id');
        $customers = [];
        $jalurLabel = null;

        foreach ($grouped as $custBills) {
            /** @var Pelanggan $p */
            $p = $custBills->first()->pelanggan;
            if ($jalurFilter && $jalurLabel === null && $p->jalur) {
                $jalurLabel = $p->jalur->nama_jalur . ' (Kode ' . $p->jalur->kode_jalur . ')';
            }

            $mappedBills = $custBills->map(function (Tagihan $t) use ($request): array {
                $foto = $t->pembacaanMeter?->fotoMeter;
                $tglBaca = $t->pembacaanMeter?->tanggal_baca;
                return [
                    'tagihan_id' => $t->id,
                    'nomor_tagihan' => $t->nomor_tagihan,
                    'periode' => $t->periode,
                    'stan_lalu' => (int) ($t->pembacaanMeter?->stan_lalu ?? 0),
                    'stan_kini' => (int) ($t->pembacaanMeter?->stan_kini ?? 0),
                    'pemakaian_m3' => (int) $t->pemakaian_m3,
                    'biaya_pemakaian' => (int) $t->biaya_pemakaian,
                    'biaya_abodemen' => (int) $t->biaya_abodemen,
                    'total_tagihan' => (int) $t->total_tagihan,
                    'jatuh_tempo' => $t->jatuh_tempo?->toDateString(),
                    'tanggal_baca' => $tglBaca?->toIso8601String(),
                    'tanggal_baca_label' => $tglBaca ? $tglBaca->timezone('Asia/Jakarta')->format('d M Y, H:i') : '-',
                    'photo_url' => $this->meterPhotoUrl($foto, $request),
                ];
            })->values()->all();

            $customers[] = [
                'id' => $p->id,
                'nomor_id_pelanggan' => $p->nomor_id_pelanggan,
                'nama_lengkap' => $p->nama_lengkap,
                'alamat' => $p->alamat,
                'nomor_telepon' => $p->nomor_telepon,
                'jalur_id' => $p->jalur_id,
                'kode_jalur' => $p->jalur?->kode_jalur ?? '-',
                'nama_jalur' => $p->jalur?->nama_jalur ?? '-',
                'golongan_id' => $p->golongan_id,
                'nama_golongan' => $p->golongan?->nama_golongan ?? '-',
                'jumlah_tunggakan' => count($mappedBills),
                'total_tunggakan' => array_sum(array_column($mappedBills, 'total_tagihan')),
                'tagihan' => $mappedBills,
            ];
        }

        usort($customers, fn ($a, $b) => strcmp($a['nomor_id_pelanggan'], $b['nomor_id_pelanggan']));

        return [
            'summary' => [
                'total_pelanggan_menunggak' => count($customers),
                'total_tagihan_belum_bayar' => $bills->count(),
                'total_nominal_tunggakan' => (int) $bills->sum('total_tagihan'),
            ],
            'available_years' => $availableYears,
            'customers' => $customers,
            'filters' => [
                'q' => $search,
                'jalur_id' => $jalurFilter,
                'jalur_label' => $jalurLabel,
                'tahun' => $tahun,
                'bulan' => $bulan,
            ],
        ];
    }

    /**
     * POST /api/v1/cater/payments/midtrans/qris
     * Membuat QRIS Dinamis + Kode Unik 3 Digit (Android Listener Payment Gateway) di layar HP petugas Cater.
     */
    public function createMidtransQris(Request $request): JsonResponse
    {
        /** @var User $cater */
        $cater = $request->user();

        if (! $this->gatewayService->isEnabled()) {
            return response()->json([
                'success' => false,
                'message' => 'Pembayaran Cashless (Payment Gateway) saat ini dinonaktifkan oleh Admin.',
            ], 403);
        }

        $validated = $request->validate([
            'tagihan_ids' => ['required', 'array', 'min:1', 'max:24'],
            'tagihan_ids.*' => ['required', 'integer', 'exists:tagihan,id'],
        ]);

        $ids = array_values(array_unique(array_map('intval', $validated['tagihan_ids'])));
        $bills = Tagihan::with('pelanggan')->whereIn('id', $ids)->orderBy('periode')->get();
        if ($bills->count() !== count($ids)) {
            return response()->json(['success' => false, 'message' => 'Sebagian tagihan tidak ditemukan.'], 404);
        }

        $jalurIds = $cater->activeJalurIds();
        foreach ($bills as $b) {
            if (! in_array($b->pelanggan?->jalur_id, $jalurIds, true)) {
                return response()->json(['success' => false, 'message' => 'Akses ditolak: tagihan berada di luar jalur penugasan Anda.'], 403);
            }
        }

        try {
            $session = $this->gatewayService->createQrisTransaction($bills, $cater, $request, 'cater');

            return response()->json([
                'success' => true,
                'message' => $session['is_demo']
                    ? 'QRIS Cashless (Mode Demo) siap dipindai pelanggan.'
                    : 'QRIS Cashless Dinamis siap dipindai pelanggan di layar Anda.',
                'data' => [
                    'provider' => $session['provider'],
                    'order_id' => $session['order_id'],
                    'display_mode' => 'core_qris',
                    'is_simulation' => $session['is_demo'],
                    'is_demo' => $session['is_demo'],
                    'is_production' => ! $session['is_demo'],
                    'base_amount' => $session['base_amount'],
                    'unique_code' => $session['unique_code'],
                    'gross_amount' => $session['gross_amount'],
                    'merchant_name' => $session['merchant_name'],
                    'merchant_city' => $session['merchant_city'],
                    'qr_code_url' => null,
                    'qr_string' => $session['qr_string'],
                    'qr_svg_data_uri' => $session['qr_svg_data_uri'],
                    'snap_token' => null,
                    'snap_redirect_url' => null,
                    'expired_at' => $session['expired_at'],
                    'bills' => $bills->map(fn (Tagihan $b) => [
                        'tagihan_id' => $b->id,
                        'periode' => $b->periode,
                        'total_tagihan' => (int) $b->total_tagihan,
                    ])->values()->all(),
                ],
            ], 201);
        } catch (DomainException $e) {
            $msg = $e->getMessage();
            $code = str_contains($msg, 'dinonaktifkan') ? 403 : (str_contains($msg, 'berstatus') ? 409 : 422);
            return response()->json([
                'success' => false,
                'message' => $msg,
            ], $code);
        }
    }

    /**
     * GET /api/v1/cater/payments/midtrans/{order_id}/status
     * Auto-polling status QRIS Cashless di layar HP petugas Cater.
     */
    public function midtransQrisStatus(Request $request, string $orderId): JsonResponse
    {
        /** @var User $cater */
        $cater = $request->user();

        $this->gatewayService->expireStaleTransactions();

        $tx = TransaksiPaymentGateway::with(['tagihan.pelanggan', 'pembayaran'])
            ->where('order_id', $orderId)
            ->first();

        if (! $tx || ! $tx->tagihan?->pelanggan) {
            return response()->json(['success' => false, 'message' => 'Transaksi QRIS tidak ditemukan.'], 404);
        }

        if (! in_array($tx->tagihan->pelanggan->jalur_id, $cater->activeJalurIds(), true)) {
            return response()->json(['success' => false, 'message' => 'Akses ditolak di luar jalur penugasan Anda.'], 403);
        }

        $targetIds = $tx->targetTagihanIds();
        $payments = Pembayaran::with('tagihan')
            ->whereIn('tagihan_id', $targetIds)
            ->where('status_dana', '!=', 'dibatalkan')
            ->orderBy('id')
            ->get();

        $allBillsPaid = count($targetIds) > 0 && $payments->count() >= count($targetIds);
        $isPaid = $tx->isSettled() || $allBillsPaid;
        $meta = is_array($tx->raw_webhook_payload) ? $tx->raw_webhook_payload : [];

        return response()->json([
            'success' => true,
            'data' => [
                'provider' => $meta['provider'] ?? 'android_listener',
                'order_id' => $tx->order_id,
                'transaction_status' => $tx->transaction_status,
                'payment_type' => $tx->payment_type ?? 'qris_android_listener',
                'base_amount' => (int) ($meta['base_amount'] ?? $tx->gross_amount),
                'unique_code' => (int) ($meta['unique_code'] ?? 0),
                'gross_amount' => (int) $tx->gross_amount,
                'is_paid' => $isPaid,
                'settled_at' => $tx->settled_at?->toIso8601String() ?? $payments->first()?->tanggal_bayar?->toIso8601String(),
                'jumlah_tagihan' => $payments->count(),
                'total_nominal' => (int) ($payments->sum('nominal_bayar') ?: $tx->gross_amount),
                'pembayaran' => $payments->map(fn (Pembayaran $p) => [
                    'id' => $p->id,
                    'tagihan_id' => $p->tagihan_id,
                    'periode' => $p->tagihan?->periode ?? '',
                    'nomor_bukti' => $p->nomor_bukti,
                    'pemakaian_m3' => (int) ($p->tagihan?->pemakaian_m3 ?? 0),
                    'nominal_bayar' => (int) $p->nominal_bayar,
                    'kanal_bayar' => $p->kanal_bayar,
                    'status_dana' => $p->status_dana,
                    'tanggal_bayar' => $p->tanggal_bayar?->toIso8601String(),
                ])->values()->all(),
            ],
        ]);
    }

    /**
     * POST /api/v1/cater/payments/midtrans/{order_id}/cancel
     * Membatalkan transaksi QRIS Cashless yang masih pending.
     */
    public function cancelMidtransQris(Request $request, string $orderId): JsonResponse
    {
        /** @var User $cater */
        $cater = $request->user();

        $tx = TransaksiPaymentGateway::with('tagihan.pelanggan')
            ->where('order_id', $orderId)
            ->first();

        if (! $tx || ! $tx->tagihan?->pelanggan) {
            return response()->json(['success' => false, 'message' => 'Transaksi QRIS tidak ditemukan.'], 404);
        }

        if (! in_array($tx->tagihan->pelanggan->jalur_id, $cater->activeJalurIds(), true)) {
            return response()->json(['success' => false, 'message' => 'Akses ditolak di luar jalur penugasan Anda.'], 403);
        }

        if ($tx->isSettled()) {
            return response()->json([
                'success' => false,
                'already_paid' => true,
                'message' => 'Transaksi QRIS ini sudah berhasil terbayar dan tidak dapat dibatalkan.',
                'data' => ['order_id' => $tx->order_id, 'transaction_status' => $tx->transaction_status],
            ], 409);
        }

        $this->gatewayService->cancelPending(
            $tx,
            $cater,
            $request,
            'Dibatalkan oleh petugas (' . $cater->name . ')',
        );

        return response()->json([
            'success' => true,
            'already_paid' => false,
            'message' => 'Transaksi QRIS berhasil dibatalkan.',
            'data' => [
                'order_id' => $tx->order_id,
                'transaction_status' => 'cancel',
            ],
        ]);
    }

    /**
     * POST /api/v1/cater/payments/midtrans/{order_id}/simulate-pay
     * Simulasi pelunasan QRIS (hanya di non-production / mode demo).
     */
    public function simulateMidtransQris(Request $request, string $orderId): JsonResponse
    {
        /** @var User $cater */
        $cater = $request->user();

        $tx = TransaksiPaymentGateway::with('tagihan.pelanggan')
            ->where('order_id', $orderId)
            ->first();

        if (! $tx || ! $tx->tagihan?->pelanggan) {
            return response()->json(['success' => false, 'message' => 'Transaksi tidak ditemukan.'], 404);
        }

        if (! in_array($tx->tagihan->pelanggan->jalur_id, $cater->activeJalurIds(), true)) {
            return response()->json(['success' => false, 'message' => 'Akses ditolak di luar jalur penugasan Anda.'], 403);
        }

        if (app()->isProduction()) {
            return response()->json([
                'success' => false,
                'message' => 'Simulasi pembayaran tidak diizinkan pada lingkungan produksi.',
            ], 403);
        }

        $this->gatewayService->settleTransaction($tx, $cater, $request, ['simulated' => true]);

        return response()->json([
            'success' => true,
            'message' => 'Simulasi pelunasan QRIS berhasil dicatat.',
        ]);
    }

    /**
     * DELETE /api/v1/cater/payments/{pembayaran}
     * Khusus Admin: membatalkan pelunasan tagihan yang sudah terbayar (tunai Cater / kantor / cashless)
     * dan mengembalikan tagihan ke status `belum_bayar`.
     */
    public function adminCancelPayment(Request $request, Pembayaran $pembayaran): JsonResponse
    {
        /** @var User $actor */
        $actor = $request->user();
        if (! $actor->hasRole(Role::ADMIN)) {
            return response()->json([
                'success' => false,
                'message' => 'Hanya Admin yang dapat membatalkan pelunasan tagihan secara langsung.',
            ], 403);
        }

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

        $alasan = trim((string) ($validated['alasan'] ?? 'Pembatalan pelunasan langsung oleh Admin'));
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

        AuditLogger::log('admin_direct_cancel_payment', $actor->id, 'pembayaran', $pembayaran->id, [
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

    /**
     * GET /api/v1/cater/customers/form-meta
     * Mengembalikan jalur penugasan aktif Cater, golongan, & preview nomor 6-digit.
     */
    public function customerFormMeta(Request $request): JsonResponse
    {
        /** @var User $cater */
        $cater = $request->user();
        $jalurIds = $cater->activeJalurIds();
        $jalurs = Jalur::whereIn('id', $jalurIds)->orderBy('kode_jalur')->get(['id', 'kode_jalur', 'nama_jalur']);
        $golongans = Golongan::orderBy('id')->get(['id', 'kode_golongan', 'nama_golongan']);

        $preview = null;
        $requestedJalurId = $request->query('jalur_id') ? (int) $request->query('jalur_id') : ($jalurs->first()?->id);
        if ($requestedJalurId && in_array($requestedJalurId, $jalurIds, true)) {
            $j = $jalurs->firstWhere('id', $requestedJalurId);
            if ($j) {
                $preview = $this->customerNumberService->previewNextForJalur($j);
            }
        }

        return response()->json([
            'success' => true,
            'data' => [
                'cater_customer_write_enabled' => AppSetting::getBool(AppSetting::CATER_CUSTOMER_WRITE_ENABLED, false),
                'jalurs' => $jalurs,
                'golongans' => $golongans,
                'next_number' => $preview,
            ],
        ]);
    }

    /**
     * POST /api/v1/cater/customers
     * Tambah pelanggan baru oleh Cater (wajib konfigurasi Write aktif & jalur berada dalam penugasan Cater).
     */
    public function storeCustomer(Request $request): JsonResponse
    {
        /** @var User $cater */
        $cater = $request->user();
        if (! $cater->hasRole(Role::ADMIN) && ! AppSetting::getBool(AppSetting::CATER_CUSTOMER_WRITE_ENABLED, false)) {
            return response()->json([
                'success' => false,
                'message' => 'Akses tambah pelanggan oleh Cater saat ini berstatus Read-Only. Hubungi Admin untuk mengaktifkan mode Read/Write.',
            ], 403);
        }

        $validated = $request->validate([
            'jalur_id' => ['required', 'integer', 'exists:jalur,id'],
            'golongan_id' => ['required', 'integer', 'exists:golongan,id'],
            'nama_lengkap' => ['required', 'string', 'max:120'],
            'alamat' => ['required', 'string', 'max:255'],
            'nomor_telepon' => ['nullable', 'string', 'max:25'],
            'nomor_meter' => ['nullable', 'string', 'max:50'],
            'stan_awal' => ['required', 'integer', 'min:0'],
            'tanggal_bergabung' => ['nullable', 'date'],
        ]);

        if (! in_array((int) $validated['jalur_id'], $cater->activeJalurIds(), true)) {
            return response()->json([
                'success' => false,
                'message' => 'Akses ditolak: Anda hanya dapat menambahkan pelanggan pada jalur penugasan Anda.',
            ], 403);
        }

        $pelanggan = $this->customerNumberService->createCustomer($validated);

        AuditLogger::log('cater_create_pelanggan', $cater->id, 'pelanggan', $pelanggan->id, [
            'actor_roles' => $cater->roleNames(),
            'nomor_id_pelanggan' => $pelanggan->nomor_id_pelanggan,
            'jalur_id' => $pelanggan->jalur_id,
        ], $request);

        return response()->json([
            'success' => true,
            'message' => "Pelanggan {$pelanggan->nomor_id_pelanggan} ({$pelanggan->nama_lengkap}) berhasil ditambahkan.",
            'data' => [
                'id' => $pelanggan->id,
                'nomor_id_pelanggan' => $pelanggan->nomor_id_pelanggan,
            ],
        ], 201);
    }

    /**
     * PUT /api/v1/cater/customers/{pelanggan}
     * Edit data pelanggan oleh Cater dalam scope jalur penugasan (wajib konfigurasi Write aktif).
     */
    public function updateCustomer(Request $request, Pelanggan $pelanggan): JsonResponse
    {
        /** @var User $cater */
        $cater = $request->user();
        if (! $cater->hasRole(Role::ADMIN) && ! AppSetting::getBool(AppSetting::CATER_CUSTOMER_WRITE_ENABLED, false)) {
            return response()->json([
                'success' => false,
                'message' => 'Akses ubah pelanggan oleh Cater saat ini berstatus Read-Only.',
            ], 403);
        }

        if (! in_array((int) $pelanggan->jalur_id, $cater->activeJalurIds(), true)) {
            return response()->json([
                'success' => false,
                'message' => 'Akses ditolak: pelanggan ini berada di luar jalur penugasan Anda.',
            ], 403);
        }

        $validated = $request->validate([
            'golongan_id' => ['required', 'integer', 'exists:golongan,id'],
            'nama_lengkap' => ['required', 'string', 'max:120'],
            'alamat' => ['required', 'string', 'max:255'],
            'nomor_telepon' => ['nullable', 'string', 'max:25'],
            'nomor_meter' => ['nullable', 'string', 'max:50'],
            'stan_awal' => ['required', 'integer', 'min:0'],
            'status' => ['sometimes', 'in:aktif,nonaktif,putus_sementara'],
            'tanggal_bergabung' => ['nullable', 'date'],
        ]);

        $pelanggan->update($validated);

        AuditLogger::log('cater_update_pelanggan', $cater->id, 'pelanggan', $pelanggan->id, [
            'actor_roles' => $cater->roleNames(),
            'nomor_id_pelanggan' => $pelanggan->nomor_id_pelanggan,
        ], $request);

        return response()->json([
            'success' => true,
            'message' => "Data pelanggan {$pelanggan->nomor_id_pelanggan} berhasil diperbarui.",
        ]);
    }

    /**
     * PUT /api/v1/cater/readings/{reading}
     * Khusus Admin: ubah langsung angka stan meter yang sudah dicatat oleh Cater maupun Admin sendiri
     * (selama tagihan terkait belum dibayar).
     */
    public function adminUpdateReading(Request $request, PembacaanMeter $reading): JsonResponse
    {
        /** @var User $actor */
        $actor = $request->user();
        if (! $actor->hasRole(Role::ADMIN)) {
            return response()->json([
                'success' => false,
                'message' => 'Hanya Admin yang dapat mengubah stan meter yang sudah tercatat.',
            ], 403);
        }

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
                'message' => "Stan tidak dapat diubah karena tagihan sudah berstatus {$tagihan->status}.",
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
        DB::transaction(function () use ($reading, $tagihan, $stanBaru, $pemakaianBaru, $tipe, &$updatedTotal) {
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
                'Nominal tagihan berubah akibat revisi stan langsung oleh Admin.',
                $request,
            );
        }

        AuditLogger::log('admin_direct_edit_reading', $actor->id, 'pembacaan_meter', $reading->id, [
            'actor_roles' => $actor->roleNames(),
            'pelanggan_id' => $reading->pelanggan_id,
            'periode' => $reading->periode,
            'before' => $before,
            'after' => [
                'stan_kini' => $stanBaru,
                'pemakaian_m3' => $pemakaianBaru,
                'total_tagihan' => $updatedTotal,
            ],
            'alasan' => trim((string) ($validated['alasan'] ?? 'Perubahan stan langsung oleh Admin')),
        ], $request);

        return response()->json([
            'success' => true,
            'message' => "Stan meter {$reading->pelanggan->nomor_id_pelanggan} ({$reading->periode}) berhasil diubah menjadi {$stanBaru} m³.",
            'data' => [
                'reading_id' => $reading->id,
                'stan_kini' => $stanBaru,
                'pemakaian_m3' => $pemakaianBaru,
                'total_tagihan' => $updatedTotal,
            ],
        ]);
    }

    /**
     * DELETE /api/v1/cater/readings/{reading}
     * Khusus Admin: batalkan/hapus pencatatan meter & tagihan terkait jika tagihan masih belum_bayar.
     */
    public function adminCancelReading(Request $request, PembacaanMeter $reading): JsonResponse
    {
        /** @var User $actor */
        $actor = $request->user();
        if (! $actor->hasRole(Role::ADMIN)) {
            return response()->json([
                'success' => false,
                'message' => 'Hanya Admin yang dapat membatalkan catatan meter.',
            ], 403);
        }

        $reading->load(['pelanggan', 'tagihan.pembayaran', 'fotoMeter']);
        $tagihan = $reading->tagihan;
        if ($tagihan && ($tagihan->status !== 'belum_bayar' || $tagihan->pembayaran->where('status_dana', '!=', 'dibatalkan')->isNotEmpty())) {
            return response()->json([
                'success' => false,
                'message' => 'Catatan meter tidak dapat dibatalkan karena tagihan sudah dibayar.',
            ], 422);
        }

        $nomorId = $reading->pelanggan?->nomor_id_pelanggan ?? '-';
        $periode = $reading->periode;
        $readingId = $reading->id;
        $before = [
            'stan_lalu' => (int) $reading->stan_lalu,
            'stan_kini' => (int) $reading->stan_kini,
            'pemakaian_m3' => (int) $reading->pemakaian_m3,
            'cater_id' => $reading->cater_id,
        ];

        if ($tagihan) {
            $this->midtransService->invalidatePendingTransactionsForBill(
                $tagihan,
                'Catatan meter dibatalkan oleh Admin.',
                $request,
            );
        }

        $photoPath = $reading->fotoMeter?->file_path;

        DB::transaction(function () use ($reading, $tagihan) {
            if ($tagihan) {
                TransaksiPaymentGateway::where('tagihan_id', $tagihan->id)->delete();
                $tagihan->delete();
            }
            if ($reading->fotoMeter) {
                $reading->fotoMeter->delete();
            }
            JejakKoreksi::where('entitas_tipe', 'pembacaan_meter')
                ->where('entitas_id', $reading->id)
                ->delete();
            $reading->delete();
        });

        if ($photoPath && Storage::disk('public')->exists($photoPath)) {
            Storage::disk('public')->delete($photoPath);
        }

        AuditLogger::log('admin_direct_cancel_reading', $actor->id, 'pembacaan_meter', $readingId, [
            'actor_roles' => $actor->roleNames(),
            'nomor_id_pelanggan' => $nomorId,
            'periode' => $periode,
            'before' => $before,
        ], $request);

        return response()->json([
            'success' => true,
            'message' => "Catatan meter {$nomorId} periode {$periode} berhasil dibatalkan.",
        ]);
    }
}
