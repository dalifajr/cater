<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\FotoMeter;
use App\Models\Golongan;
use App\Models\JejakKoreksi;
use App\Models\Pelanggan;
use App\Models\PembacaanMeter;
use App\Models\Pembayaran;
use App\Models\PeriodePencatatan;
use App\Models\Role;
use App\Models\User;
use App\Notifications\CaterMisreadReportNotification;
use App\Services\AuditLogger;
use App\Services\BillingService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Notification;
use Illuminate\Support\Facades\Storage;

class CaterOperationController extends Controller
{
    public function __construct(protected BillingService $billingService)
    {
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
            ->whereHas('pelanggan', fn ($q) => $q->whereIn('jalur_id', $jalurIds))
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

        $assignedJalurs = $cater->penugasanCater()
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
                ->with(['tagihan', 'fotoMeter'])
                ->orderByDesc('periode')
                ->orderByDesc('id'),
            'tagihan' => fn ($q) => $q->whereIn('status', ['belum_bayar', 'menunggu_verifikasi_setoran'])->orderBy('periode'),
        ])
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
            'biaya_abodemen' => (int) ($g->activeTarif?->biaya_abodemen ?? 5000),
            'biaya_admin' => (int) ($g->activeTarif?->biaya_admin ?? 0),
            'subsidi' => (int) ($g->activeTarif?->subsidi ?? 0),
        ])->values();

        return response()->json([
            'success' => true,
            'message' => 'Data jalur penugasan siap disinkronkan ke perangkat lokal.',
            'data' => [
                'synced_at' => now()->toIso8601String(),
                'periode' => $periode,
                'periode_aktif' => $selectedPeriod->toApiPayload(),
                'daftar_periode' => $allPeriods->map(fn (PeriodePencatatan $pp) => $pp->toApiPayload())->values(),
                'jalur_penugasan' => $assignedJalurs,
                'tarif_aktif' => $tarifs,
                'pelanggan' => $customers->map(function (Pelanggan $p) use ($periode, $koreksiByReading) {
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
                        $foto = $periodReading->fotoMeter;
                        /** @var JejakKoreksi|null $koreksi */
                        $koreksi = $koreksiByReading->get($periodReading->id);

                        $catatanPeriodeIni = [
                            'reading_id' => $periodReading->id,
                            'stan_lalu' => (int) $periodReading->stan_lalu,
                            'stan_kini' => (int) $periodReading->stan_kini,
                            'pemakaian_m3' => (int) $periodReading->pemakaian_m3,
                            'biaya_pemakaian' => (int) ($bill?->biaya_pemakaian ?? 0),
                            'biaya_abodemen' => (int) ($bill?->biaya_abodemen ?? 5000),
                            'total_tagihan' => (int) ($bill?->total_tagihan ?? 0),
                            'status_tagihan' => (string) ($bill?->status ?? 'belum_bayar'),
                            'tanggal_baca' => $periodReading->tanggal_baca?->toIso8601String(),
                            'photo_url' => $foto && $foto->file_path ? Storage::disk('public')->url($foto->file_path) : null,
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
                        'jalur_id' => $p->jalur_id,
                        'kode_jalur' => $p->jalur?->kode_jalur,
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
        $search = trim((string) $request->query('search', ''));
        $statusBaca = (string) $request->query('status_baca', '');
        $jalurIds = $cater->activeJalurIds();

        $query = Pelanggan::with(['jalur:id,kode_jalur,nama_jalur', 'golongan:id,kode_golongan,nama_golongan', 'latestReading'])
            ->whereIn('jalur_id', $jalurIds)
            ->where('status', 'aktif');

        if ($search !== '') {
            $query->where(function ($q) use ($search) {
                $q->where('nomor_id_pelanggan', 'like', "%{$search}%")
                    ->orWhere('nama_lengkap', 'like', "%{$search}%")
                    ->orWhere('alamat', 'like', "%{$search}%");
            });
        }

        if ($statusBaca === 'sudah') {
            $query->whereHas('pembacaanMeter', fn ($q) => $q->where('periode', $periode));
        } elseif ($statusBaca === 'belum') {
            $query->whereDoesntHave('pembacaanMeter', fn ($q) => $q->where('periode', $periode));
        }

        $paginated = $query->orderBy('nomor_id_pelanggan')->paginate(30);

        return response()->json([
            'success' => true,
            'message' => 'Daftar pelanggan jalur penugasan.',
            'data' => $paginated->items(),
            'meta' => [
                'current_page' => $paginated->currentPage(),
                'last_page' => $paginated->lastPage(),
                'total' => $paginated->total(),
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

        // Pastikan pelanggan memang berada di jalur penugasan cater ini
        $pelanggan = Pelanggan::findOrFail($validated['pelanggan_id']);
        if (!in_array($pelanggan->jalur_id, $cater->activeJalurIds(), true)) {
            AuditLogger::log('reading_denied_outside_jalur', $cater->id, 'pelanggan', $pelanggan->id, [], $request);
            return response()->json([
                'success' => false,
                'message' => 'Akses ditolak: pelanggan bukan bagian dari jalur penugasan Anda.',
            ], 403);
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
                'photo_url' => Storage::disk('public')->url($storedPath),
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
        $admins = User::whereHas('role', fn ($q) => $q->where('name', Role::ADMIN))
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
}
