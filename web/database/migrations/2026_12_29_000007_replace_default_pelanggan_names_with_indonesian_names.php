<?php

use Database\Seeders\IndonesianCustomerNameSeeder;
use Illuminate\Database\Migrations\Migration;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasTable('pelanggan')) {
            return;
        }

        // Ganti seluruh nama bawaan "Pelanggan Tirta ..." dengan nama khas Indonesia
        // secara otomatis saat `app update` (migrate --force), tanpa mengubah nama yang sudah diedit manual.
        IndonesianCustomerNameSeeder::replaceDefaultPlaceholderNames();
    }

    public function down(): void
    {
        // Tidak mengembalikan ke placeholder generik untuk mencegah hilangnya data pelanggan.
    }
};
