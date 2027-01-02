<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasTable('biaya_lain_golongan')) {
            Schema::create('biaya_lain_golongan', function (Blueprint $table) {
                $table->id();
                $table->foreignId('biaya_lain_id')->constrained('biaya_lain')->cascadeOnDelete();
                $table->foreignId('golongan_id')->constrained('golongan')->cascadeOnDelete();
                $table->unique(['biaya_lain_id', 'golongan_id']);
            });
        }

        // Migrasikan relasi tunggal golongan_id eksisting ke pivot multi-golongan
        if (Schema::hasTable('biaya_lain') && Schema::hasColumn('biaya_lain', 'golongan_id')) {
            $rows = DB::table('biaya_lain')
                ->whereNotNull('golongan_id')
                ->get(['id', 'golongan_id']);

            foreach ($rows as $row) {
                DB::table('biaya_lain_golongan')->updateOrInsert([
                    'biaya_lain_id' => $row->id,
                    'golongan_id' => $row->golongan_id,
                ]);
            }
        }
    }

    public function down(): void
    {
        Schema::dropIfExists('biaya_lain_golongan');
    }
};
