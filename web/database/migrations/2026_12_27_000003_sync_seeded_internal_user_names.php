<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasTable('users')) {
            return;
        }

        $renames = [
            'admin1' => ['old' => 'Admin Tata Usaha 1', 'new' => 'Sukur'],
            'admin2' => ['old' => 'Admin Tata Usaha 2', 'new' => 'M. Dzulfikri Alifajri'],
            'bendahara' => ['old' => 'Bendahara KP-SPAMS', 'new' => 'Abdul Shomad Nawawi'],
            'pimpinan' => ['old' => 'Ketua KP-SPAMS Tirta Tama', 'new' => 'Gunadi'],
            'cater1' => ['old' => 'Petugas Cater Jalur 01', 'new' => 'Sugiyanto'],
            'cater2' => ['old' => 'Petugas Cater Jalur 02', 'new' => 'Mai Harianto'],
            'cater3' => ['old' => 'Petugas Cater Jalur 03', 'new' => 'Saudin'],
        ];

        foreach ($renames as $username => $spec) {
            DB::table('users')
                ->where('username', $username)
                ->where('name', $spec['old'])
                ->update([
                    'name' => $spec['new'],
                    'updated_at' => now(),
                ]);
        }
    }

    public function down(): void
    {
        if (! Schema::hasTable('users')) {
            return;
        }

        $renames = [
            'admin1' => ['old' => 'Admin Tata Usaha 1', 'new' => 'Sukur'],
            'admin2' => ['old' => 'Admin Tata Usaha 2', 'new' => 'M. Dzulfikri Alifajri'],
            'bendahara' => ['old' => 'Bendahara KP-SPAMS', 'new' => 'Abdul Shomad Nawawi'],
            'pimpinan' => ['old' => 'Ketua KP-SPAMS Tirta Tama', 'new' => 'Gunadi'],
            'cater1' => ['old' => 'Petugas Cater Jalur 01', 'new' => 'Sugiyanto'],
            'cater2' => ['old' => 'Petugas Cater Jalur 02', 'new' => 'Mai Harianto'],
            'cater3' => ['old' => 'Petugas Cater Jalur 03', 'new' => 'Saudin'],
        ];

        foreach ($renames as $username => $spec) {
            DB::table('users')
                ->where('username', $username)
                ->where('name', $spec['new'])
                ->update([
                    'name' => $spec['old'],
                    'updated_at' => now(),
                ]);
        }
    }
};
