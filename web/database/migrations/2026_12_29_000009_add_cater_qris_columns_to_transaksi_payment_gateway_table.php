<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::table('transaksi_payment_gateway', function (Blueprint $table) {
            $table->json('batch_tagihan_ids')->nullable()->after('tagihan_id');
            $table->foreignId('initiated_by')->nullable()->after('pembayaran_id')->constrained('users')->nullOnDelete();
            $table->text('qr_code_url')->nullable()->after('snap_token');
            $table->text('qr_string')->nullable()->after('qr_code_url');
            $table->text('snap_redirect_url')->nullable()->after('qr_string');
        });
    }

    public function down(): void
    {
        Schema::table('transaksi_payment_gateway', function (Blueprint $table) {
            $table->dropConstrainedForeignId('initiated_by');
            $table->dropColumn(['batch_tagihan_ids', 'qr_code_url', 'qr_string', 'snap_redirect_url']);
        });
    }
};
