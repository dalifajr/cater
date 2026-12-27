<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (Schema::hasTable('pelanggan') && ! Schema::hasColumn('pelanggan', 'nomor_meter')) {
            Schema::table('pelanggan', function (Blueprint $table) {
                $table->string('nomor_meter', 32)->nullable()->after('nomor_id_pelanggan');
            });

            DB::table('pelanggan')
                ->whereNull('nomor_meter')
                ->orderBy('id')
                ->chunkById(200, function ($rows) {
                    foreach ($rows as $row) {
                        DB::table('pelanggan')
                            ->where('id', $row->id)
                            ->update(['nomor_meter' => 'WM-' . $row->nomor_id_pelanggan]);
                    }
                });
        }

        if (Schema::hasTable('setoran_cater')) {
            Schema::table('setoran_cater', function (Blueprint $table) {
                if (! Schema::hasColumn('setoran_cater', 'sisa_sebelum_setor')) {
                    $table->unsignedBigInteger('sisa_sebelum_setor')->default(0)->after('selisih');
                }
                if (! Schema::hasColumn('setoran_cater', 'sisa_sesudah_setor')) {
                    $table->unsignedBigInteger('sisa_sesudah_setor')->default(0)->after('sisa_sebelum_setor');
                }
                if (! Schema::hasColumn('setoran_cater', 'mode_alokasi')) {
                    $table->string('mode_alokasi', 20)->default('fifo')->after('sisa_sesudah_setor');
                }
            });
        }

        if (! Schema::hasTable('setoran_cater_alokasi')) {
            Schema::create('setoran_cater_alokasi', function (Blueprint $table) {
                $table->id();
                $table->foreignId('setoran_cater_id')->constrained('setoran_cater')->cascadeOnDelete();
                $table->char('periode', 7); // YYYY-MM
                $table->unsignedBigInteger('nominal_dialokasikan');
                $table->string('status_periode_sesudah', 24)->default('parsial'); // lunas|parsial
                $table->timestamps();

                $table->index(['setoran_cater_id', 'periode']);
                $table->index('periode');
            });
        }
    }

    public function down(): void
    {
        Schema::dropIfExists('setoran_cater_alokasi');

        if (Schema::hasTable('setoran_cater')) {
            Schema::table('setoran_cater', function (Blueprint $table) {
                $cols = [];
                foreach (['sisa_sebelum_setor', 'sisa_sesudah_setor', 'mode_alokasi'] as $c) {
                    if (Schema::hasColumn('setoran_cater', $c)) {
                        $cols[] = $c;
                    }
                }
                if (! empty($cols)) {
                    $table->dropColumn($cols);
                }
            });
        }

        if (Schema::hasTable('pelanggan') && Schema::hasColumn('pelanggan', 'nomor_meter')) {
            Schema::table('pelanggan', function (Blueprint $table) {
                $table->dropColumn('nomor_meter');
            });
        }
    }
};
