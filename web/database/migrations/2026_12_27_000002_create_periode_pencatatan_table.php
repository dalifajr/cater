<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        Schema::create('periode_pencatatan', function (Blueprint $table) {
            $table->id();
            $table->char('periode', 7)->unique(); // Format YYYY-MM (misal: 2026-12)
            $table->date('tanggal_mulai')->nullable();
            $table->date('tanggal_selesai')->nullable();
            $table->unsignedTinyInteger('jatuh_tempo_hari')->default(25);
            $table->enum('status', ['dibuka', 'ditutup'])->default('dibuka');
            $table->boolean('is_aktif')->default(false)->index();
            $table->text('catatan')->nullable();
            $table->foreignId('diatur_oleh')->nullable()->constrained('users')->nullOnDelete();
            $table->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('periode_pencatatan');
    }
};
