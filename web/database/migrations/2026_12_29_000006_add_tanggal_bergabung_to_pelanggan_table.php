<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasColumn('pelanggan', 'tanggal_bergabung')) {
            Schema::table('pelanggan', function (Blueprint $table) {
                $table->date('tanggal_bergabung')->nullable()->after('status');
                $table->index('tanggal_bergabung');
            });
        }

        // Backfill pelanggan eksisting dari tanggal created_at (kompatibel MySQL & SQLite)
        $rows = DB::table('pelanggan')->whereNull('tanggal_bergabung')->select('id', 'created_at')->get();
        $fallback = now()->toDateString();
        foreach ($rows as $row) {
            $date = $row->created_at ? substr((string) $row->created_at, 0, 10) : $fallback;
            if (! preg_match('/^\d{4}-\d{2}-\d{2}$/', $date)) {
                $date = $fallback;
            }
            DB::table('pelanggan')->where('id', $row->id)->update(['tanggal_bergabung' => $date]);
        }
    }

    public function down(): void
    {
        if (Schema::hasColumn('pelanggan', 'tanggal_bergabung')) {
            Schema::table('pelanggan', function (Blueprint $table) {
                $table->dropIndex(['tanggal_bergabung']);
                $table->dropColumn('tanggal_bergabung');
            });
        }
    }
};
