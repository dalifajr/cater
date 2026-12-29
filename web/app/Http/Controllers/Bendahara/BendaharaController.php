<?php

namespace App\Http\Controllers\Bendahara;

use App\Http\Controllers\Controller;
use App\Models\Golongan;
use App\Models\Jalur;
use App\Models\JejakKoreksi;
use App\Models\Pelanggan;
use App\Models\PembacaanMeter;
use App\Models\Pembayaran;
use App\Models\PeriodePencatatan;
use App\Models\Role;
use App\Models\SetoranCater;
use App\Models\SetoranCaterAlokasi;
use App\Models\Tagihan;
use App\Models\TransaksiPaymentGateway;
use App\Models\User;
use App\Notifications\SetoranPartialAlertNotification;
use App\Services\AuditLogger;
use App\Services\CaterCashLedgerService;
use App\Services\MidtransService;
use Barryvdh\DomPDF\Facade\Pdf;
use DomainException;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Response;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Notification;
use Illuminate\View\View;
use PhpOffice\PhpSpreadsheet\Spreadsheet;
use PhpOffice\PhpSpreadsheet\Style\Alignment;
use PhpOffice\PhpSpreadsheet\Style\Fill;
use PhpOffice\PhpSpreadsheet\Writer\Xlsx;
use Symfony\Component\HttpFoundation\StreamedResponse;

class BendaharaController extends Controller
{
    public function __construct(
        protected CaterCashLedgerService $ledgerService,
        protected MidtransService $midtransService,
    ) {
    }

    public function dashboard(): View
    {
        $activePeriod = PeriodePencatatan::active();
        $periode = $activePeriod->periode;

        $catersOverview = $this->ledgerService->getAllCatersOverview($periode);
        $tunaiDiPetugas = (int) $catersOverview->sum(fn ($item) => $item['summary']['total_sisa_belum_disetor']);
        $catersWithDebtCount = $catersOverview->filter(fn ($item) => $item['summary']['total_sisa_belum_disetor'] > 0)->count();

        $masukKasMidtrans = (int) Pembayaran::where('kanal_bayar', 'midtrans')
            ->where('status_dana', 'masuk_kas')
            ->whereHas('tagihan', fn ($q) => $q->where('periode', $periode))
            ->sum('nominal_bayar');

        $masukKasTunaiPeriode = (int) SetoranCaterAlokasi::where('periode', $periode)->sum('nominal_dialokasikan')
            + (int) Pembayaran::where('kanal_bayar', 'tunai_bendahara')
                ->where('status_dana', 'masuk_kas')
                ->whereHas('tagihan', fn ($q) => $q->where('periode', $periode))
                ->sum('nominal_bayar');

        $stats = [
            'pelanggan_aktif' => Pelanggan::where('status', 'aktif')->count(),
            'tunai_di_petugas' => $tunaiDiPetugas,
            'caters_pegang_kas' => $catersWithDebtCount,
            'masuk_kas_midtrans' => $masukKasMidtrans,
            'masuk_kas_tunai' => $masukKasTunaiPeriode,
            'total_tunggakan' => (int) Tagihan::where('status', 'belum_bayar')->sum('total_tagihan'),
            'pelanggan_menunggak' => Tagihan::where('status', 'belum_bayar')->distinct('pelanggan_id')->count('pelanggan_id'),
        ];

        return view('bendahara.dashboard', compact('activePeriod', 'periode', 'stats', 'catersOverview'));
    }

    /**
     * Daftar Pelanggan (Read-Only Master) & Terima Pembayaran Bulanan di Kantor Bendahara.
     */
    public function pelangganIndex(Request $request): View
    {
        $activePeriod = PeriodePencatatan::active();
        $periode = trim((string) ($request->query('periode') ?: $activePeriod->periode));
        $search = trim((string) $request->query('q', ''));
        $jalurId = $request->query('jalur_id');
        $golonganId = $request->query('golongan_id');
        $statusBayar = trim((string) $request->query('status_bayar', ''));
        $status = trim((string) $request->query('status', ''));
        $bergabungDari = trim((string) $request->query('bergabung_dari', ''));
        $bergabungSampai = trim((string) $request->query('bergabung_sampai', ''));

        $query = Pelanggan::with([
            'jalur',
            'golongan',
            'latestReading',
            'tagihan' => fn ($q) => $q->where('periode', $periode)->with([
                'pembacaanMeter',
                'pembayaran' => fn ($p) => $p->where('status_dana', '!=', 'dibatalkan'),
            ]),
        ])
            ->withCount(['tagihan as unpaid_bills_count' => fn ($q) => $q->where('status', 'belum_bayar')])
            ->withSum(['tagihan as unpaid_bills_total' => fn ($q) => $q->where('status', 'belum_bayar')], 'total_tagihan');

        if ($search !== '') {
            $query->where(function ($q) use ($search) {
                $q->where('nomor_id_pelanggan', 'like', "%{$search}%")
                    ->orWhere('nama_lengkap', 'like', "%{$search}%")
                    ->orWhere('alamat', 'like', "%{$search}%")
                    ->orWhere('nomor_meter', 'like', "%{$search}%");
            });
        }
        if ($jalurId) {
            $query->where('jalur_id', $jalurId);
        }
        if ($golonganId) {
            $query->where('golongan_id', $golonganId);
        }
        if ($status !== '') {
            $query->where('status', $status);
        }
        if ($bergabungDari !== '' && preg_match('/^\d{4}-\d{2}-\d{2}$/', $bergabungDari)) {
            $query->whereDate('tanggal_bergabung', '>=', $bergabungDari);
        }
        if ($bergabungSampai !== '' && preg_match('/^\d{4}-\d{2}-\d{2}$/', $bergabungSampai)) {
            $query->whereDate('tanggal_bergabung', '<=', $bergabungSampai);
        }

        if ($statusBayar === 'belum_bayar') {
            $query->whereHas('tagihan', fn ($q) => $q->where('periode', $periode)->where('status', 'belum_bayar'));
        } elseif ($statusBayar === 'lunas') {
            $query->whereHas('tagihan', fn ($q) => $q->where('periode', $periode)->where('status', 'lunas'));
        } elseif ($statusBayar === 'di_cater') {
            $query->whereHas('tagihan', fn ($q) => $q->where('periode', $periode)->where('status', 'menunggu_verifikasi_setoran'));
        } elseif ($statusBayar === 'belum_catat') {
            $query->whereDoesntHave('tagihan', fn ($q) => $q->where('periode', $periode));
        } elseif ($statusBayar === 'ada_tunggakan') {
            $query->whereHas('tagihan', fn ($q) => $q->where('status', 'belum_bayar'));
        }

        $pelanggan = $query->orderBy('nomor_id_pelanggan')->paginate(25)->withQueryString();

        $pelangganAktif = Pelanggan::where('status', 'aktif')->count();
        $lunasPeriode = Tagihan::where('periode', $periode)->where('status', 'lunas')->count();
        $diCaterPeriode = Tagihan::where('periode', $periode)->where('status', 'menunggu_verifikasi_setoran')->count();
        $belumBayarQuery = Tagihan::where('periode', $periode)->where('status', 'belum_bayar');
        $belumBayarCount = (clone $belumBayarQuery)->count();
        $belumBayarTotal = (int) (clone $belumBayarQuery)->sum('total_tagihan');
        $tercatatAktif = Tagihan::where('periode', $periode)
            ->whereHas('pelanggan', fn ($q) => $q->where('status', 'aktif'))
            ->distinct('pelanggan_id')
            ->count('pelanggan_id');

        $summary = [
            'pelanggan_aktif' => $pelangganAktif,
            'lunas_periode' => $lunasPeriode,
            'di_cater_periode' => $diCaterPeriode,
            'belum_bayar_count' => $belumBayarCount,
            'belum_bayar_total' => $belumBayarTotal,
            'belum_catat' => max(0, $pelangganAktif - $tercatatAktif),
        ];

        $availablePeriods = PeriodePencatatan::orderByDesc('periode')->pluck('periode');
        if (! $availablePeriods->contains($periode)) {
            $availablePeriods = $availablePeriods->prepend($periode);
        }
        $jalurs = Jalur::orderBy('kode_jalur')->get();
        $golongans = Golongan::orderBy('kode_golongan')->get();

        return view('bendahara.pelanggan', compact(
            'pelanggan',
            'activePeriod',
            'periode',
            'summary',
            'availablePeriods',
            'jalurs',
            'golongans',
            'search',
            'jalurId',
            'golonganId',
            'statusBayar',
            'status',
            'bergabungDari',
            'bergabungSampai'
        ));
    }

    /**
     * Detail Pelanggan (Read-Only) + Terima Pembayaran Bulanan & Cetak Kuitansi PDF.
     */
    public function pelangganShow(Pelanggan $pelanggan): View
    {
        $pelanggan->load([
            'jalur.activePenugasan.cater',
            'golongan.activeTarif',
        ]);

        $activePeriod = PeriodePencatatan::active();

        $unpaidBills = Tagihan::with(['pembacaanMeter.fotoMeter', 'versiTarif'])
            ->where('pelanggan_id', $pelanggan->id)
            ->where('status', 'belum_bayar')
            ->orderBy('periode')
            ->orderBy('id')
            ->get();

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

        $totalTunggakan = (int) $unpaidBills->sum('total_tagihan');
        $jumlahTunggakan = $unpaidBills->count();

        $latestPhotoReading = PembacaanMeter::with(['fotoMeter', 'cater:id,name', 'tagihan.versiTarif', 'tagihan.pembayaran'])
            ->where('pelanggan_id', $pelanggan->id)
            ->whereHas('fotoMeter')
            ->latest('id')
            ->first();

        $usageChart = $pelanggan->usageChartData(12);

        return view('bendahara.pelanggan-detail', compact(
            'pelanggan',
            'activePeriod',
            'unpaidBills',
            'riwayat',
            'currentReading',
            'totalTunggakan',
            'jumlahTunggakan',
            'latestPhotoReading',
            'usageChart'
        ));
    }

    public function setoranIndex(Request $request): View
    {
        $activePeriod = PeriodePencatatan::active();
        $periode = $activePeriod->periode;
        $catersOverview = $this->ledgerService->getAllCatersOverview($periode);

        $requestedCaterId = (int) $request->query('cater', 0);
        $selectedEntry = $requestedCaterId > 0
            ? $catersOverview->first(fn ($item) => $item['cater']->id === $requestedCaterId)
            : ($catersOverview->first(fn ($item) => $item['summary']['total_sisa_belum_disetor'] > 0) ?? $catersOverview->first());

        $selectedCater = $selectedEntry['cater'] ?? null;
        $summary = $selectedEntry['summary'] ?? null;

        $riwayatSetoran = $selectedCater
            ? SetoranCater::with(['bendahara:id,name', 'alokasi'])
                ->where('cater_id', $selectedCater->id)
                ->latest('tanggal_serah_terima')
                ->latest('id')
                ->limit(25)
                ->get()
            : collect();

        $pendingPaymentErrors = JejakKoreksi::with(['pemohon:id,name,username'])
            ->where('entitas_tipe', 'pembayaran')
            ->where('status', 'menunggu')
            ->when($selectedCater, fn ($q) => $q->where('pemohon_id', $selectedCater->id))
            ->latest('id')
            ->get();

        return view('bendahara.setoran', compact(
            'activePeriod',
            'periode',
            'catersOverview',
            'selectedCater',
            'summary',
            'riwayatSetoran',
            'pendingPaymentErrors'
        ));
    }

    public function setoranVerify(Request $request, User $cater): RedirectResponse
    {
        $validated = $request->validate([
            'nominal_fisik' => ['required', 'integer', 'min:1'],
            'catatan' => ['nullable', 'string', 'max:500'],
        ]);

        $activePeriode = PeriodePencatatan::active()->periode;
        $summaryBefore = $this->ledgerService->getCaterSummary($cater->id, $activePeriode);
        $nominalFisik = (int) $validated['nominal_fisik'];
        $catatan = trim((string) ($validated['catatan'] ?? ''));

        // Wajib isi catatan bila masih menyisakan kurang setor / parsial
        if ($nominalFisik < (int) $summaryBefore['total_sisa_belum_disetor'] && $catatan === '') {
            return back()
                ->withInput()
                ->with('error', 'Setoran sebagian / kurang setor wajib menyertakan catatan keterangan (misalnya alasan sisa kas belum disetor atau jadwal pelunasan).');
        }

        try {
            $setoran = $this->ledgerService->recordDeposit(
                cater: $cater,
                bendahara: Auth::user(),
                nominalFisik: $nominalFisik,
                catatan: $catatan !== '' ? $catatan : 'Verifikasi setoran tunai lapangan cocok.',
                request: $request,
                activePeriode: $activePeriode,
            );
        } catch (DomainException $e) {
            return back()->withInput()->with('error', $e->getMessage());
        }

        $msg = sprintf(
            'Setoran %s sebesar Rp %s dari %s berhasil dicatat (Sisa kewajiban: Rp %s).',
            $setoran->kode_setoran,
            number_format($setoran->total_nominal_fisik, 0, ',', '.'),
            $cater->name,
            number_format($setoran->sisa_sesudah_setor, 0, ',', '.')
        );

        return redirect()->route('bendahara.setoran.index', ['cater' => $cater->id])
            ->with('success', $msg);
    }

    /**
     * Halaman rincian klik-per-bulan di Panel Bendahara:
     * Menampilkan siapa saja pelanggan yang Sudah Bayar ke Cater, Belum Bayar, dan Lunas Kanal Lain.
     */
    public function setoranPeriodeDetail(User $cater, string $periode): View
    {
        $breakdown = $this->ledgerService->getPeriodCustomerBreakdown($cater->id, $periode);
        return view('bendahara.setoran-periode-detail', $breakdown);
    }

    /**
     * Pengajuan pembatalan/koreksi setoran oleh Bendahara bila terjadi salah ketik nominal.
     * Bendahara tidak dapat menghapus setoran sendiri (anti-kolusi) -> menunggu persetujuan Pimpinan (Ketua).
     */
    public function setoranReportError(Request $request, SetoranCater $setoran): RedirectResponse
    {
        if ($setoran->status === 'dibatalkan') {
            return back()->with('error', 'Setoran ini sudah berstatus dibatalkan.');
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
            return back()->with('error', 'Pengajuan koreksi untuk setoran ini sudah dikirim dan sedang menunggu persetujuan Pimpinan.');
        }

        $koreksi = JejakKoreksi::create([
            'entitas_tipe' => 'setoran_cater',
            'entitas_id' => $setoran->id,
            'pemohon_id' => Auth::id(),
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

        AuditLogger::log('bendahara_request_setoran_void', Auth::id(), 'jejak_koreksi', $koreksi->id, [
            'setoran_id' => $setoran->id,
            'kode_setoran' => $setoran->kode_setoran,
            'nominal_tercatat' => (int) $setoran->total_nominal_fisik,
            'nominal_benar_usulan' => $validated['nominal_benar'] ?? null,
        ], $request);

        return back()->with('success', "Pengajuan pembatalan/koreksi setoran {$setoran->kode_setoran} telah dikirim ke Pimpinan (Ketua) untuk persetujuan audit.");
    }

    public function resolvePaymentError(Request $request, JejakKoreksi $koreksi): RedirectResponse
    {
        if ($koreksi->entitas_tipe !== 'pembayaran' || $koreksi->status !== 'menunggu') {
            return back()->with('error', 'Laporan salah input bayar ini sudah diproses sebelumnya.');
        }

        $validated = $request->validate([
            'aksi' => ['required', 'in:setujui,tolak'],
            'catatan_bendahara' => ['nullable', 'string', 'max:500'],
        ]);

        $pembayaran = Pembayaran::with('tagihan')->findOrFail($koreksi->entitas_id);

        if ($validated['aksi'] === 'setujui' && $pembayaran->status_dana !== 'diterima_petugas') {
            return back()->with('error', 'Pembayaran sudah masuk kas / dibatalkan sehingga tidak dapat direkomendasikan pembatalan di sini.');
        }

        // Sesuai Tabel 3.2 Proposal v62: Bendahara hanya memverifikasi & meneruskan rekomendasi;
        // pembatalan pembayaran wajib mendapat persetujuan final Pimpinan (Ketua) berjejak audit.
        $nilaiSesudah = is_array($koreksi->nilai_sesudah) ? $koreksi->nilai_sesudah : [];
        $nilaiSesudah['rekomendasi_bendahara'] = $validated['aksi'];
        $nilaiSesudah['catatan_bendahara'] = trim((string) ($validated['catatan_bendahara'] ?? ''))
            ?: ($validated['aksi'] === 'setujui'
                ? 'Diverifikasi Bendahara: direkomendasikan pembatalan pembayaran salah input Cater.'
                : 'Diverifikasi Bendahara: direkomendasikan penolakan pembatalan pembayaran.');
        $nilaiSesudah['diverifikasi_bendahara_oleh'] = Auth::user()?->name ?? 'Bendahara';
        $nilaiSesudah['diverifikasi_bendahara_pada'] = now()->toIso8601String();

        $koreksi->update([
            'nilai_sesudah' => $nilaiSesudah,
        ]);

        Auth::user()?->unreadNotifications()
            ->where('data', 'like', '%"koreksi_id":' . $koreksi->id . '%')
            ->update(['read_at' => now()]);

        AuditLogger::log('bendahara_forward_payment_cancel_to_pimpinan', Auth::id(), 'jejak_koreksi', $koreksi->id, [
            'pembayaran_id' => $pembayaran->id,
            'nomor_bukti' => $pembayaran->nomor_bukti,
            'rekomendasi_bendahara' => $validated['aksi'],
        ], $request);

        return back()->with(
            'success',
            "Verifikasi Bendahara untuk {$pembayaran->nomor_bukti} telah dicatat dan diteruskan ke Pimpinan (Ketua) untuk persetujuan final."
        );
    }

    public function tunggakanIndex(Request $request): View
    {
        $search = trim((string) $request->query('q', ''));
        $jalurId = $request->query('jalur_id');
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

        $tagihanList = $query->orderBy('periode')->orderBy('id')->paginate(25)->withQueryString();

        $totalTunggakan = (int) Tagihan::where('status', 'belum_bayar')->sum('total_tagihan');
        $pelangganMenunggak = Tagihan::where('status', 'belum_bayar')->distinct('pelanggan_id')->count('pelanggan_id');
        $tunggakanLebih2 = DB::table('tagihan')
            ->select('pelanggan_id')
            ->where('status', 'belum_bayar')
            ->groupBy('pelanggan_id')
            ->havingRaw('COUNT(id) >= 2')
            ->get()
            ->count();

        $jalurs = Jalur::orderBy('kode_jalur')->get();
        $periodes = Tagihan::where('status', 'belum_bayar')->distinct()->orderByDesc('periode')->pluck('periode');

        return view('bendahara.tunggakan', compact(
            'tagihanList',
            'totalTunggakan',
            'pelangganMenunggak',
            'tunggakanLebih2',
            'jalurs',
            'periodes',
            'search',
            'jalurId',
            'periodeFilter'
        ));
    }

    /**
     * Pembayaran tunai langsung di kantor Bendahara -> otomatis LUNAS & MASUK KAS.
     */
    public function payDirectCash(Request $request, Tagihan $tagihan): RedirectResponse
    {
        $validated = $request->validate([
            'tanggal_bayar' => ['nullable', 'date'],
            'catatan' => ['nullable', 'string', 'max:300'],
        ]);

        $result = DB::transaction(function () use ($tagihan, $validated) {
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
                'tanggal_bayar' => ! empty($validated['tanggal_bayar']) ? $validated['tanggal_bayar'] : now(),
                'diterima_oleh' => Auth::id(),
                'status_dana' => 'masuk_kas',
                'is_locked' => true,
            ]);

            $locked->update(['status' => 'lunas']);

            return ['pembayaran' => $pay, 'tagihan' => $locked];
        });

        if (isset($result['error'])) {
            return back()->with('error', $result['error']);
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

        AuditLogger::log('bendahara_direct_cash_payment', Auth::id(), 'pembayaran', $pay->id, [
            'nomor_bukti' => $pay->nomor_bukti,
            'pelanggan' => $locked->pelanggan->nomor_id_pelanggan,
            'periode' => $locked->periode,
            'nominal_bayar' => (int) $pay->nominal_bayar,
            'catatan' => $validated['catatan'] ?? null,
        ], $request);

        return back()
            ->with('success', "Pembayaran tunai langsung {$locked->pelanggan->nomor_id_pelanggan} ({$locked->periode}) sebesar Rp " . number_format($pay->nominal_bayar, 0, ',', '.') . ' berhasil dicatat LUNAS & MASUK KAS.')
            ->with('receipt_pdf_url', route('bendahara.tagihan.pdf', $locked));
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

    public function rekapIndex(Request $request): View
    {
        $activePeriod = PeriodePencatatan::active();
        $periode = (string) ($request->query('periode') ?: $activePeriod->periode);
        $data = $this->buildRekapData($periode);
        $availablePeriods = PeriodePencatatan::orderByDesc('periode')->pluck('periode');

        return view('bendahara.rekap', $data + ['availablePeriods' => $availablePeriods]);
    }

    public function exportRekapPdf(Request $request): Response
    {
        $periode = (string) ($request->query('periode') ?: PeriodePencatatan::active()->periode);
        $data = $this->buildRekapData($periode);

        $pdf = Pdf::loadView('pdf.rekap-bulanan', $data)->setPaper('a4', 'landscape');
        return $pdf->download("rekap-keuangan-kpspams-{$periode}.pdf");
    }

    public function exportRekapExcel(Request $request): StreamedResponse
    {
        $periode = (string) ($request->query('periode') ?: PeriodePencatatan::active()->periode);
        $data = $this->buildRekapData($periode);

        $spreadsheet = new Spreadsheet();
        $sheet = $spreadsheet->getActiveSheet();
        $sheet->setTitle('Rekap ' . $periode);

        $sheet->setCellValue('A1', 'KP-SPAMS TIRTA TAMA — DESA TANJUNG MAKMUR');
        $sheet->setCellValue('A2', 'REKAPITULASI PENERIMAAN & PIUTANG AIR BERSIH PERIODE ' . $periode);
        $sheet->mergeCells('A1:I1');
        $sheet->mergeCells('A2:I2');
        $sheet->getStyle('A1')->getFont()->setBold(true)->setSize(13);
        $sheet->getStyle('A2')->getFont()->setBold(true)->setSize(10);

        $headers = [
            'No',
            'Jalur Operasional',
            'Petugas Cater',
            'Pelanggan Aktif',
            'Tercatat',
            'Total Tagihan Terbit (Rp)',
            'Tunai Masuk Kas (Rp)',
            'Cashless Masuk Kas (Rp)',
            'Sisa Piutang / Tunggakan (Rp)',
        ];
        $sheet->fromArray($headers, null, 'A4');
        $sheet->getStyle('A4:I4')->getFont()->setBold(true)->getColor()->setARGB('FFFFFFFF');
        $sheet->getStyle('A4:I4')->getFill()->setFillType(Fill::FILL_SOLID)->getStartColor()->setARGB('FF2563EB');
        $sheet->getStyle('A4:I4')->getAlignment()->setHorizontal(Alignment::HORIZONTAL_CENTER);

        $rowNum = 5;
        foreach ($data['perJalur'] as $idx => $j) {
            $sheet->fromArray([
                $idx + 1,
                'Jalur ' . $j['kode_jalur'] . ' — ' . $j['nama_jalur'],
                $j['cater_nama'],
                $j['pelanggan_aktif'],
                $j['tercatat'],
                $j['total_tagihan'],
                $j['tunai_masuk_kas'],
                $j['midtrans_masuk_kas'],
                $j['sisa_piutang'],
            ], null, 'A' . $rowNum);
            $rowNum++;
        }

        $sheet->fromArray([
            '',
            'TOTAL KESELURUHAN',
            '',
            $data['totals']['pelanggan_aktif'],
            $data['totals']['tercatat'],
            $data['totals']['total_tagihan'],
            $data['totals']['tunai_masuk_kas'],
            $data['totals']['midtrans_masuk_kas'],
            $data['totals']['sisa_piutang'],
        ], null, 'A' . $rowNum);
        $sheet->getStyle("A{$rowNum}:I{$rowNum}")->getFont()->setBold(true);
        $sheet->getStyle("F5:I{$rowNum}")->getNumberFormat()->setFormatCode('#,##0');

        foreach (range('A', 'I') as $col) {
            $sheet->getColumnDimension($col)->setAutoSize(true);
        }

        $filename = "rekap-keuangan-kpspams-{$periode}.xlsx";

        return response()->streamDownload(function () use ($spreadsheet) {
            $writer = new Xlsx($spreadsheet);
            $writer->save('php://output');
        }, $filename, [
            'Content-Type' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        ]);
    }

    public function midtransIndex(Request $request): View
    {
        $statusFilter = trim((string) $request->query('status', ''));
        $search = trim((string) $request->query('q', ''));

        $query = DB::table('transaksi_payment_gateway')
            ->join('tagihan', 'tagihan.id', '=', 'transaksi_payment_gateway.tagihan_id')
            ->join('pelanggan', 'pelanggan.id', '=', 'tagihan.pelanggan_id')
            ->select(
                'transaksi_payment_gateway.*',
                'tagihan.periode',
                'tagihan.nomor_tagihan',
                'pelanggan.nomor_id_pelanggan',
                'pelanggan.nama_lengkap'
            );

        // Prinsip Non-Deletion (Proposal Bab 3.7.3): order belum bayar yang beralih ke tunai
        // tetap disimpan dengan status 'cancel' + penanda superseded_by_cash, dan disembunyikan dari filter default agar rapi.
        $excludeSuperseded = function ($q): void {
            $q->where(function ($sub) {
                $sub->whereNull('transaksi_payment_gateway.raw_webhook_payload')
                    ->orWhere('transaksi_payment_gateway.raw_webhook_payload', 'not like', '%"superseded_by_cash":true%');
            });
        };

        if ($statusFilter === 'paid') {
            $query->whereIn('transaksi_payment_gateway.transaction_status', ['settlement', 'capture']);
        } elseif ($statusFilter === 'pending') {
            $query->where('transaksi_payment_gateway.transaction_status', 'pending');
        } elseif ($statusFilter === 'expired') {
            $query->whereIn('transaksi_payment_gateway.transaction_status', ['expire', 'cancel', 'deny', 'failure']);
            $excludeSuperseded($query);
        } elseif ($statusFilter === 'superseded') {
            $query->where('transaksi_payment_gateway.transaction_status', 'cancel')
                ->where('transaksi_payment_gateway.raw_webhook_payload', 'like', '%"superseded_by_cash":true%');
        } elseif ($statusFilter === 'all_archive') {
            // Tampilkan seluruh riwayat termasuk arsip beralih tunai
        } else {
            $excludeSuperseded($query);
        }

        if ($search !== '') {
            $query->where(function ($q) use ($search) {
                $q->where('transaksi_payment_gateway.order_id', 'like', "%{$search}%")
                    ->orWhere('pelanggan.nomor_id_pelanggan', 'like', "%{$search}%")
                    ->orWhere('pelanggan.nama_lengkap', 'like', "%{$search}%");
            });
        }

        $rows = $query->orderByDesc('transaksi_payment_gateway.id')->limit(60)->get();

        $paidTotal = (int) DB::table('transaksi_payment_gateway')
            ->whereIn('transaction_status', ['settlement', 'capture'])
            ->sum('gross_amount');
        $pendingCount = (int) DB::table('transaksi_payment_gateway')
            ->where('transaction_status', 'pending')
            ->count();
        $expiredCount = (int) DB::table('transaksi_payment_gateway')
            ->whereIn('transaction_status', ['expire', 'cancel', 'deny', 'failure'])
            ->where(function ($sub) {
                $sub->whereNull('raw_webhook_payload')
                    ->orWhere('raw_webhook_payload', 'not like', '%"superseded_by_cash":true%');
            })
            ->count();

        $midtransConfigured = $this->midtransService->isConfigured();
        $midtransIsProduction = $this->midtransService->isProduction();

        return view('bendahara.midtrans', compact(
            'rows',
            'paidTotal',
            'pendingCount',
            'expiredCount',
            'statusFilter',
            'search',
            'midtransConfigured',
            'midtransIsProduction',
        ));
    }

    public function midtransSync(Request $request, TransaksiPaymentGateway $transaksi): RedirectResponse
    {
        $res = $this->midtransService->syncTransactionStatus($transaksi, $request);
        if (! $res['ok']) {
            return back()->with('error', $res['message']);
        }
        return back()->with('success', "Sinkronisasi {$transaksi->order_id}: {$res['message']}");
    }

    public function notificationsReadAll(): RedirectResponse
    {
        Auth::user()?->unreadNotifications()->update(['read_at' => now()]);
        return back()->with('success', 'Semua notifikasi Bendahara ditandai sudah dibaca.');
    }

    protected function buildRekapData(string $periode): array
    {
        $jalurs = Jalur::with(['activePenugasan.cater'])
            ->withCount(['pelanggan as aktif_count' => fn ($q) => $q->where('status', 'aktif')])
            ->orderBy('kode_jalur')
            ->get();

        $perJalur = [];
        $totals = [
            'pelanggan_aktif' => 0,
            'tercatat' => 0,
            'total_tagihan' => 0,
            'tunai_masuk_kas' => 0,
            'tunai_di_cater' => 0,
            'midtrans_masuk_kas' => 0,
            'sisa_piutang' => 0,
        ];

        foreach ($jalurs as $j) {
            $tercatat = PembacaanMeter::where('periode', $periode)
                ->whereHas('pelanggan', fn ($q) => $q->where('jalur_id', $j->id))
                ->count();

            $totalTagihan = (int) Tagihan::where('periode', $periode)
                ->whereHas('pelanggan', fn ($q) => $q->where('jalur_id', $j->id))
                ->sum('total_tagihan');

            $sisaPiutang = (int) Tagihan::where('periode', $periode)
                ->where('status', 'belum_bayar')
                ->whereHas('pelanggan', fn ($q) => $q->where('jalur_id', $j->id))
                ->sum('total_tagihan');

            $tunaiBendahara = (int) Pembayaran::where('kanal_bayar', 'tunai_bendahara')
                ->where('status_dana', 'masuk_kas')
                ->whereHas('tagihan', fn ($q) => $q->where('periode', $periode)->whereHas('pelanggan', fn ($p) => $p->where('jalur_id', $j->id)))
                ->sum('nominal_bayar');

            $tunaiCaterLunas = (int) Pembayaran::where('kanal_bayar', 'tunai_cater')
                ->where('status_dana', 'masuk_kas')
                ->whereHas('tagihan', fn ($q) => $q->where('periode', $periode)->whereHas('pelanggan', fn ($p) => $p->where('jalur_id', $j->id)))
                ->sum('nominal_bayar');

            $tunaiDiCater = (int) Pembayaran::where('kanal_bayar', 'tunai_cater')
                ->where('status_dana', 'diterima_petugas')
                ->whereHas('tagihan', fn ($q) => $q->where('periode', $periode)->whereHas('pelanggan', fn ($p) => $p->where('jalur_id', $j->id)))
                ->sum('nominal_bayar');

            $midtrans = (int) Pembayaran::where('kanal_bayar', 'midtrans')
                ->where('status_dana', 'masuk_kas')
                ->whereHas('tagihan', fn ($q) => $q->where('periode', $periode)->whereHas('pelanggan', fn ($p) => $p->where('jalur_id', $j->id)))
                ->sum('nominal_bayar');

            $tunaiMasuk = $tunaiBendahara + $tunaiCaterLunas;

            $perJalur[] = [
                'kode_jalur' => $j->kode_jalur,
                'nama_jalur' => $j->nama_jalur,
                'cater_nama' => $j->activePenugasan->first()?->cater?->name ?? '-',
                'pelanggan_aktif' => (int) $j->aktif_count,
                'tercatat' => $tercatat,
                'total_tagihan' => $totalTagihan,
                'tunai_masuk_kas' => $tunaiMasuk,
                'tunai_di_cater' => $tunaiDiCater,
                'midtrans_masuk_kas' => $midtrans,
                'sisa_piutang' => $sisaPiutang,
            ];

            $totals['pelanggan_aktif'] += (int) $j->aktif_count;
            $totals['tercatat'] += $tercatat;
            $totals['total_tagihan'] += $totalTagihan;
            $totals['tunai_masuk_kas'] += $tunaiMasuk;
            $totals['tunai_di_cater'] += $tunaiDiCater;
            $totals['midtrans_masuk_kas'] += $midtrans;
            $totals['sisa_piutang'] += $sisaPiutang;
        }

        // Total setoran alokasi FIFO aktual yang masuk untuk periode ini (termasuk cicilan parsial!)
        $alokasiSetoranPeriode = (int) SetoranCaterAlokasi::where('periode', $periode)->sum('nominal_dialokasikan');
        $tunaiBendaharaTotal = (int) Pembayaran::where('kanal_bayar', 'tunai_bendahara')
            ->where('status_dana', 'masuk_kas')
            ->whereHas('tagihan', fn ($q) => $q->where('periode', $periode))
            ->sum('nominal_bayar');

        $totals['tunai_riil_cash_basis'] = $alokasiSetoranPeriode + $tunaiBendaharaTotal;

        return compact('periode', 'perJalur', 'totals');
    }
}
