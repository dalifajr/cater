<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;

return new class extends Migration
{
    public function up(): void
    {
        $jalurs = DB::table('jalur')->pluck('kode_jalur', 'id');
        $pelanggans = DB::table('pelanggan')->orderBy('id')->get(['id', 'jalur_id', 'nomor_id_pelanggan']);

        // Kumpulkan nomor yang sudah tidak berpola urut (akhiran >= 1000) agar tidak bentrok
        $used = [];
        foreach ($pelanggans as $p) {
            $used[(string) $p->nomor_id_pelanggan] = true;
        }

        foreach ($pelanggans as $p) {
            $current = (string) $p->nomor_id_pelanggan;
            // Hanya acak ulang pelanggan yang masih memakai pola sekuensial lama (suffix 0001..0999)
            if (! preg_match('/^\d{2}0\d{3}$/', $current)) {
                continue;
            }

            $kodeJalur = (string) ($jalurs[$p->jalur_id] ?? substr($current, 0, 2));
            $prefix = substr(str_pad(preg_replace('/\D/', '', $kodeJalur) ?: '00', 2, '0', STR_PAD_LEFT), -2);

            $candidate = null;
            for ($attempt = 0; $attempt < 500; $attempt++) {
                $num = $prefix . random_int(1000, 9999);
                if (! isset($used[$num])) {
                    $candidate = $num;
                    break;
                }
            }

            if ($candidate !== null) {
                unset($used[$current]);
                $used[$candidate] = true;
                DB::table('pelanggan')
                    ->where('id', $p->id)
                    ->update(['nomor_id_pelanggan' => $candidate]);
            }
        }
    }

    public function down(): void
    {
        // Tidak membalikkan pengacakan ID demi keamanan privasi pelanggan
    }
};
