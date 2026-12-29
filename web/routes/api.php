<?php

use App\Http\Controllers\Api\CaterAuthController;
use App\Http\Controllers\Api\CaterOperationController;
use App\Http\Controllers\Api\HealthController;
use App\Http\Controllers\Api\MediaController;
use App\Http\Controllers\Api\PublicPortalApiController;
use Illuminate\Support\Facades\Route;

/*
|--------------------------------------------------------------------------
| KP-SPAMS Tirta Tama — REST API v1
|--------------------------------------------------------------------------
*/
Route::prefix('v1')->group(function () {
    // A. System & Health Check
    Route::get('/health', [HealthController::class, 'index'])
        ->middleware('throttle:60,1')
        ->name('api.v1.health');

    // Media Foto Meter (CORS-safe untuk Flutter Web/Android & Portal Pelanggan)
    Route::get('/media/meter-photos/{fotoMeter}', [MediaController::class, 'meterPhoto'])
        ->whereNumber('fotoMeter')
        ->middleware('throttle:120,1')
        ->name('api.v1.media.meter-photo');

    // B. Autentikasi Android Cater (Khusus peran tunggal: cater)
    Route::prefix('auth')->group(function () {
        Route::post('/login', [CaterAuthController::class, 'login'])
            ->middleware('throttle:10,1')
            ->name('api.v1.auth.login');

        Route::middleware(['auth:sanctum', 'role:cater'])->group(function () {
            Route::get('/me', [CaterAuthController::class, 'me'])->name('api.v1.auth.me');
            Route::post('/logout', [CaterAuthController::class, 'logout'])->name('api.v1.auth.logout');
            Route::post('/change-password', [CaterAuthController::class, 'changePassword'])->name('api.v1.auth.change-password');
        });
    });

    // C & D. Operasional Android Cater (Single-Role: cater + Isolasi Jalur)
    Route::prefix('cater')
        ->middleware(['auth:sanctum', 'role:cater'])
        ->group(function () {
            Route::get('/dashboard', [CaterOperationController::class, 'dashboard'])->name('api.v1.cater.dashboard');
            Route::get('/sync/pull', [CaterOperationController::class, 'pullSync'])->name('api.v1.cater.sync.pull');
            Route::get('/customers', [CaterOperationController::class, 'customers'])->name('api.v1.cater.customers');
            Route::get('/customers/{nomor_id}', [CaterOperationController::class, 'customerDetail'])
                ->where('nomor_id', '[0-9]{6}')
                ->name('api.v1.cater.customers.show');
            Route::get('/customers/{pelanggan}/bills', [CaterOperationController::class, 'customerBills'])
                ->whereNumber('pelanggan')
                ->name('api.v1.cater.customers.bills');

            Route::post('/readings', [CaterOperationController::class, 'storeReading'])->name('api.v1.cater.readings.store');
            Route::post('/readings/{id}/photo', [CaterOperationController::class, 'uploadPhoto'])
                ->whereNumber('id')
                ->name('api.v1.cater.readings.photo');
            Route::post('/readings/{id}/report-error', [CaterOperationController::class, 'reportError'])
                ->whereNumber('id')
                ->name('api.v1.cater.readings.report-error');

            // Pembayaran Tunai Terkunci, Pembayaran Midtrans QRIS di Layar Cater, Tunggakan Multi-Bulan & Buku Besar Setoran Cater
            Route::post('/payments', [CaterOperationController::class, 'storeCashPayment'])
                ->name('api.v1.cater.payments.store');
            Route::post('/payments/batch', [CaterOperationController::class, 'storeBatchCashPayment'])
                ->name('api.v1.cater.payments.batch');
            Route::post('/payments/midtrans/qris', [CaterOperationController::class, 'createMidtransQris'])
                ->name('api.v1.cater.payments.midtrans.qris');
            Route::get('/payments/midtrans/{order_id}/status', [CaterOperationController::class, 'midtransQrisStatus'])
                ->name('api.v1.cater.payments.midtrans.status');
            Route::post('/payments/midtrans/{order_id}/cancel', [CaterOperationController::class, 'cancelMidtransQris'])
                ->name('api.v1.cater.payments.midtrans.cancel');
            Route::post('/payments/midtrans/{order_id}/simulate-pay', [CaterOperationController::class, 'simulateMidtransQris'])
                ->name('api.v1.cater.payments.midtrans.simulate');
            Route::post('/payments/{pembayaran}/report-error', [CaterOperationController::class, 'reportPaymentError'])
                ->whereNumber('pembayaran')
                ->name('api.v1.cater.payments.report-error');
            Route::get('/arrears', [CaterOperationController::class, 'arrears'])
                ->name('api.v1.cater.arrears.index');
            Route::get('/arrears/export-pdf', [CaterOperationController::class, 'exportArrearsPdf'])
                ->name('api.v1.cater.arrears.export-pdf');
            Route::get('/setoran', [CaterOperationController::class, 'setoranOverview'])
                ->name('api.v1.cater.setoran.overview');
        });

    // E. Portal Pelanggan Tanpa Login (Privacy-by-Design + Midtrans Snap Sandbox — Iterasi 3)
    Route::prefix('public')->group(function () {
        Route::get('/bills/{nomor_id}', [PublicPortalApiController::class, 'bills'])
            ->middleware('throttle:30,1')
            ->name('api.v1.public.bills');
        Route::post('/bills/{nomor_id}/checkout', [PublicPortalApiController::class, 'checkout'])
            ->where('nomor_id', '[0-9]{6}')
            ->middleware('throttle:15,1')
            ->name('api.v1.public.checkout');
        Route::get('/payments/{order_id}/status', [PublicPortalApiController::class, 'paymentStatus'])
            ->middleware('throttle:60,1')
            ->name('api.v1.public.payment-status');
        Route::post('/payments/{order_id}/simulate-pay', [PublicPortalApiController::class, 'simulatePay'])
            ->middleware('throttle:15,1')
            ->name('api.v1.public.simulate-pay');
    });

    // F. Webhook Resmi Payment Gateway Midtrans (Bebas CSRF, Verifikasi SHA-512 & Idempoten)
    Route::post('/webhooks/midtrans', [PublicPortalApiController::class, 'webhookMidtrans'])
        ->middleware('throttle:120,1')
        ->name('api.v1.webhooks.midtrans');
});
