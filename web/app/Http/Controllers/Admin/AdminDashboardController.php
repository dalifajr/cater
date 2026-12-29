<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Models\Golongan;
use App\Models\Jalur;
use App\Models\JejakKoreksi;
use App\Models\Pelanggan;
use App\Models\PembacaanMeter;
use App\Models\PenugasanCater;
use App\Models\PeriodePencatatan;
use App\Models\Role;
use App\Models\Tagihan;
use App\Models\User;
use App\Models\VersiTarif;
use App\Services\AuditLogger;
use App\Services\BillingService;
use App\Services\CustomerNumberService;
use App\Services\MidtransService;
use Barryvdh\DomPDF\Facade\Pdf;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Response;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\View\View;

class AdminDashboardController extends Controller
{
    public function __construct(
        protected CustomerNumberService $customerNumbers,
        protected BillingService $billingService,
        protected MidtransService $midtransService,
    ) {
    }

    public function dashboard(): View
    {
        $activePeriod = PeriodePencatatan::active();
        $periode = $activePeriod->periode;

        $stats = [
            'pelanggan_aktif' => Pelanggan::where('status', 'aktif')->count(),
            'pelanggan_total' => Pelanggan::count(),
            'jalur_aktif' => Jalur::where('is_active', true)->count(),
            'cater_aktif' => User::whereHas('role', fn ($q) => $q->where('name', Role::CATER))->where('is_active', true)->count(),
            'tercatat_bulan_ini' => PembacaanMeter::where('periode', $periode)->count(),
            'tarif_pending' => VersiTarif::where('status', 'menunggu_persetujuan')->count(),
        ];

        $jalurSummary = Jalur::with(['activePenugasan.cater'])
            ->withCount(['pelanggan as aktif_count' => fn ($q) => $q->where('status', 'aktif')])
            ->orderBy('kode_jalur')
            ->get();

        $golonganList = Golongan::with('activeTarif')->withCount('pelanggan')->orderBy('kode_golongan')->get();
        $recentCustomers = Pelanggan::with(['jalur', 'golongan'])
            ->orderBy('nomor_id_pelanggan')
            ->limit(6)
            ->get();
        $latestTarifVersion = VersiTarif::where('status', 'aktif')->max('nomor_versi') ?? 1;

        return view('admin.dashboard', compact(
            'stats',
            'jalurSummary',
            'golonganList',
            'periode',
            'activePeriod',
            'recentCustomers',
            'latestTarifVersion'
        ));
    }

    // ── Pengaturan Periode Pencatatan Meter oleh Admin ──
    public function periodeIndex(): View
    {
        $activePeriod = PeriodePencatatan::active();
        $periodes = PeriodePencatatan::with('pengatur')
            ->orderByDesc('periode')
            ->get()
            ->map(function (PeriodePencatatan $p) {
                $p->recorded_count = PembacaanMeter::where('periode', $p->periode)->count();
                return $p;
            });

        $totalPelangganAktif = Pelanggan::where('status', 'aktif')->count();

        return view('admin.periode', compact('activePeriod', 'periodes', 'totalPelangganAktif'));
    }

    public function periodeStore(Request $request): RedirectResponse
    {
        $validated = $request->validate([
            'periode' => ['required', 'regex:/^\d{4}-\d{2}$/'],
            'tanggal_mulai' => ['nullable', 'date'],
            'tanggal_selesai' => ['nullable', 'date', 'after_or_equal:tanggal_mulai'],
            'jatuh_tempo_hari' => ['required', 'integer', 'min:1', 'max:31'],
            'status' => ['required', 'in:dibuka,ditutup'],
            'catatan' => ['nullable', 'string', 'max:500'],
            'jadikan_aktif' => ['nullable', 'boolean'],
        ]);

        $setActive = (bool) ($validated['jadikan_aktif'] ?? true);

        $record = DB::transaction(function () use ($validated, $setActive) {
            if ($setActive) {
                PeriodePencatatan::where('is_aktif', true)->update(['is_aktif' => false]);
            }

            return PeriodePencatatan::updateOrCreate(
                ['periode' => $validated['periode']],
                [
                    'tanggal_mulai' => $validated['tanggal_mulai'] ?? null,
                    'tanggal_selesai' => $validated['tanggal_selesai'] ?? null,
                    'jatuh_tempo_hari' => (int) $validated['jatuh_tempo_hari'],
                    'status' => $validated['status'],
                    'is_aktif' => $setActive ? true : PeriodePencatatan::where('periode', $validated['periode'])->value('is_aktif') ?? false,
                    'catatan' => $validated['catatan'] ?? null,
                    'diatur_oleh' => Auth::id(),
                ]
            );
        });

        AuditLogger::log('admin_save_periode', Auth::id(), 'periode_pencatatan', $record->id, [
            'periode' => $record->periode,
            'status' => $record->status,
            'is_aktif' => $record->is_aktif,
        ], $request);

        return redirect()->route('admin.periode.index')
            ->with('success', "Periode pencatatan {$record->periode} disimpan (Status: " . strtoupper($record->status) . ($record->is_aktif ? ' • Periode Aktif' : '') . ').');
    }

    public function periodeActivate(Request $request, PeriodePencatatan $periode): RedirectResponse
    {
        DB::transaction(function () use ($periode) {
            PeriodePencatatan::where('is_aktif', true)->update(['is_aktif' => false]);
            $periode->update([
                'is_aktif' => true,
                'diatur_oleh' => Auth::id(),
            ]);
        });

        AuditLogger::log('admin_activate_periode', Auth::id(), 'periode_pencatatan', $periode->id, [
            'periode' => $periode->periode,
        ], $request);

        return back()->with('success', "Periode {$periode->periode} kini ditetapkan sebagai Periode Pencatatan Aktif.");
    }

    public function periodeToggleStatus(Request $request, PeriodePencatatan $periode): RedirectResponse
    {
        $nextStatus = $periode->status === 'dibuka' ? 'ditutup' : 'dibuka';
        $periode->update([
            'status' => $nextStatus,
            'diatur_oleh' => Auth::id(),
        ]);

        AuditLogger::log('admin_toggle_periode', Auth::id(), 'periode_pencatatan', $periode->id, [
            'periode' => $periode->periode,
            'status' => $nextStatus,
        ], $request);

        return back()->with('success', "Status pencatatan periode {$periode->periode} diubah menjadi " . strtoupper($nextStatus) . '.');
    }

    public function periodeDestroy(Request $request, PeriodePencatatan $periode): RedirectResponse
    {
        if ($periode->is_aktif) {
            return back()->with('error', "Periode {$periode->periode} sedang aktif dan tidak dapat dihapus. Aktifkan periode lain terlebih dahulu.");
        }

        $readingCount = PembacaanMeter::where('periode', $periode->periode)->count();
        if ($readingCount > 0) {
            return back()->with('error', "Periode {$periode->periode} sudah memiliki {$readingCount} data pembacaan meter sehingga tidak dapat dihapus.");
        }

        $label = $periode->periode;
        $id = $periode->id;
        $periode->delete();

        AuditLogger::log('admin_delete_periode', Auth::id(), 'periode_pencatatan', $id, [
            'periode' => $label,
        ], $request);

        return redirect()->route('admin.periode.index')
            ->with('success', "Periode pencatatan {$label} berhasil dihapus.");
    }

    // ── Manajemen 457 Pelanggan ──
    public function pelangganIndex(Request $request): View
    {
        $search = trim((string) $request->query('q', ''));
        $jalurId = $request->query('jalur_id');
        $golonganId = $request->query('golongan_id');
        $status = $request->query('status');
        $bergabungDari = trim((string) $request->query('bergabung_dari', ''));
        $bergabungSampai = trim((string) $request->query('bergabung_sampai', ''));

        $query = Pelanggan::with(['jalur', 'golongan', 'latestReading'])
            ->withCount(['pembacaanMeter', 'tagihan']);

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
        if ($golonganId) {
            $query->where('golongan_id', $golonganId);
        }
        if ($status) {
            $query->where('status', $status);
        }
        if ($bergabungDari !== '' && preg_match('/^\d{4}-\d{2}-\d{2}$/', $bergabungDari)) {
            $query->whereDate('tanggal_bergabung', '>=', $bergabungDari);
        }
        if ($bergabungSampai !== '' && preg_match('/^\d{4}-\d{2}-\d{2}$/', $bergabungSampai)) {
            $query->whereDate('tanggal_bergabung', '<=', $bergabungSampai);
        }

        $pelanggan = $query->orderBy('nomor_id_pelanggan')->paginate(25)->withQueryString();
        $jalurs = Jalur::where('is_active', true)->orderBy('kode_jalur')->get();
        $golongans = Golongan::orderBy('kode_golongan')->get();

        return view('admin.pelanggan', compact(
            'pelanggan',
            'jalurs',
            'golongans',
            'search',
            'jalurId',
            'golonganId',
            'status',
            'bergabungDari',
            'bergabungSampai'
        ));
    }

    public function pelangganStore(Request $request): RedirectResponse
    {
        $validated = $request->validate([
            'jalur_id' => ['required', 'integer', 'exists:jalur,id'],
            'golongan_id' => ['required', 'integer', 'exists:golongan,id'],
            'nomor_meter' => ['nullable', 'string', 'max:32'],
            'nama_lengkap' => ['required', 'string', 'max:150'],
            'alamat' => ['required', 'string', 'max:500'],
            'nomor_telepon' => ['nullable', 'string', 'max:24'],
            'stan_awal' => ['nullable', 'integer', 'min:0'],
            'status' => ['nullable', 'in:aktif,nonaktif'],
            'tanggal_bergabung' => ['nullable', 'date'],
        ]);

        $pelanggan = $this->customerNumbers->createCustomer($validated);

        AuditLogger::log('admin_create_pelanggan', Auth::id(), 'pelanggan', $pelanggan->id, [
            'nomor_id_pelanggan' => $pelanggan->nomor_id_pelanggan,
            'nomor_meter' => $pelanggan->nomor_meter,
            'nama_lengkap' => $pelanggan->nama_lengkap,
        ], $request);

        return redirect()->route('admin.pelanggan.index')
            ->with('success', "Pelanggan {$pelanggan->nama_lengkap} berhasil ditambahkan dengan ID {$pelanggan->nomor_id_pelanggan}.");
    }

    public function pelangganShow(Pelanggan $pelanggan): View
    {
        $pelanggan->load([
            'jalur.activePenugasan.cater',
            'golongan.activeTarif',
        ])->loadCount(['pembacaanMeter', 'tagihan']);

        $activePeriod = PeriodePencatatan::active();
        $riwayat = PembacaanMeter::with([
            'cater:id,name',
            'fotoMeter',
            'tagihan.versiTarif',
            'tagihan.pembayaran' => fn ($q) => $q->where('status_dana', '!=', 'dibatalkan')->with('penerima:id,name'),
        ])
            ->where('pelanggan_id', $pelanggan->id)
            ->orderByDesc('periode')
            ->orderByDesc('id')
            ->paginate(12);

        $currentReading = PembacaanMeter::with('tagihan.pembayaran', 'fotoMeter')
            ->where('pelanggan_id', $pelanggan->id)
            ->where('periode', $activePeriod->periode)
            ->first()
            ?? $riwayat->first();

        $totalTunggakan = (int) Tagihan::where('pelanggan_id', $pelanggan->id)
            ->where('status', 'belum_bayar')
            ->sum('total_tagihan');
        $jumlahTunggakan = Tagihan::where('pelanggan_id', $pelanggan->id)
            ->where('status', 'belum_bayar')
            ->count();

        $latestPhotoReading = PembacaanMeter::with(['fotoMeter', 'cater:id,name', 'tagihan.versiTarif', 'tagihan.pembayaran'])
            ->where('pelanggan_id', $pelanggan->id)
            ->whereHas('fotoMeter')
            ->latest('id')
            ->first();

        $golongans = Golongan::orderBy('kode_golongan')->get();
        $usageChart = $pelanggan->usageChartData(12);

        return view('admin.pelanggan-detail', compact(
            'pelanggan',
            'activePeriod',
            'riwayat',
            'currentReading',
            'totalTunggakan',
            'jumlahTunggakan',
            'latestPhotoReading',
            'golongans',
            'usageChart'
        ));
    }

    public function tagihanBuktiPdf(Tagihan $tagihan): Response
    {
        $tagihan->load([
            'pelanggan.jalur',
            'pelanggan.golongan',
            'pembacaanMeter',
            'pembayaran.penerima',
        ]);

        $pdf = Pdf::loadView('pdf.bukti-tagihan', compact('tagihan'))->setPaper('a5', 'portrait');
        return $pdf->download('bukti-' . $tagihan->nomor_tagihan . '.pdf');
    }

    public function pelangganUpdate(Request $request, Pelanggan $pelanggan): RedirectResponse
    {
        $validated = $request->validate([
            'golongan_id' => ['required', 'integer', 'exists:golongan,id'],
            'nomor_meter' => ['nullable', 'string', 'max:32'],
            'nama_lengkap' => ['required', 'string', 'max:150'],
            'alamat' => ['required', 'string', 'max:500'],
            'nomor_telepon' => ['nullable', 'string', 'max:24'],
            'stan_awal' => ['nullable', 'integer', 'min:0'],
            'status' => ['required', 'in:aktif,nonaktif'],
            'tanggal_bergabung' => ['nullable', 'date'],
        ]);

        $nomorMeter = trim((string) ($validated['nomor_meter'] ?? ''));
        $payload = [
            'golongan_id' => $validated['golongan_id'],
            'nomor_meter' => $nomorMeter !== '' ? $nomorMeter : ($pelanggan->nomor_meter ?: ('WM-' . $pelanggan->nomor_id_pelanggan)),
            'nama_lengkap' => $validated['nama_lengkap'],
            'alamat' => $validated['alamat'],
            'nomor_telepon' => $validated['nomor_telepon'] ?? null,
            'status' => $validated['status'],
        ];
        if (! empty($validated['tanggal_bergabung'])) {
            $payload['tanggal_bergabung'] = $validated['tanggal_bergabung'];
        }

        // Stan awal hanya boleh diubah jika belum pernah ada pembacaan meter
        if (array_key_exists('stan_awal', $validated) && $validated['stan_awal'] !== null && !$pelanggan->pembacaanMeter()->exists()) {
            $payload['stan_awal'] = (int) $validated['stan_awal'];
        }

        $before = $pelanggan->only(['golongan_id', 'nomor_meter', 'nama_lengkap', 'alamat', 'nomor_telepon', 'stan_awal', 'status']);
        $pelanggan->update($payload);

        AuditLogger::log('admin_update_pelanggan', Auth::id(), 'pelanggan', $pelanggan->id, [
            'before' => $before,
            'after' => $payload,
        ], $request);

        return back()->with('success', "Data pelanggan {$pelanggan->nomor_id_pelanggan} ({$pelanggan->nama_lengkap}) berhasil diperbarui.");
    }

    public function pelangganDestroy(Request $request, Pelanggan $pelanggan): RedirectResponse
    {
        if ($pelanggan->pembacaanMeter()->exists() || $pelanggan->tagihan()->exists()) {
            return back()->with('error', "Pelanggan {$pelanggan->nomor_id_pelanggan} sudah memiliki riwayat pembacaan/tagihan. Ubah status menjadi Nonaktif alih-alih menghapus permanen.");
        }

        $nomor = $pelanggan->nomor_id_pelanggan;
        $nama = $pelanggan->nama_lengkap;
        $id = $pelanggan->id;
        $pelanggan->delete();

        AuditLogger::log('admin_delete_pelanggan', Auth::id(), 'pelanggan', $id, [
            'nomor_id_pelanggan' => $nomor,
            'nama_lengkap' => $nama,
        ], $request);

        return redirect()->route('admin.pelanggan.index')
            ->with('success', "Pelanggan {$nomor} ({$nama}) berhasil dihapus permanen.");
    }

    public function nextCustomerNumber(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'jalur_id' => ['required', 'integer', 'exists:jalur,id'],
        ]);

        $jalur = Jalur::findOrFail($validated['jalur_id']);
        $preview = $this->customerNumbers->previewNextForJalur($jalur);

        return response()->json([
            'success' => true,
            'data' => $preview,
        ]);
    }

    // ── Manajemen Golongan & Versi Tarif ──
    public function tarifIndex(): View
    {
        $golongans = Golongan::with(['versiTarif' => fn ($q) => $q->with(['pengaju', 'penyetuju'])->orderByDesc('nomor_versi')])
            ->orderBy('kode_golongan')
            ->get();

        return view('admin.tarif', compact('golongans'));
    }

    public function tarifPropose(Request $request): RedirectResponse
    {
        $validated = $request->validate([
            'golongan_id' => ['required', 'integer', 'exists:golongan,id'],
            'tarif_per_m3' => ['required', 'integer', 'min:0'],
            'biaya_abodemen' => ['required', 'integer', 'min:0'],
            'biaya_admin' => ['nullable', 'integer', 'min:0'],
            'subsidi' => ['nullable', 'integer', 'min:0'],
            'berlaku_mulai' => ['required', 'date'],
            'catatan_persetujuan' => ['nullable', 'string', 'max:300'],
        ]);

        $nextVersion = ((int) VersiTarif::where('golongan_id', $validated['golongan_id'])->max('nomor_versi')) + 1;

        $versi = VersiTarif::create([
            'golongan_id' => $validated['golongan_id'],
            'nomor_versi' => $nextVersion,
            'tarif_per_m3' => $validated['tarif_per_m3'],
            'biaya_abodemen' => $validated['biaya_abodemen'],
            'biaya_admin' => (int) ($validated['biaya_admin'] ?? 0),
            'denda_keterlambatan' => 0,
            'subsidi' => (int) ($validated['subsidi'] ?? 0),
            'berlaku_mulai' => $validated['berlaku_mulai'],
            'status' => 'menunggu_persetujuan',
            'diajukan_oleh' => Auth::id(),
            'catatan_persetujuan' => $validated['catatan_persetujuan'] ?? 'Pengajuan pembaruan tarif oleh Unit Tata Usaha.',
        ]);

        AuditLogger::log('admin_propose_tarif', Auth::id(), 'versi_tarif', $versi->id, $validated, $request);

        return back()->with('success', "Pengajuan Versi Tarif v{$nextVersion} berhasil dikirim dan menunggu persetujuan Pimpinan (Ketua).");
    }

    public function tarifUpdate(Request $request, VersiTarif $versiTarif): RedirectResponse
    {
        if ($versiTarif->status !== 'menunggu_persetujuan') {
            return back()->with('error', 'Hanya usulan tarif yang berstatus Menunggu Persetujuan yang dapat diubah.');
        }

        $validated = $request->validate([
            'tarif_per_m3' => ['required', 'integer', 'min:0'],
            'biaya_abodemen' => ['required', 'integer', 'min:0'],
            'biaya_admin' => ['nullable', 'integer', 'min:0'],
            'subsidi' => ['nullable', 'integer', 'min:0'],
            'berlaku_mulai' => ['required', 'date'],
            'catatan_persetujuan' => ['nullable', 'string', 'max:300'],
        ]);

        $versiTarif->update([
            'tarif_per_m3' => $validated['tarif_per_m3'],
            'biaya_abodemen' => $validated['biaya_abodemen'],
            'biaya_admin' => (int) ($validated['biaya_admin'] ?? 0),
            'subsidi' => (int) ($validated['subsidi'] ?? 0),
            'berlaku_mulai' => $validated['berlaku_mulai'],
            'catatan_persetujuan' => $validated['catatan_persetujuan'] ?? $versiTarif->catatan_persetujuan,
        ]);

        AuditLogger::log('admin_update_tarif_proposal', Auth::id(), 'versi_tarif', $versiTarif->id, $validated, $request);

        return back()->with('success', "Usulan Versi Tarif v{$versiTarif->nomor_versi} berhasil diperbarui.");
    }

    public function tarifDestroy(Request $request, VersiTarif $versiTarif): RedirectResponse
    {
        if ($versiTarif->status !== 'menunggu_persetujuan') {
            return back()->with('error', 'Tarif yang sudah aktif atau diputuskan Pimpinan tidak dapat dihapus demi audit trail.');
        }

        $ver = $versiTarif->nomor_versi;
        $id = $versiTarif->id;
        $versiTarif->delete();

        AuditLogger::log('admin_delete_tarif_proposal', Auth::id(), 'versi_tarif', $id, ['nomor_versi' => $ver], $request);

        return back()->with('success', "Usulan Versi Tarif v{$ver} berhasil dibatalkan.");
    }

    // ── Manajemen Jalur & Penugasan 3 Cater ──
    public function jalurIndex(): View
    {
        $jalurs = Jalur::with(['activePenugasan.cater'])
            ->withCount('pelanggan')
            ->orderBy('kode_jalur')
            ->get();

        $caters = User::whereHas('role', fn ($q) => $q->where('name', Role::CATER))
            ->where('is_active', true)
            ->orderBy('name')
            ->get();

        return view('admin.jalur', compact('jalurs', 'caters'));
    }

    public function jalurStore(Request $request): RedirectResponse
    {
        $validated = $request->validate([
            'kode_jalur' => ['required', 'regex:/^\d{2}$/', 'unique:jalur,kode_jalur'],
            'nama_jalur' => ['required', 'string', 'max:100'],
            'deskripsi' => ['nullable', 'string', 'max:300'],
        ]);

        $jalur = Jalur::create($validated + ['is_active' => true]);
        AuditLogger::log('admin_create_jalur', Auth::id(), 'jalur', $jalur->id, $validated, $request);

        return back()->with('success', "Jalur {$jalur->kode_jalur} ({$jalur->nama_jalur}) berhasil ditambahkan.");
    }

    public function jalurUpdate(Request $request, Jalur $jalur): RedirectResponse
    {
        $validated = $request->validate([
            'nama_jalur' => ['required', 'string', 'max:100'],
            'deskripsi' => ['nullable', 'string', 'max:300'],
            'is_active' => ['required', 'boolean'],
        ]);

        $before = $jalur->only(['nama_jalur', 'deskripsi', 'is_active']);
        $jalur->update($validated);

        AuditLogger::log('admin_update_jalur', Auth::id(), 'jalur', $jalur->id, [
            'before' => $before,
            'after' => $validated,
        ], $request);

        return back()->with('success', "Jalur {$jalur->kode_jalur} ({$jalur->nama_jalur}) berhasil diperbarui.");
    }

    public function jalurDestroy(Request $request, Jalur $jalur): RedirectResponse
    {
        $count = $jalur->pelanggan()->count();
        if ($count > 0) {
            return back()->with('error', "Jalur {$jalur->kode_jalur} masih memiliki {$count} pelanggan terdaftar dan tidak dapat dihapus.");
        }

        $kode = $jalur->kode_jalur;
        $id = $jalur->id;
        PenugasanCater::where('jalur_id', $jalur->id)->delete();
        $jalur->delete();

        AuditLogger::log('admin_delete_jalur', Auth::id(), 'jalur', $id, ['kode_jalur' => $kode], $request);

        return redirect()->route('admin.jalur.index')
            ->with('success', "Jalur {$kode} berhasil dihapus.");
    }

    public function jalurAssignCater(Request $request, Jalur $jalur): RedirectResponse
    {
        $validated = $request->validate([
            'user_id' => ['required', 'integer', 'exists:users,id'],
        ]);

        $cater = User::with('role')->findOrFail($validated['user_id']);
        if (!$cater->hasRole(Role::CATER)) {
            return back()->with('error', 'Penugasan jalur hanya dapat diberikan kepada akun berperanan tunggal Cater.');
        }

        PenugasanCater::where('jalur_id', $jalur->id)
            ->where('is_active', true)
            ->update(['is_active' => false, 'tanggal_selesai' => now()->toDateString()]);

        PenugasanCater::create([
            'user_id' => $cater->id,
            'jalur_id' => $jalur->id,
            'tanggal_mulai' => now()->toDateString(),
            'is_active' => true,
        ]);

        AuditLogger::log('admin_assign_cater', Auth::id(), 'jalur', $jalur->id, [
            'cater_id' => $cater->id,
            'cater_username' => $cater->username,
        ], $request);

        return back()->with('success', "Petugas {$cater->name} ditugaskan ke Jalur {$jalur->kode_jalur}.");
    }

    // ── Manajemen Akun Internal Peran Tunggal (1 Akun = 1 Peran) ──
    public function usersIndex(): View
    {
        $users = User::with('role')->orderBy('role_id')->orderBy('id')->get();
        $roles = Role::orderBy('id')->get();
        $jalurs = Jalur::where('is_active', true)->orderBy('kode_jalur')->get();

        return view('admin.users', compact('users', 'roles', 'jalurs'));
    }

    public function usersStore(Request $request): RedirectResponse
    {
        $validated = $request->validate([
            'name' => ['required', 'string', 'max:100'],
            'username' => ['required', 'alpha_dash', 'min:3', 'max:64', 'unique:users,username'],
            'email' => ['required', 'email', 'max:120', 'unique:users,email'],
            'role_id' => ['required', 'integer', 'exists:roles,id'],
            'password' => ['required', 'string', 'min:8'],
            'jalur_id' => ['nullable', 'integer', 'exists:jalur,id'],
        ]);

        $user = User::create([
            'name' => $validated['name'],
            'username' => strtolower($validated['username']),
            'email' => strtolower($validated['email']),
            'role_id' => $validated['role_id'],
            'password' => Hash::make($validated['password']),
            'is_active' => true,
        ]);

        // Jika peran adalah Cater dan jalur awal dipilih pada modal, langsung tugaskan jalurnya
        $role = Role::find($validated['role_id']);
        if ($role && $role->name === Role::CATER && ! empty($validated['jalur_id'])) {
            PenugasanCater::firstOrCreate(
                ['user_id' => $user->id, 'jalur_id' => (int) $validated['jalur_id'], 'is_active' => true],
                ['tanggal_mulai' => now()->toDateString()]
            );
        }

        AuditLogger::log('admin_create_user', Auth::id(), 'user', $user->id, [
            'username' => $user->username,
            'role_id' => $user->role_id,
            'initial_jalur_id' => $validated['jalur_id'] ?? null,
        ], $request);

        return back()->with('success', "Akun peran tunggal @{$user->username} berhasil dibuat.");
    }

    public function usersUpdate(Request $request, User $user): RedirectResponse
    {
        $validated = $request->validate([
            'name' => ['required', 'string', 'max:100'],
            'username' => ['required', 'alpha_dash', 'min:3', 'max:64', 'unique:users,username,' . $user->id],
            'email' => ['required', 'email', 'max:120', 'unique:users,email,' . $user->id],
            'role_id' => ['required', 'integer', 'exists:roles,id'],
            'password' => ['nullable', 'string', 'min:8'],
            'is_active' => ['required', 'boolean'],
        ]);

        if ($user->id === Auth::id()) {
            if ((int) $validated['role_id'] !== (int) $user->role_id) {
                return back()->with('error', 'Anda tidak dapat mengubah peran akun Anda sendiri.');
            }
            if (!$validated['is_active']) {
                return back()->with('error', 'Anda tidak dapat menonaktifkan akun Anda sendiri.');
            }
        }

        $payload = [
            'name' => $validated['name'],
            'username' => strtolower($validated['username']),
            'email' => strtolower($validated['email']),
            'role_id' => $validated['role_id'],
            'is_active' => (bool) $validated['is_active'],
        ];
        if (!empty($validated['password'])) {
            $payload['password'] = Hash::make($validated['password']);
        }

        $before = $user->only(['name', 'username', 'email', 'role_id', 'is_active']);
        $user->update($payload);

        AuditLogger::log('admin_update_user', Auth::id(), 'user', $user->id, [
            'before' => $before,
            'after' => collect($payload)->except('password')->all(),
            'password_reset' => !empty($validated['password']),
        ], $request);

        return back()->with('success', "Akun @{$user->username} ({$user->name}) berhasil diperbarui.");
    }

    public function usersDestroy(Request $request, User $user): RedirectResponse
    {
        if ($user->id === Auth::id()) {
            return back()->with('error', 'Anda tidak dapat menghapus akun Anda sendiri.');
        }

        $hasHistory = PembacaanMeter::where('cater_id', $user->id)->exists()
            || JejakKoreksi::where('pemohon_id', $user->id)->orWhere('penyetuju_id', $user->id)->exists()
            || VersiTarif::where('diajukan_oleh', $user->id)->orWhere('disetujui_oleh', $user->id)->exists()
            || \App\Models\Pembayaran::where('diterima_oleh', $user->id)->exists();

        if ($hasHistory) {
            return back()->with('error', "Akun @{$user->username} sudah memiliki riwayat transaksi/audit. Nonaktifkan akun alih-alih menghapus permanen.");
        }

        $username = $user->username;
        $id = $user->id;
        $user->penugasanCater()->delete();
        $user->tokens()->delete();
        $user->delete();

        AuditLogger::log('admin_delete_user', Auth::id(), 'user', $id, ['username' => $username], $request);

        return redirect()->route('admin.users.index')
            ->with('success', "Akun @{$username} berhasil dihapus.");
    }

    public function usersToggleActive(Request $request, User $user): RedirectResponse
    {
        if ($user->id === Auth::id()) {
            return back()->with('error', 'Anda tidak dapat menonaktifkan akun Anda sendiri.');
        }

        $user->update(['is_active' => !$user->is_active]);
        AuditLogger::log('admin_toggle_user', Auth::id(), 'user', $user->id, ['is_active' => $user->is_active], $request);

        return back()->with('success', "Status akun @{$user->username} diubah menjadi " . ($user->is_active ? 'Aktif' : 'Nonaktif') . '.');
    }

    // ── Laporan Salah Catat dari Petugas Cater & Notifikasi Admin ──
    public function koreksiIndex(): View
    {
        $laporanList = JejakKoreksi::with([
            'pemohon:id,name,username',
            'penyetuju:id,name,username',
            'pembacaanMeter.pelanggan.golongan.activeTarif',
            'pembacaanMeter.tagihan',
            'pembacaanMeter.fotoMeter',
        ])
            ->where('entitas_tipe', 'pembacaan_meter')
            ->latest('id')
            ->paginate(20);

        return view('admin.koreksi', compact('laporanList'));
    }

    public function koreksiShow(JejakKoreksi $koreksi): View
    {
        $koreksi->load([
            'pemohon:id,name,username',
            'penyetuju:id,name,username',
            'pembacaanMeter.pelanggan.golongan.activeTarif',
            'pembacaanMeter.pelanggan.jalur',
            'pembacaanMeter.tagihan',
            'pembacaanMeter.fotoMeter',
        ]);

        // Tandai notifikasi terkait sebagai sudah dibaca saat dibuka Admin
        Auth::user()?->unreadNotifications()
            ->where('data', 'like', '%"koreksi_id":' . $koreksi->id . '%')
            ->update(['read_at' => now()]);

        return view('admin.koreksi-detail', compact('koreksi'));
    }

    public function koreksiResolve(Request $request, JejakKoreksi $koreksi): RedirectResponse
    {
        if ($koreksi->status !== 'menunggu') {
            return back()->with('error', 'Laporan salah catat ini sudah diproses sebelumnya.');
        }

        $validated = $request->validate([
            'aksi' => ['required', 'in:koreksi,tolak'],
            'stan_kini_baru' => ['required_if:aksi,koreksi', 'nullable', 'integer', 'min:0'],
            'catatan_admin' => ['nullable', 'string', 'max:500'],
        ]);

        $reading = PembacaanMeter::with(['pelanggan.golongan.activeTarif', 'tagihan'])
            ->findOrFail($koreksi->entitas_id);

        if ($validated['aksi'] === 'tolak') {
            $koreksi->update([
                'status' => 'ditolak',
                'penyetuju_id' => Auth::id(),
                'catatan_pimpinan' => $validated['catatan_admin'] ?: 'Laporan ditolak setelah pemeriksaan Admin.',
                'disetujui_pada' => now(),
            ]);
            $reading->update(['status_validasi' => 'tervalidasi']);

            AuditLogger::log('admin_reject_misread', Auth::id(), 'jejak_koreksi', $koreksi->id, [
                'reading_id' => $reading->id,
            ], $request);

            return back()->with('success', 'Laporan salah catat ditandai DITOLAK dan status pembacaan dikembalikan tervalidasi.');
        }

        // Aksi koreksi stan meter + hitung ulang tagihan jika belum dibayar
        $bill = $reading->tagihan;
        if ($bill && $bill->status !== 'belum_bayar') {
            return back()->with('error', 'Tagihan sudah berstatus ' . $bill->status . ', tidak bisa dikoreksi langsung di sini.');
        }

        $newStan = (int) $validated['stan_kini_baru'];
        $newUsage = max(0, $newStan - (int) $reading->stan_lalu);

        DB::transaction(function () use ($koreksi, $reading, $bill, $newStan, $newUsage, $validated) {
            $reading->update([
                'stan_kini' => $newStan,
                'pemakaian_m3' => $newUsage,
                'status_validasi' => 'tervalidasi',
            ]);

            $newTotal = (int) ($bill?->total_tagihan ?? 0);
            if ($bill) {
                $tarif = VersiTarif::find($bill->versi_tarif_id) ?? $reading->pelanggan?->golongan?->activeTarif;
                if ($tarif) {
                    $comp = $this->billingService->calculateComponents($newUsage, $tarif);
                    $bill->update([
                        'pemakaian_m3' => $comp['pemakaian_m3'],
                        'biaya_pemakaian' => $comp['biaya_pemakaian'],
                        'biaya_abodemen' => $comp['biaya_abodemen'],
                        'biaya_tambahan' => $comp['biaya_tambahan'],
                        'subsidi' => $comp['subsidi'],
                        'total_tagihan' => $comp['total_tagihan'],
                    ]);
                    $newTotal = $comp['total_tagihan'];
                }
            }

            $koreksi->update([
                'status' => 'disetujui',
                'penyetuju_id' => Auth::id(),
                'nilai_sesudah' => array_merge($koreksi->nilai_sesudah ?? [], [
                    'stan_kini_final' => $newStan,
                    'pemakaian_m3_final' => $newUsage,
                    'total_tagihan_final' => $newTotal,
                ]),
                'catatan_pimpinan' => $validated['catatan_admin'] ?: 'Dikoreksi oleh Admin Tata Usaha berdasarkan laporan Cater.',
                'disetujui_pada' => now(),
            ]);
        });

        if ($bill) {
            $this->midtransService->invalidatePendingTransactionsForBill(
                $bill->fresh(),
                'Koreksi angka meter disetujui Admin Tata Usaha (nominal tagihan diperbarui)',
                $request
            );
        }

        // Tandai notifikasi terkait sebagai sudah dibaca untuk Admin ini
        Auth::user()?->unreadNotifications()
            ->where('data', 'like', '%"koreksi_id":' . $koreksi->id . '%')
            ->update(['read_at' => now()]);

        AuditLogger::log('admin_approve_misread_correction', Auth::id(), 'jejak_koreksi', $koreksi->id, [
            'reading_id' => $reading->id,
            'stan_kini_baru' => $newStan,
            'pemakaian_m3' => $newUsage,
        ], $request);

        return back()->with('success', "Stan meter {$reading->pelanggan->nomor_id_pelanggan} ({$reading->periode}) berhasil dikoreksi menjadi {$newStan} m³.");
    }

    public function notificationsReadAll(): RedirectResponse
    {
        Auth::user()?->unreadNotifications()->update(['read_at' => now()]);

        return back()->with('success', 'Semua notifikasi ditandai sudah dibaca.');
    }

    // ── Quick Search Global (Ctrl+K) ──
    public function quickSearch(Request $request): JsonResponse
    {
        $q = trim((string) $request->query('q', ''));
        if (mb_strlen($q) < 2) {
            return response()->json(['success' => true, 'data' => ['pelanggan' => [], 'tagihan' => []]]);
        }

        $pelanggan = Pelanggan::with('jalur:id,kode_jalur')
            ->where('nomor_id_pelanggan', 'like', "%{$q}%")
            ->orWhere('nama_lengkap', 'like', "%{$q}%")
            ->limit(8)
            ->get(['id', 'nomor_id_pelanggan', 'nama_lengkap', 'jalur_id', 'status']);

        $tagihan = Tagihan::with('pelanggan:id,nomor_id_pelanggan,nama_lengkap')
            ->where('nomor_tagihan', 'like', "%{$q}%")
            ->limit(5)
            ->get(['id', 'nomor_tagihan', 'pelanggan_id', 'periode', 'total_tagihan', 'status']);

        return response()->json([
            'success' => true,
            'data' => [
                'pelanggan' => $pelanggan,
                'tagihan' => $tagihan,
            ],
        ]);
    }
}
