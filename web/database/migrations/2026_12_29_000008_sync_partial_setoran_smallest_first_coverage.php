<?php

use App\Services\CaterCashLedgerService;
use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasTable('setoran_cater_alokasi') || ! Schema::hasTable('pembayaran')) {
            return;
        }

        // Sinkronkan status pembayaran & tagihan existing pada periode parsial
        // agar tagihan terkecil yang sudah tertutup setoran otomatis berstatus masuk_kas & lunas.
        app(CaterCashLedgerService::class)->syncAllCatersPaymentCoverage();
    }

    public function down(): void
    {
        // Tidak membatalkan sinkronisasi status setoran yang sah.
    }
};
