<?php

use App\Http\Controllers\Api\AdminApiController;
use App\Http\Controllers\Api\AndroidListenerWebhookController;
use App\Http\Controllers\Api\BendaharaApiController;
use App\Http\Controllers\Api\CaterAuthController;
use App\Http\Controllers\Api\CaterOperationController;
use App\Http\Controllers\Api\HealthController;
use App\Http\Controllers\Api\MediaController;
use App\Http\Controllers\Api\PimpinanApiController;
use App\Http\Controllers\Api\PublicPortalApiController;
use App\Http\Controllers\Api\WilayahController;
use App\Http\Controllers\WaSurveyController;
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

    // Media Foto Meter & Avatar Profil (CORS-safe untuk Flutter Web/Android & Portal Pelanggan)
    Route::get('/media/meter-photos/{fotoMeter}', [MediaController::class, 'meterPhoto'])
        ->whereNumber('fotoMeter')
        ->middleware('throttle:120,1')
        ->name('api.v1.media.meter-photo');
    Route::get('/media/avatars/{user}', [MediaController::class, 'userAvatar'])
        ->whereNumber('user')
        ->middleware('throttle:120,1')
        ->name('api.v1.media.avatar');
    Route::get('/media/org-logo', [MediaController::class, 'orgLogo'])
        ->middleware('throttle:120,1')
        ->name('api.v1.media.org-logo');

    // B. Autentikasi & Hub Lintas Peran Aplikasi Android (Mendukung Multi-Role: admin, bendahara, pimpinan, cater)
    Route::prefix('auth')->group(function () {
        Route::post('/login', [CaterAuthController::class, 'login'])
            ->middleware('throttle:10,1')
            ->name('api.v1.auth.login');

        Route::middleware(['auth:sanctum', 'role:admin,bendahara,pimpinan,cater'])->group(function () {
            Route::get('/me', [CaterAuthController::class, 'me'])->name('api.v1.auth.me');
            Route::post('/logout', [CaterAuthController::class, 'logout'])->name('api.v1.auth.logout');
            Route::post('/change-password', [CaterAuthController::class, 'changePassword'])->name('api.v1.auth.change-password');
            Route::post('/avatar', [CaterAuthController::class, 'uploadAvatar'])->name('api.v1.auth.avatar.upload');
            Route::delete('/avatar', [CaterAuthController::class, 'deleteAvatar'])->name('api.v1.auth.avatar.delete');
            Route::post('/stop-impersonate', [CaterAuthController::class, 'stopImpersonate'])->name('api.v1.auth.stop-impersonate');
        });
    });

    // B2. Ringkasan Hub Multi-Role, Notifikasi, & Pencarian Cepat Global
    Route::middleware(['auth:sanctum', 'role:admin,bendahara,pimpinan,cater'])->group(function () {
        Route::get('/hub/summary', [CaterAuthController::class, 'hubSummary'])->name('api.v1.hub.summary');
        Route::get('/notifications', [CaterAuthController::class, 'notifications'])->name('api.v1.notifications.index');
        Route::post('/notifications/{notification}/read', [CaterAuthController::class, 'notificationMarkRead'])->name('api.v1.notifications.read');
        Route::post('/notifications/read-all', [CaterAuthController::class, 'notificationsReadAll'])->name('api.v1.notifications.read-all');
        Route::get('/quick-search', [CaterAuthController::class, 'quickSearch'])->name('api.v1.quick-search');
    });

    // C & D. Operasional Android Cater (Cater + Admin yang otomatis dapat melakukan Cater langsung)
    Route::prefix('cater')
        ->middleware(['auth:sanctum', 'role:cater,admin'])
        ->group(function () {
            Route::get('/dashboard', [CaterOperationController::class, 'dashboard'])->name('api.v1.cater.dashboard');
            Route::get('/sync/pull', [CaterOperationController::class, 'pullSync'])->name('api.v1.cater.sync.pull');
            Route::get('/customers', [CaterOperationController::class, 'customers'])->name('api.v1.cater.customers');
            Route::get('/customers/form-meta', [CaterOperationController::class, 'customerFormMeta'])->name('api.v1.cater.customers.form-meta');
            Route::post('/customers', [CaterOperationController::class, 'storeCustomer'])->name('api.v1.cater.customers.store');
            Route::put('/customers/{pelanggan}', [CaterOperationController::class, 'updateCustomer'])
                ->whereNumber('pelanggan')
                ->name('api.v1.cater.customers.update');
            Route::get('/customers/{nomor_id}', [CaterOperationController::class, 'customerDetail'])
                ->where('nomor_id', '[0-9]{6}')
                ->name('api.v1.cater.customers.show');
            Route::get('/customers/{pelanggan}/bills', [CaterOperationController::class, 'customerBills'])
                ->whereNumber('pelanggan')
                ->name('api.v1.cater.customers.bills');

            Route::post('/readings', [CaterOperationController::class, 'storeReading'])->name('api.v1.cater.readings.store');
            Route::put('/readings/{reading}', [CaterOperationController::class, 'adminUpdateReading'])
                ->whereNumber('reading')
                ->name('api.v1.cater.readings.admin-update');
            Route::delete('/readings/{reading}', [CaterOperationController::class, 'adminCancelReading'])
                ->whereNumber('reading')
                ->name('api.v1.cater.readings.admin-cancel');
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
            Route::delete('/payments/{pembayaran}', [CaterOperationController::class, 'adminCancelPayment'])
                ->whereNumber('pembayaran')
                ->name('api.v1.cater.payments.admin-cancel');
            Route::get('/arrears', [CaterOperationController::class, 'arrears'])
                ->name('api.v1.cater.arrears.index');
            Route::get('/arrears/export-pdf', [CaterOperationController::class, 'exportArrearsPdf'])
                ->name('api.v1.cater.arrears.export-pdf');
            Route::get('/setoran', [CaterOperationController::class, 'setoranOverview'])
                ->name('api.v1.cater.setoran.overview');
        });

    // D2. Operasional Pimpinan (Ketua) via Android (role:pimpinan)
    Route::prefix('pimpinan')
        ->middleware(['auth:sanctum', 'role:pimpinan'])
        ->group(function () {
            Route::get('/dashboard', [PimpinanApiController::class, 'dashboard'])->name('api.v1.pimpinan.dashboard');
            Route::get('/customer-growth', [PimpinanApiController::class, 'customerGrowth'])->name('api.v1.pimpinan.customer-growth');
            Route::get('/tarif', [PimpinanApiController::class, 'tarifIndex'])->name('api.v1.pimpinan.tarif.index');
            Route::post('/tarif/{versiTarif}/decide', [PimpinanApiController::class, 'tarifDecide'])
                ->whereNumber('versiTarif')
                ->name('api.v1.pimpinan.tarif.decide');
            Route::get('/audit', [PimpinanApiController::class, 'auditIndex'])->name('api.v1.pimpinan.audit.index');
            Route::post('/koreksi/{koreksi}/resolve', [PimpinanApiController::class, 'resolveKoreksi'])
                ->whereNumber('koreksi')
                ->name('api.v1.pimpinan.koreksi.resolve');
            Route::get('/laporan', [PimpinanApiController::class, 'laporanIndex'])->name('api.v1.pimpinan.laporan.index');
            Route::get('/laporan/export/pdf', [PimpinanApiController::class, 'exportLaporanPdf'])->name('api.v1.pimpinan.laporan.pdf');
            Route::get('/laporan/export/excel', [PimpinanApiController::class, 'exportLaporanExcel'])->name('api.v1.pimpinan.laporan.excel');
        });

    // D3. Operasional Bendahara via Android (role:bendahara)
    Route::prefix('bendahara')
        ->middleware(['auth:sanctum', 'role:bendahara'])
        ->group(function () {
            Route::get('/setoran', [BendaharaApiController::class, 'setoranIndex'])->name('api.v1.bendahara.setoran.index');
            Route::get('/setoran/{cater}/detail', [BendaharaApiController::class, 'setoranCaterDetail'])
                ->whereNumber('cater')
                ->name('api.v1.bendahara.setoran.detail');
            Route::post('/setoran/{cater}/verify', [BendaharaApiController::class, 'setoranVerify'])
                ->whereNumber('cater')
                ->name('api.v1.bendahara.setoran.verify');
            Route::get('/setoran/{cater}/periode/{periode}', [BendaharaApiController::class, 'setoranPeriodeDetail'])
                ->whereNumber('cater')
                ->where('periode', '\d{4}-\d{2}')
                ->name('api.v1.bendahara.setoran.periode');
            Route::post('/setoran/{setoran}/report-error', [BendaharaApiController::class, 'setoranReportError'])
                ->whereNumber('setoran')
                ->name('api.v1.bendahara.setoran.report-error');
            Route::put('/setoran/{setoran}/adjust', [BendaharaApiController::class, 'setoranAdjust'])
                ->whereNumber('setoran')
                ->name('api.v1.bendahara.setoran.adjust');
            Route::post('/koreksi-bayar/{koreksi}/resolve', [BendaharaApiController::class, 'resolvePaymentError'])
                ->whereNumber('koreksi')
                ->name('api.v1.bendahara.koreksi-bayar.resolve');

            Route::get('/pelanggan', [BendaharaApiController::class, 'pelangganIndex'])->name('api.v1.bendahara.pelanggan.index');
            Route::get('/pelanggan/form-meta', [BendaharaApiController::class, 'pelangganFormMeta'])->name('api.v1.bendahara.pelanggan.form-meta');
            Route::get('/pelanggan/{pelanggan}', [BendaharaApiController::class, 'pelangganShow'])
                ->whereNumber('pelanggan')
                ->name('api.v1.bendahara.pelanggan.show');
            Route::put('/pelanggan/{pelanggan}', [BendaharaApiController::class, 'pelangganUpdate'])
                ->whereNumber('pelanggan')
                ->name('api.v1.bendahara.pelanggan.update');
            Route::delete('/pelanggan/{pelanggan}', [BendaharaApiController::class, 'pelangganDestroy'])
                ->whereNumber('pelanggan')
                ->name('api.v1.bendahara.pelanggan.destroy');
            Route::post('/pelanggan/{pelanggan}/request-disconnect', [BendaharaApiController::class, 'requestDisconnect'])
                ->whereNumber('pelanggan')
                ->name('api.v1.bendahara.pelanggan.request-disconnect');

            Route::put('/readings/{reading}', [BendaharaApiController::class, 'updateReading'])
                ->whereNumber('reading')
                ->name('api.v1.bendahara.readings.update');
            Route::delete('/payments/{pembayaran}', [BendaharaApiController::class, 'cancelPayment'])
                ->whereNumber('pembayaran')
                ->name('api.v1.bendahara.payments.cancel');

            Route::get('/tunggakan', [BendaharaApiController::class, 'tunggakanIndex'])->name('api.v1.bendahara.tunggakan.index');
            Route::post('/tunggakan/{tagihan}/pay', [BendaharaApiController::class, 'payDirectCash'])
                ->whereNumber('tagihan')
                ->name('api.v1.bendahara.tunggakan.pay');
            Route::post('/payments/batch', [BendaharaApiController::class, 'payBatchDirectCash'])
                ->name('api.v1.bendahara.payments.batch');
            Route::get('/tagihan/{tagihan}/bukti-pdf', [BendaharaApiController::class, 'tagihanBuktiPdf'])
                ->whereNumber('tagihan')
                ->name('api.v1.bendahara.tagihan.pdf');

            Route::get('/midtrans', [BendaharaApiController::class, 'midtransIndex'])->name('api.v1.bendahara.midtrans.index');
            Route::get('/midtrans/{transaksi}', [BendaharaApiController::class, 'midtransShow'])
                ->whereNumber('transaksi')
                ->name('api.v1.bendahara.midtrans.show');
            Route::post('/midtrans/{transaksi}/sync', [BendaharaApiController::class, 'midtransSync'])
                ->whereNumber('transaksi')
                ->name('api.v1.bendahara.midtrans.sync');
            Route::post('/midtrans/{transaksi}/confirm', [BendaharaApiController::class, 'midtransConfirm'])
                ->whereNumber('transaksi')
                ->name('api.v1.bendahara.midtrans.confirm');
            Route::post('/midtrans/{transaksi}/cancel', [BendaharaApiController::class, 'midtransCancel'])
                ->whereNumber('transaksi')
                ->name('api.v1.bendahara.midtrans.cancel');

            Route::get('/rekap', [BendaharaApiController::class, 'rekapIndex'])->name('api.v1.bendahara.rekap.index');
            Route::get('/rekap/export/pdf', [BendaharaApiController::class, 'exportRekapPdf'])->name('api.v1.bendahara.rekap.pdf');
            Route::get('/rekap/export/excel', [BendaharaApiController::class, 'exportRekapExcel'])->name('api.v1.bendahara.rekap.excel');
        });

    // D4. Operasional Admin (Tata Usaha) via Android (role:admin)
    Route::prefix('admin')
        ->middleware(['auth:sanctum', 'role:admin'])
        ->group(function () {
            Route::get('/pelanggan', [AdminApiController::class, 'pelangganIndex'])->name('api.v1.admin.pelanggan.index');
            Route::get('/pelanggan/export/pdf', [AdminApiController::class, 'pelangganExportPdf'])->name('api.v1.admin.pelanggan.pdf');
            Route::get('/pelanggan/next-number', [AdminApiController::class, 'nextCustomerNumber'])->name('api.v1.admin.pelanggan.next-number');
            Route::post('/pelanggan', [AdminApiController::class, 'pelangganStore'])->name('api.v1.admin.pelanggan.store');
            Route::get('/pelanggan/{pelanggan}', [AdminApiController::class, 'pelangganShow'])
                ->whereNumber('pelanggan')
                ->name('api.v1.admin.pelanggan.show');
            Route::put('/pelanggan/{pelanggan}', [AdminApiController::class, 'pelangganUpdate'])
                ->whereNumber('pelanggan')
                ->name('api.v1.admin.pelanggan.update');
            Route::delete('/pelanggan/{pelanggan}', [AdminApiController::class, 'pelangganDestroy'])
                ->whereNumber('pelanggan')
                ->name('api.v1.admin.pelanggan.destroy');
            Route::get('/tagihan/{tagihan}/bukti-pdf', [AdminApiController::class, 'tagihanBuktiPdf'])
                ->whereNumber('tagihan')
                ->name('api.v1.admin.tagihan.pdf');

            Route::get('/jalur', [AdminApiController::class, 'jalurIndex'])->name('api.v1.admin.jalur.index');
            Route::post('/jalur', [AdminApiController::class, 'jalurStore'])->name('api.v1.admin.jalur.store');
            Route::put('/jalur/{jalur}', [AdminApiController::class, 'jalurUpdate'])
                ->whereNumber('jalur')
                ->name('api.v1.admin.jalur.update');
            Route::delete('/jalur/{jalur}', [AdminApiController::class, 'jalurDestroy'])
                ->whereNumber('jalur')
                ->name('api.v1.admin.jalur.destroy');
            Route::post('/jalur/{jalur}/assign', [AdminApiController::class, 'jalurAssignCater'])
                ->whereNumber('jalur')
                ->name('api.v1.admin.jalur.assign');

            Route::get('/periode', [AdminApiController::class, 'periodeIndex'])->name('api.v1.admin.periode.index');
            Route::post('/periode', [AdminApiController::class, 'periodeStore'])->name('api.v1.admin.periode.store');
            Route::post('/periode/{periode}/activate', [AdminApiController::class, 'periodeActivate'])
                ->whereNumber('periode')
                ->name('api.v1.admin.periode.activate');
            Route::post('/periode/{periode}/toggle', [AdminApiController::class, 'periodeToggleStatus'])
                ->whereNumber('periode')
                ->name('api.v1.admin.periode.toggle');
            Route::delete('/periode/{periode}', [AdminApiController::class, 'periodeDestroy'])
                ->whereNumber('periode')
                ->name('api.v1.admin.periode.destroy');

            Route::get('/tarif', [AdminApiController::class, 'tarifIndex'])->name('api.v1.admin.tarif.index');
            Route::post('/tarif/propose', [AdminApiController::class, 'tarifPropose'])->name('api.v1.admin.tarif.propose');
            Route::delete('/tarif/{versiTarif}', [AdminApiController::class, 'tarifDestroy'])
                ->whereNumber('versiTarif')
                ->name('api.v1.admin.tarif.destroy');
            Route::post('/golongan', [AdminApiController::class, 'golonganStore'])->name('api.v1.admin.golongan.store');
            Route::put('/golongan/{golongan}', [AdminApiController::class, 'golonganUpdate'])
                ->whereNumber('golongan')
                ->name('api.v1.admin.golongan.update');
            Route::delete('/golongan/{golongan}', [AdminApiController::class, 'golonganDestroy'])
                ->whereNumber('golongan')
                ->name('api.v1.admin.golongan.destroy');

            Route::get('/biaya-lain', [AdminApiController::class, 'biayaLainIndex'])->name('api.v1.admin.biaya-lain.index');
            Route::post('/biaya-lain', [AdminApiController::class, 'biayaLainStore'])->name('api.v1.admin.biaya-lain.store');
            Route::put('/biaya-lain/{biayaLain}', [AdminApiController::class, 'biayaLainUpdate'])
                ->whereNumber('biayaLain')
                ->name('api.v1.admin.biaya-lain.update');
            Route::delete('/biaya-lain/{biayaLain}', [AdminApiController::class, 'biayaLainDestroy'])
                ->whereNumber('biayaLain')
                ->name('api.v1.admin.biaya-lain.destroy');

            Route::get('/users', [AdminApiController::class, 'usersIndex'])->name('api.v1.admin.users.index');
            Route::post('/users', [AdminApiController::class, 'usersStore'])->name('api.v1.admin.users.store');
            Route::put('/users/{user}', [AdminApiController::class, 'usersUpdate'])
                ->whereNumber('user')
                ->name('api.v1.admin.users.update');
            Route::post('/users/{user}/impersonate', [AdminApiController::class, 'usersImpersonate'])
                ->whereNumber('user')
                ->name('api.v1.admin.users.impersonate');
            Route::post('/users/{user}/toggle', [AdminApiController::class, 'usersToggleActive'])
                ->whereNumber('user')
                ->name('api.v1.admin.users.toggle');
            Route::delete('/users/{user}', [AdminApiController::class, 'usersDestroy'])
                ->whereNumber('user')
                ->name('api.v1.admin.users.destroy');

            Route::get('/koreksi', [AdminApiController::class, 'koreksiIndex'])->name('api.v1.admin.koreksi.index');
            Route::post('/koreksi/{koreksi}/resolve', [AdminApiController::class, 'koreksiResolve'])
                ->whereNumber('koreksi')
                ->name('api.v1.admin.koreksi.resolve');

            Route::get('/sistem', [AdminApiController::class, 'sistemIndex'])->name('api.v1.admin.sistem.index');
            Route::get('/settings', [AdminApiController::class, 'settingsIndex'])->name('api.v1.admin.settings.index');
            Route::put('/settings', [AdminApiController::class, 'settingsUpdate'])->name('api.v1.admin.settings.update');
            Route::get('/org-profile', [AdminApiController::class, 'orgProfileIndex'])->name('api.v1.admin.org-profile.index');
            Route::put('/org-profile', [AdminApiController::class, 'orgProfileUpdate'])->name('api.v1.admin.org-profile.update');
            Route::post('/org-profile/logo', [AdminApiController::class, 'uploadOrgLogo'])->name('api.v1.admin.org-profile.logo');
            Route::get('/wilayah/provinces', [WilayahController::class, 'provinces'])->name('api.v1.admin.wilayah.provinces');
            Route::get('/wilayah/regencies/{provinceId}', [WilayahController::class, 'regencies'])->name('api.v1.admin.wilayah.regencies');
            Route::get('/wilayah/districts/{regencyId}', [WilayahController::class, 'districts'])->name('api.v1.admin.wilayah.districts');
            Route::get('/wilayah/villages/{districtId}', [WilayahController::class, 'villages'])->name('api.v1.admin.wilayah.villages');
            Route::post('/settings/qris-image', [AdminApiController::class, 'uploadQrisImage'])->name('api.v1.admin.settings.qris-image');
            Route::post('/settings/listener-secret/regenerate', [AdminApiController::class, 'regenerateListenerSecret'])->name('api.v1.admin.settings.listener-secret.regenerate');
            Route::post('/settings/qris-test', [AndroidListenerWebhookController::class, 'testWebhook'])->name('api.v1.admin.settings.qris-test');
            Route::post('/sistem/backup', [AdminApiController::class, 'createBackup'])->name('api.v1.admin.sistem.backup');
            Route::get('/sistem/backup/{filename}/download', [AdminApiController::class, 'downloadBackup'])->name('api.v1.admin.sistem.backup.download');
            Route::delete('/sistem/backup/{filename}', [AdminApiController::class, 'deleteBackup'])->name('api.v1.admin.sistem.backup.delete');
            Route::post('/sistem/clear-cache', [AdminApiController::class, 'clearCache'])->name('api.v1.admin.sistem.clear-cache');
        });

    // D5. Aksi Ubah Status Sambungan Pelanggan (Admin & Pimpinan — Revisi #4)
    Route::post('/pelanggan/{pelanggan}/status', [AdminApiController::class, 'pelangganUpdateStatus'])
        ->middleware(['auth:sanctum', 'role:admin,pimpinan'])
        ->whereNumber('pelanggan')
        ->name('api.v1.pelanggan.update-status');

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

        // Kuisioner mandiri pengisian nomor WhatsApp pelanggan
        Route::get('/wa-survey/search', [WaSurveyController::class, 'search'])
            ->middleware('throttle:90,1')
            ->name('api.v1.public.wa-survey.search');
        Route::post('/wa-survey/submit', [WaSurveyController::class, 'submit'])
            ->middleware('throttle:20,1')
            ->name('api.v1.public.wa-survey.submit');
    });

    // F. Webhook Payment Gateway (Android Notification Listener + Legacy Midtrans, Bebas CSRF)
    Route::post('/webhooks/android-listener', [AndroidListenerWebhookController::class, 'receive'])
        ->middleware('throttle:180,1')
        ->name('api.v1.webhooks.android-listener');
    Route::post('/webhooks/android-listener/listener/test-connection', [AndroidListenerWebhookController::class, 'testConnection'])
        ->middleware('throttle:60,1')
        ->name('api.v1.webhooks.android-listener.test-connection');
    Route::post('/webhooks/android-listener/test-connection', [AndroidListenerWebhookController::class, 'testConnection'])
        ->middleware('throttle:60,1')
        ->name('api.v1.webhooks.android-listener.test-connection-short');
    Route::post('/listener/payment', [AndroidListenerWebhookController::class, 'receive'])
        ->middleware('throttle:180,1')
        ->name('api.v1.listener.payment');
    Route::post('/listener/test-connection', [AndroidListenerWebhookController::class, 'testConnection'])
        ->middleware('throttle:60,1')
        ->name('api.v1.listener.test-connection');
    Route::post('/webhooks/midtrans', [PublicPortalApiController::class, 'webhookMidtrans'])
        ->middleware('throttle:120,1')
        ->name('api.v1.webhooks.midtrans');
});
