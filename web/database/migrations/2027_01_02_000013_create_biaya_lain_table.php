<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (! Schema::hasTable('biaya_lain')) {
            Schema::create('biaya_lain', function (Blueprint $table) {
                $table->id();
                $table->string('kode', 40)->unique();
                $table->string('nama', 120);
                $table->string('kategori', 30)->default('lainnya'); // abodemen | admin_transfer | lainnya
                $table->unsignedInteger('nominal')->default(0);
                $table->string('berlaku_untuk', 20)->default('semua'); // semua | cashless
                $table->foreignId('golongan_id')->nullable()->constrained('golongan')->nullOnDelete();
                $table->boolean('is_active')->default(true);
                $table->string('keterangan', 255)->nullable();
                $table->foreignId('updated_by')->nullable()->constrained('users')->nullOnDelete();
                $table->timestamps();
            });
        }

        // Seed biaya abodemen terpisah dari data golongan yang sudah ada (aman untuk DB produksi maupun DB test kosong)
        $now = now();
        $golongans = Schema::hasTable('golongan') && Schema::hasTable('versi_tarif')
            ? DB::table('golongan')->orderBy('id')->get()
            : collect();

        if ($golongans->isNotEmpty()) {
            $abodemenByGol = [];
            foreach ($golongans as $g) {
                $activeTarif = DB::table('versi_tarif')
                    ->where('golongan_id', $g->id)
                    ->where('status', 'aktif')
                    ->orderByDesc('id')
                    ->first();
                if ($activeTarif) {
                    $abodemenByGol[] = [
                        'golongan' => $g,
                        'nominal' => (int) $activeTarif->biaya_abodemen,
                    ];
                }
            }

            $uniqueNominals = collect($abodemenByGol)->pluck('nominal')->unique()->values();
            if ($uniqueNominals->count() === 1) {
                DB::table('biaya_lain')->updateOrInsert(
                    ['kode' => 'ABODEMEN'],
                    [
                        'nama' => 'Biaya Abodemen',
                        'kategori' => 'abodemen',
                        'nominal' => (int) $uniqueNominals->first(),
                        'berlaku_untuk' => 'semua',
                        'golongan_id' => null,
                        'is_active' => true,
                        'keterangan' => 'Biaya beban tetap bulanan untuk semua golongan pelanggan.',
                        'created_at' => $now,
                        'updated_at' => $now,
                    ]
                );
            } else {
                foreach ($abodemenByGol as $row) {
                    $g = $row['golongan'];
                    $kode = 'ABODEMEN_' . strtoupper((string) preg_replace('/[^A-Za-z0-9]/', '', $g->kode_golongan));
                    DB::table('biaya_lain')->updateOrInsert(
                        ['kode' => substr($kode, 0, 40)],
                        [
                            'nama' => 'Abodemen ' . $g->nama_golongan,
                            'kategori' => 'abodemen',
                            'nominal' => $row['nominal'],
                            'berlaku_untuk' => 'semua',
                            'golongan_id' => $g->id,
                            'is_active' => true,
                            'keterangan' => 'Biaya beban tetap bulanan golongan ' . $g->kode_golongan . '.',
                            'created_at' => $now,
                            'updated_at' => $now,
                        ]
                    );
                }
            }
        }

        // Template biaya admin transfer (default nonaktif sampai Admin mengaktifkan)
        DB::table('biaya_lain')->updateOrInsert(
            ['kode' => 'ADMIN_TRANSFER'],
            [
                'nama' => 'Admin Transfer',
                'kategori' => 'admin_transfer',
                'nominal' => 0,
                'berlaku_untuk' => 'cashless',
                'golongan_id' => null,
                'is_active' => false,
                'keterangan' => 'Biaya administrasi tambahan untuk pembayaran Cashless (opsional).',
                'created_at' => $now,
                'updated_at' => $now,
            ]
        );
    }

    public function down(): void
    {
        Schema::dropIfExists('biaya_lain');
    }
};
