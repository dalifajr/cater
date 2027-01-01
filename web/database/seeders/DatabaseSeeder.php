<?php

namespace Database\Seeders;

use App\Models\Golongan;
use App\Models\Jalur;
use App\Models\Pelanggan;
use App\Models\PenugasanCater;
use App\Models\PeriodePencatatan;
use App\Models\Role;
use App\Models\User;
use App\Models\VersiTarif;
use App\Services\CustomerNumberService;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\Hash;

/**
 * Seeder KP-SPAMS Tirta Tama (Desa Tanjung Makmur):
 * - 4 Peran Tunggal (admin, bendahara, pimpinan, cater)
 * - 7 Personel Internal (2 Admin TU, 1 Bendahara, 1 Pimpinan/Ketua, 3 Cater Unit Teknis)
 * - 3 Jalur Operasional (01, 02, 03) ditugaskan ke 3 Cater
 * - 3 Golongan Tarif (abodemen tetap Rp 5.000, tarif/m3 fleksibel)
 * - 457 Pelanggan Aktif tersamarkan dengan ID 6 digit (010001 s.d. 030152)
 */
class DatabaseSeeder extends Seeder
{
    public function run(): void
    {
        // 1. Roles
        $roleSpecs = [
            Role::ADMIN => 'Admin (Unit Tata Usaha)',
            Role::BENDAHARA => 'Bendahara',
            Role::PIMPINAN => 'Pimpinan (Ketua)',
            Role::CATER => 'Pencatat Meter (Unit Teknis)',
        ];

        $roles = [];
        foreach ($roleSpecs as $name => $label) {
            $roles[$name] = Role::firstOrCreate(['name' => $name], ['label' => $label]);
        }

        // 2. 7 Personel Internal (1 Akun = 1 Peran Tunggal)
        $defaultPass = env('SEED_DEFAULT_PASSWORD', 'TirtaTama2026!');

        $usersSpec = [
            ['username' => 'admin1', 'name' => 'Sukur', 'email' => 'admin1@tirtatama.local', 'role' => Role::ADMIN],
            ['username' => 'admin2', 'name' => 'M. Dzulfikri Alifajri', 'email' => 'admin2@tirtatama.local', 'role' => Role::ADMIN],
            ['username' => 'bendahara', 'name' => 'Abdul Shomad Nawawi', 'email' => 'bendahara@tirtatama.local', 'role' => Role::BENDAHARA],
            ['username' => 'pimpinan', 'name' => 'Gunadi', 'email' => 'pimpinan@tirtatama.local', 'role' => Role::PIMPINAN],
            ['username' => 'cater1', 'name' => 'Sugiyanto', 'email' => 'cater1@tirtatama.local', 'role' => Role::CATER],
            ['username' => 'cater2', 'name' => 'Mai Harianto', 'email' => 'cater2@tirtatama.local', 'role' => Role::CATER],
            ['username' => 'cater3', 'name' => 'Saudin', 'email' => 'cater3@tirtatama.local', 'role' => Role::CATER],
        ];

        $users = [];
        foreach ($usersSpec as $spec) {
            $user = User::firstOrCreate(
                ['username' => $spec['username']],
                [
                    'role_id' => $roles[$spec['role']]->id,
                    'name' => $spec['name'],
                    'email' => $spec['email'],
                    'password' => Hash::make($defaultPass),
                    'is_active' => true,
                ]
            );
            // Pastikan tabel pivot multi-role selalu tersinkronisasi
            $user->roles()->syncWithoutDetaching([$roles[$spec['role']]->id]);
            $users[$spec['username']] = $user;
        }

        // 3. 3 Jalur Operasional & Penugasan 3 Cater Unit Teknis
        $jalurSpec = [
            ['kode' => '01', 'nama' => 'Jalur 01 — Blok A–D (Dusun Setia Tama Utara)', 'cater' => 'cater1', 'count' => 153],
            ['kode' => '02', 'nama' => 'Jalur 02 — Blok E–H (Dusun Setia Tama Tengah)', 'cater' => 'cater2', 'count' => 152],
            ['kode' => '03', 'nama' => 'Jalur 03 — Blok I–L (Dusun Setia Tama Selatan)', 'cater' => 'cater3', 'count' => 152],
        ];

        $jalurs = [];
        foreach ($jalurSpec as $js) {
            $jalur = Jalur::firstOrCreate(
                ['kode_jalur' => $js['kode']],
                ['nama_jalur' => $js['nama'], 'deskripsi' => 'Wilayah layanan ' . $js['nama'], 'is_active' => true]
            );
            $jalurs[$js['kode']] = $jalur;

            PenugasanCater::firstOrCreate(
                ['user_id' => $users[$js['cater']]->id, 'jalur_id' => $jalur->id, 'is_active' => true],
                ['tanggal_mulai' => now()->startOfYear()->toDateString()]
            );
        }

        // 4. 3 Golongan Pelanggan & Versi Tarif v1 (Abodemen tetap = Rp 5.000)
        $golSpec = [
            ['kode' => 'RT', 'nama' => 'Rumah Tangga', 'tarif' => 2500, 'abodemen' => 5000],
            ['kode' => 'USH', 'nama' => 'Usaha / Niaga', 'tarif' => 4000, 'abodemen' => 5000],
            ['kode' => 'SOS', 'nama' => 'Sosial / Ibadah', 'tarif' => 1500, 'abodemen' => 5000],
        ];

        $golongans = [];
        foreach ($golSpec as $gs) {
            $gol = Golongan::firstOrCreate(
                ['kode_golongan' => $gs['kode']],
                ['nama_golongan' => $gs['nama'], 'deskripsi' => 'Golongan ' . $gs['nama']]
            );
            $golongans[$gs['kode']] = $gol;

            VersiTarif::firstOrCreate(
                ['golongan_id' => $gol->id, 'nomor_versi' => 1],
                [
                    'tarif_per_m3' => $gs['tarif'],
                    'biaya_abodemen' => $gs['abodemen'],
                    'biaya_admin' => 0,
                    'denda_keterlambatan' => 0,
                    'subsidi' => 0,
                    'berlaku_mulai' => now()->startOfYear()->toDateString(),
                    'status' => 'aktif',
                    'diajukan_oleh' => $users['admin1']->id,
                    'disetujui_oleh' => $users['pimpinan']->id,
                    'catatan_persetujuan' => 'Tarif awal resmi KP-SPAMS Tirta Tama (Abodemen Rp 5.000).',
                ]
            );
        }

        // 5. Seed 457 Pelanggan Aktif dengan Nama Khas Indonesia & ID Berpola Anti-Tebak (<2 digit jalur><4 digit acak 1000..9999>)
        if (Pelanggan::count() === 0) {
            $rows = [];
            $now = now();
            $joinedDate = $now->toDateString();
            $bloks = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L'];
            $globalIdx = 0;

            foreach ($jalurSpec as $jIdx => $js) {
                $jalur = $jalurs[$js['kode']];
                $usedSuffixes = [];
                for ($seq = 1; $seq <= $js['count']; $seq++) {
                    $golKode = ($seq % 20 === 0) ? 'SOS' : (($seq % 10 === 0) ? 'USH' : 'RT');
                    $blok = $bloks[($jIdx * 4) + ($seq % 4)];
                    $rt = str_pad((string) (($seq % 6) + 1), 3, '0', STR_PAD_LEFT);
                    $rw = str_pad((string) ($jIdx + 1), 3, '0', STR_PAD_LEFT);

                    do {
                        $randSuffix = random_int(1000, 9999);
                    } while (isset($usedSuffixes[$randSuffix]));
                    $usedSuffixes[$randSuffix] = true;
                    $nomorId = str_pad($js['kode'], 2, '0', STR_PAD_LEFT) . (string) $randSuffix;

                    $rows[] = [
                        'nomor_id_pelanggan' => $nomorId,
                        'jalur_id' => $jalur->id,
                        'urutan_jalur' => $seq,
                        'golongan_id' => $golongans[$golKode]->id,
                        'nama_lengkap' => IndonesianCustomerNameSeeder::nameForIndex($globalIdx),
                        'alamat' => sprintf('Jl. Blok %s No. %d RT %s/RW %s, Dusun Setia Tama', $blok, $seq, $rt, $rw),
                        'nomor_telepon' => sprintf('0812%02d%06d', (int) $js['kode'], $seq),
                        'stan_awal' => 100 + (($seq * 7) % 150),
                        'status' => 'aktif',
                        'tanggal_bergabung' => $joinedDate,
                        'created_at' => $now,
                        'updated_at' => $now,
                    ];
                    $globalIdx++;
                }
            }

            foreach (array_chunk($rows, 100) as $chunk) {
                Pelanggan::insert($chunk);
            }
        } else {
            // Pada database existing, ganti sisa nama placeholder "Pelanggan Tirta ..." tanpa menyentuh data yang sudah diedit
            IndonesianCustomerNameSeeder::replaceDefaultPlaceholderNames();
        }

        // 6. Seed Periode Pencatatan Aktif (bulan berjalan, status dibuka)
        if (!PeriodePencatatan::where('is_aktif', true)->exists()) {
            $currentPeriode = now()->format('Y-m');
            PeriodePencatatan::updateOrCreate(
                ['periode' => $currentPeriode],
                [
                    'tanggal_mulai' => now()->startOfMonth()->toDateString(),
                    'tanggal_selesai' => now()->endOfMonth()->toDateString(),
                    'jatuh_tempo_hari' => 25,
                    'status' => 'dibuka',
                    'is_aktif' => true,
                    'catatan' => 'Periode pencatatan meter aktif bulan berjalan.',
                    'diatur_oleh' => $users['admin1']->id,
                ]
            );
        }
    }
}
