<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasTable('setoran_cater') || ! Schema::hasTable('setoran_cater_alokasi')) {
            return;
        }

        // Rekonsiliasi status riwayat setoran parsial yang periodenya sudah terlunasi oleh setoran berikutnya
        $caterIds = DB::table('setoran_cater')
            ->where('status', 'parsial')
            ->distinct()
            ->pluck('cater_id');

        foreach ($caterIds as $caterId) {
            $received = DB::table('pembayaran')
                ->join('tagihan', 'tagihan.id', '=', 'pembayaran.tagihan_id')
                ->where('pembayaran.diterima_oleh', $caterId)
                ->where('pembayaran.kanal_bayar', 'tunai_cater')
                ->where('pembayaran.status_dana', '!=', 'dibatalkan')
                ->groupBy('tagihan.periode')
                ->selectRaw('tagihan.periode, COALESCE(SUM(pembayaran.nominal_bayar), 0) as total')
                ->pluck('total', 'periode');

            $allocated = DB::table('setoran_cater_alokasi')
                ->join('setoran_cater', 'setoran_cater.id', '=', 'setoran_cater_alokasi.setoran_cater_id')
                ->where('setoran_cater.cater_id', $caterId)
                ->where('setoran_cater.status', '!=', 'dibatalkan')
                ->groupBy('setoran_cater_alokasi.periode')
                ->selectRaw('setoran_cater_alokasi.periode, COALESCE(SUM(setoran_cater_alokasi.nominal_dialokasikan), 0) as total')
                ->pluck('total', 'periode');

            $closedPeriods = [];
            foreach ($received as $periode => $totalDiterima) {
                if ((int) ($allocated[$periode] ?? 0) >= (int) $totalDiterima) {
                    $closedPeriods[] = $periode;
                }
            }

            if (! empty($closedPeriods)) {
                $setoranIds = DB::table('setoran_cater')
                    ->where('cater_id', $caterId)
                    ->where('status', '!=', 'dibatalkan')
                    ->pluck('id');

                DB::table('setoran_cater_alokasi')
                    ->whereIn('setoran_cater_id', $setoranIds)
                    ->whereIn('periode', $closedPeriods)
                    ->where('status_periode_sesudah', 'parsial')
                    ->update(['status_periode_sesudah' => 'lunas', 'updated_at' => now()]);

                foreach ($setoranIds as $sid) {
                    $stillPartial = DB::table('setoran_cater_alokasi')
                        ->where('setoran_cater_id', $sid)
                        ->where('status_periode_sesudah', 'parsial')
                        ->exists();
                    if (! $stillPartial) {
                        DB::table('setoran_cater')
                            ->where('id', $sid)
                            ->where('status', 'parsial')
                            ->update(['status' => 'masuk_kas', 'updated_at' => now()]);
                    }
                }
            }
        }
    }

    public function down(): void
    {
        // Data reconciliation migration — no destructive rollback needed.
    }
};
