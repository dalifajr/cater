<?php

use App\Http\Controllers\Admin\AdminDashboardController;
use App\Http\Controllers\Admin\SystemHealthController;
use App\Http\Controllers\Bendahara\BendaharaController;
use App\Http\Controllers\Pimpinan\PimpinanController;
use App\Http\Controllers\PortalPelangganController;
use App\Http\Controllers\WebAuthController;
use Illuminate\Support\Facades\Route;

// ── Publik & Portal Pelanggan Tanpa Login ──
Route::get('/', function () {
    return view('welcome');
})->name('home');
Route::get('/cek-tagihan', [PortalPelangganController::class, 'check'])
    ->middleware('throttle:30,1')
    ->name('portal.check');
Route::get('/portal/tagihan/{tagihan}/bukti-pdf', [PortalPelangganController::class, 'buktiPdf'])
    ->whereNumber('tagihan')
    ->middleware('throttle:30,1')
    ->name('portal.bukti-pdf');
Route::view('/panduan', 'portal.panduan')->name('portal.panduan');
Route::view('/kontak', 'portal.kontak')->name('portal.kontak');

// Rute unduh APK Android Cater terbaru (disinkronkan via `app sync-apk`)
Route::get('/downloads/cater-app.apk', function () {
    $path = public_path('downloads/cater-app.apk');
    if (!file_exists($path)) {
        abort(404, 'File APK Cater belum tersedia di server.');
    }

    return response()->file($path, [
        'Content-Type' => 'application/vnd.android.package-archive',
        'Content-Disposition' => 'attachment; filename="cater-kpspams-tirta-tama.apk"',
        'Cache-Control' => 'no-cache, must-revalidate',
    ]);
})->name('public.download.apk');

// ── Autentikasi Web Internal (Admin, Bendahara, Pimpinan) ──
Route::get('/login', [WebAuthController::class, 'showLogin'])->name('login');
Route::post('/login', [WebAuthController::class, 'login'])->middleware('throttle:10,1')->name('login.post');
Route::post('/logout', [WebAuthController::class, 'logout'])->middleware('auth')->name('logout');

// ── Panel Web Internal AJAX (Session Auth + Peran Tunggal) ──
Route::prefix('api/v1/panel')->middleware(['auth'])->group(function () {
    Route::get('/quick-search', [AdminDashboardController::class, 'quickSearch'])
        ->middleware('role:admin,bendahara,pimpinan')
        ->name('panel.quick-search');

    Route::get('/pelanggan/next-number', [AdminDashboardController::class, 'nextCustomerNumber'])
        ->middleware('role:admin')
        ->name('panel.pelanggan.next-number');
});

// ── Workspace Admin (Unit Tata Usaha — Peran Tunggal) ──
Route::prefix('admin')
    ->name('admin.')
    ->middleware(['auth', 'role:admin'])
    ->group(function () {
        Route::get('/', [AdminDashboardController::class, 'dashboard'])->name('dashboard');

        Route::get('/periode', [AdminDashboardController::class, 'periodeIndex'])->name('periode.index');
        Route::post('/periode', [AdminDashboardController::class, 'periodeStore'])->name('periode.store');
        Route::post('/periode/{periode}/activate', [AdminDashboardController::class, 'periodeActivate'])->name('periode.activate');
        Route::post('/periode/{periode}/toggle', [AdminDashboardController::class, 'periodeToggleStatus'])->name('periode.toggle');
        Route::delete('/periode/{periode}', [AdminDashboardController::class, 'periodeDestroy'])->name('periode.destroy');

        Route::get('/koreksi', [AdminDashboardController::class, 'koreksiIndex'])->name('koreksi.index');
        Route::get('/koreksi/{koreksi}', [AdminDashboardController::class, 'koreksiShow'])->name('koreksi.show');
        Route::post('/koreksi/{koreksi}/resolve', [AdminDashboardController::class, 'koreksiResolve'])->name('koreksi.resolve');
        Route::post('/notifications/read-all', [AdminDashboardController::class, 'notificationsReadAll'])->name('notifications.read-all');

        Route::get('/pelanggan', [AdminDashboardController::class, 'pelangganIndex'])->name('pelanggan.index');
        Route::post('/pelanggan', [AdminDashboardController::class, 'pelangganStore'])->name('pelanggan.store');
        Route::get('/pelanggan/{pelanggan}', [AdminDashboardController::class, 'pelangganShow'])->name('pelanggan.show');
        Route::put('/pelanggan/{pelanggan}', [AdminDashboardController::class, 'pelangganUpdate'])->name('pelanggan.update');
        Route::delete('/pelanggan/{pelanggan}', [AdminDashboardController::class, 'pelangganDestroy'])->name('pelanggan.destroy');
        Route::get('/tagihan/{tagihan}/bukti-pdf', [AdminDashboardController::class, 'tagihanBuktiPdf'])->name('tagihan.pdf');

        Route::get('/tarif', [AdminDashboardController::class, 'tarifIndex'])->name('tarif.index');
        Route::post('/tarif/propose', [AdminDashboardController::class, 'tarifPropose'])->name('tarif.propose');
        Route::put('/tarif/{versiTarif}', [AdminDashboardController::class, 'tarifUpdate'])->name('tarif.update');
        Route::delete('/tarif/{versiTarif}', [AdminDashboardController::class, 'tarifDestroy'])->name('tarif.destroy');

        Route::get('/jalur', [AdminDashboardController::class, 'jalurIndex'])->name('jalur.index');
        Route::post('/jalur', [AdminDashboardController::class, 'jalurStore'])->name('jalur.store');
        Route::put('/jalur/{jalur}', [AdminDashboardController::class, 'jalurUpdate'])->name('jalur.update');
        Route::delete('/jalur/{jalur}', [AdminDashboardController::class, 'jalurDestroy'])->name('jalur.destroy');
        Route::post('/jalur/{jalur}/assign', [AdminDashboardController::class, 'jalurAssignCater'])->name('jalur.assign');

        Route::get('/users', [AdminDashboardController::class, 'usersIndex'])->name('users.index');
        Route::post('/users', [AdminDashboardController::class, 'usersStore'])->name('users.store');
        Route::put('/users/{user}', [AdminDashboardController::class, 'usersUpdate'])->name('users.update');
        Route::delete('/users/{user}', [AdminDashboardController::class, 'usersDestroy'])->name('users.destroy');
        Route::post('/users/{user}/toggle', [AdminDashboardController::class, 'usersToggleActive'])->name('users.toggle');

        // System Health & Backup Database VPS (Iterasi 3)
        Route::get('/sistem', [SystemHealthController::class, 'index'])->name('sistem.index');
        Route::post('/sistem/backup', [SystemHealthController::class, 'createBackup'])->name('sistem.backup');
        Route::get('/sistem/backup/{filename}/download', [SystemHealthController::class, 'downloadBackup'])->name('sistem.backup.download');
        Route::delete('/sistem/backup/{filename}', [SystemHealthController::class, 'deleteBackup'])->name('sistem.backup.delete');
        Route::post('/sistem/clear-cache', [SystemHealthController::class, 'clearCache'])->name('sistem.clear-cache');
    });

// ── Workspace Bendahara (Peran Tunggal — Lengkap Iterasi 2 + Pelanggan & Bayar Bulanan) ──
Route::prefix('bendahara')
    ->name('bendahara.')
    ->middleware(['auth', 'role:bendahara'])
    ->group(function () {
        Route::get('/', [BendaharaController::class, 'dashboard'])->name('dashboard');
        Route::post('/notifications/read-all', [BendaharaController::class, 'notificationsReadAll'])->name('notifications.read-all');

        Route::get('/pelanggan', [BendaharaController::class, 'pelangganIndex'])->name('pelanggan.index');
        Route::get('/pelanggan/{pelanggan}', [BendaharaController::class, 'pelangganShow'])->name('pelanggan.show');

        Route::get('/setoran', [BendaharaController::class, 'setoranIndex'])->name('setoran.index');
        Route::post('/setoran/{cater}/verify', [BendaharaController::class, 'setoranVerify'])->name('setoran.verify');
        Route::post('/setoran/{setoran}/report-error', [BendaharaController::class, 'setoranReportError'])->name('setoran.report-error');
        Route::get('/setoran/{cater}/periode/{periode}', [BendaharaController::class, 'setoranPeriodeDetail'])
            ->where('periode', '\d{4}-\d{2}')
            ->name('setoran.periode');
        Route::post('/koreksi-bayar/{koreksi}/resolve', [BendaharaController::class, 'resolvePaymentError'])
            ->name('koreksi-bayar.resolve');

        Route::get('/tunggakan', [BendaharaController::class, 'tunggakanIndex'])->name('tunggakan.index');
        Route::post('/tunggakan/{tagihan}/pay', [BendaharaController::class, 'payDirectCash'])->name('tunggakan.pay');
        Route::get('/tagihan/{tagihan}/bukti-pdf', [BendaharaController::class, 'tagihanBuktiPdf'])->name('tagihan.pdf');

        Route::get('/rekap', [BendaharaController::class, 'rekapIndex'])->name('rekap.index');
        Route::get('/rekap/export/pdf', [BendaharaController::class, 'exportRekapPdf'])->name('rekap.export.pdf');
        Route::get('/rekap/export/excel', [BendaharaController::class, 'exportRekapExcel'])->name('rekap.export.excel');

        Route::get('/midtrans', [BendaharaController::class, 'midtransIndex'])->name('midtrans.index');
        Route::post('/midtrans/{transaksi}/sync', [BendaharaController::class, 'midtransSync'])
            ->whereNumber('transaksi')
            ->name('midtrans.sync');
    });

// ── Workspace Pimpinan / Ketua (Peran Tunggal — Lengkap Iterasi 3) ──
Route::prefix('pimpinan')
    ->name('pimpinan.')
    ->middleware(['auth', 'role:pimpinan'])
    ->group(function () {
        Route::get('/', [PimpinanController::class, 'dashboard'])->name('dashboard');
        Route::get('/api/customer-growth', [PimpinanController::class, 'customerGrowthApi'])->name('api.customer-growth');
        Route::post('/notifications/read-all', [PimpinanController::class, 'notificationsReadAll'])->name('notifications.read-all');

        Route::get('/tarif', [PimpinanController::class, 'tarifIndex'])->name('tarif.index');
        Route::post('/tarif/{versiTarif}/decide', [PimpinanController::class, 'tarifDecide'])
            ->whereNumber('versiTarif')
            ->name('tarif.decide');

        Route::get('/audit', [PimpinanController::class, 'auditIndex'])->name('audit.index');
        Route::post('/koreksi/{koreksi}/resolve', [PimpinanController::class, 'resolveKoreksi'])
            ->whereNumber('koreksi')
            ->name('koreksi.resolve');

        Route::get('/laporan', [PimpinanController::class, 'laporanIndex'])->name('laporan.index');
        Route::get('/laporan/export/pdf', [PimpinanController::class, 'exportLaporanPdf'])->name('laporan.export.pdf');
        Route::get('/laporan/export/excel', [PimpinanController::class, 'exportLaporanExcel'])->name('laporan.export.excel');
    });
