<?php

use App\Http\Controllers\PortalPelangganController;
use App\Http\Controllers\WaSurveyController;
use Illuminate\Support\Facades\Route;

/*
|--------------------------------------------------------------------------
| KP-SPAMS Tirta Tama — Website Khusus Portal Pelanggan Cek Tagihan
|--------------------------------------------------------------------------
| Seluruh operasional Admin, Bendahara, Pimpinan, dan Cater (termasuk akun
| multi-role) telah dimigrasikan penuh ke Aplikasi Android melalui REST API v1.
*/

// ── Portal Pelanggan Tanpa Login (Privacy-by-Design + Cashless Midtrans) ──
Route::get('/', function () {
    return view('welcome');
})->name('home');

Route::get('/cek-tagihan', [PortalPelangganController::class, 'check'])
    ->middleware('throttle:30,1')
    ->name('portal.check');

Route::get('/bayar-qris', [PortalPelangganController::class, 'payQris'])
    ->middleware('throttle:30,1')
    ->name('portal.pay-qris');

Route::get('/isi-wa', [WaSurveyController::class, 'index'])
    ->middleware('throttle:60,1')
    ->name('portal.isi-wa');

Route::get('/portal/tagihan/{tagihan}/bukti-pdf', [PortalPelangganController::class, 'buktiPdf'])
    ->whereNumber('tagihan')
    ->middleware('throttle:30,1')
    ->name('portal.bukti-pdf');

Route::view('/panduan', 'portal.panduan')->name('portal.panduan');
Route::view('/kontak', 'portal.kontak')->name('portal.kontak');
Route::view('/aplikasi-pengurus', 'portal.mobile-only')->name('portal.mobile-only');

// Rute unduh APK Android Multi-Role Pengurus terbaru (disinkronkan via `app sync-apk`)
Route::get('/downloads/cater-app.apk', function () {
    $path = public_path('downloads/cater-app.apk');
    if (!file_exists($path)) {
        abort(404, 'File APK Pengurus KP-SPAMS belum tersedia di server.');
    }

    return response()->file($path, [
        'Content-Type' => 'application/vnd.android.package-archive',
        'Content-Disposition' => 'attachment; filename="sitirta-kpspams.apk"',
        'Cache-Control' => 'no-cache, must-revalidate',
    ]);
})->name('public.download.apk');

// ── Redirect Rute Web Pengurus Lama -> Halaman Info Aplikasi Android ──
Route::redirect('/login', '/aplikasi-pengurus', 302)->name('login');
Route::any('/admin/{any?}', fn () => redirect()->route('portal.mobile-only'))->where('any', '.*');
Route::any('/bendahara/{any?}', fn () => redirect()->route('portal.mobile-only'))->where('any', '.*');
Route::any('/pimpinan/{any?}', fn () => redirect()->route('portal.mobile-only'))->where('any', '.*');
