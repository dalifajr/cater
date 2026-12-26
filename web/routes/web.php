<?php

use Illuminate\Support\Facades\Route;

Route::get('/', function () {
    return view('welcome');
})->name('home');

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
