<?php

namespace Database\Seeders;

use App\Models\AppSetting;
use App\Models\Golongan;
use App\Models\Jalur;
use App\Models\JejakKoreksi;
use App\Models\Pelanggan;
use App\Models\PembacaanMeter;
use App\Models\Pembayaran;
use App\Models\PenugasanCater;
use App\Models\PeriodePencatatan;
use App\Models\Role;
use App\Models\SetoranCater;
use App\Models\SetoranCaterAlokasi;
use App\Models\Tagihan;
use App\Models\TransaksiPaymentGateway;
use App\Models\User;
use App\Models\VersiTarif;
use App\Notifications\CaterMisreadReportNotification;
use App\Notifications\CaterPaymentErrorNotification;
use App\Notifications\SetoranPartialAlertNotification;
use App\Services\CaterCashLedgerService;
use App\Services\QrisDynamicService;
use Carbon\Carbon;
use Illuminate\Database\Seeder;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Notification;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;

/**
 * Seeder Data UAT / Demo Lengkap KP-SPAMS Tirta Tama (SiTirta):
 * - 450 Pelanggan dibagi merata (75 per jalur) ke 6 Jalur:
 *   01 Lavender, 02 Kamboja, 03 Terate, 04 Melati, 05 Anggrek, 06 Reflesia
 * - Status pelanggan realistis: 430 Aktif, 12 Putus Sementara (8 masih menunggak), 8 Nonaktif
 * - 12 Periode Pencatatan terakhir (11 ditutup + 1 aktif dibuka)
 * - Data pembacaan meter 12 bulan terakhir + 12 file foto dummy meter air JPEG (hemat disk)
 * - Data tagihan & kelompok pelanggan menunggak (1 bln, 2 bln, 3 bln, 4 bln -> badge Butuh Tindakan)
 * - Pembayaran multi-kanal (Tunai Cater, Tunai Bendahara, Cashless QRIS)
 * - Setoran Cater FIFO 12 bulan (penuh & parsial -> badge Tercukupi, Sebagian, Belum, Diajukan Revisi)
 * - Transaksi Cashless QRIS (settlement + log listener, pending + QRIS dinamis aktif, cancel, expire)
 * - Jejak Koreksi (salah catat meter, salah input bayar, revisi setoran, pengajuan putus sementara) & Notifikasi
 *
 * Aman dijalankan di database produksi: TIDAK menghapus akun users, roles, role_user,
 * personal_access_tokens, maupun konfigurasi system_settings (QRIS statis, secret listener, TTD).
 */
class DemoUatDataSeeder extends Seeder
{
    public const JALUR_SPECS = [
        ['kode' => '01', 'nama' => 'Lavender', 'count' => 75, 'blok' => 'Blok A–B'],
        ['kode' => '02', 'nama' => 'Kamboja',  'count' => 75, 'blok' => 'Blok C–D'],
        ['kode' => '03', 'nama' => 'Terate',   'count' => 75, 'blok' => 'Blok E–F'],
        ['kode' => '04', 'nama' => 'Melati',   'count' => 75, 'blok' => 'Blok G–H'],
        ['kode' => '05', 'nama' => 'Anggrek',  'count' => 75, 'blok' => 'Blok I–J'],
        ['kode' => '06', 'nama' => 'Reflesia', 'count' => 75, 'blok' => 'Blok K–L'],
    ];

    public function run(): void
    {
        DB::connection()->disableQueryLog();
        $now = now();
        $ledgerService = app(CaterCashLedgerService::class);
        $qrisService = app(QrisDynamicService::class);

        // 1. Pastikan roles, user dasar, golongan, dan tarif aktif tersedia (tanpa menimpa user/setting eksisting)
        [$adminUser, $bendaharaUser, $pimpinanUser, $caterUsers] = $this->ensureBaseRolesAndUsers();
        [$golongans, $tarifsByGolId] = $this->ensureGolonganAndTarif($adminUser, $pimpinanUser);

        // 2. Generate 12 foto dummy meter air JPEG di storage/app/public/meter-photos/dummy/
        $dummyPhotos = $this->ensureDummyMeterPhotos();

        // 3. Bersihkan tabel operasional lama (users, roles, role_user, system_settings, tokens TETAP AMAN)
        $this->resetOperationalTables();

        // 4. Buat 6 Jalur & bagi penugasan secara seimbang ke seluruh akun Cater aktif
        [$jalurs, $jalurCaterMap] = $this->seedJalursAndAssignments($caterUsers, $now);

        // 5. Buat 12 Periode Pencatatan terakhir (11 ditutup + 1 bulan berjalan dibuka & aktif)
        $periods = $this->seedTwelvePeriods($adminUser, $now);

        // 6. Seed 450 Pelanggan (75 per jalur) dengan nama khas Indonesia & status realistis
        $customerProfiles = $this->seedCustomers450($jalurs, $golongans, $periods, $now);

        // 7. Seed Pembacaan Meter + Foto Dummy + Tagihan + Pembayaran untuk 12 bulan terakhir
        $opsSummary = $this->seedReadingsBillsAndPayments(
            $customerProfiles,
            $jalurCaterMap,
            $tarifsByGolId,
            $periods,
            $dummyPhotos,
            $bendaharaUser,
            $now,
        );

        // 8. Seed Setoran Cater 12 bulan (FIFO + Smallest-First: penuh, parsial, sisa periode sebelumnya)
        $setoranSummary = $this->seedSetoranCaterHistory(
            $caterUsers,
            $bendaharaUser,
            $pimpinanUser,
            $periods,
            $ledgerService,
            $now,
        );

        // 9. Seed Transaksi Cashless QRIS (settlement + log listener, pending + QRIS dinamis, cancel, expire)
        $this->seedCashlessQrisTransactions(
            $qrisService,
            $bendaharaUser,
            $periods[11]['periode'],
            $opsSummary['midtrans_payments'],
            $opsSummary['unpaid_current_tagihan_ids'],
            $now,
        );

        // 10. Seed Jejak Koreksi & Notifikasi In-App agar fitur persetujuan & notifikasi klik-langsung teruji
        $this->seedKoreksiAndNotifications(
            $adminUser,
            $bendaharaUser,
            $pimpinanUser,
            $caterUsers,
            $periods[11]['periode'],
            $setoranSummary['revision_target_setoran_id'],
            $opsSummary['arrears_4m_pelanggan_ids'],
        );

        if ($this->command) {
            $this->command->info(sprintf(
                'DemoUatDataSeeder selesai: %d pelanggan (6 jalur), %d periode, %d pembacaan meter + foto dummy, %d tagihan, %d pembayaran, %d setoran.',
                Pelanggan::count(),
                PeriodePencatatan::count(),
                PembacaanMeter::count(),
                Tagihan::count(),
                Pembayaran::count(),
                SetoranCater::count(),
            ));
        }
    }

    /**
     * @return array{0: User, 1: User, 2: User, 3: \Illuminate\Support\Collection<int, User>}
     */
    private function ensureBaseRolesAndUsers(): array
    {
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

        $defaultPass = env('SEED_DEFAULT_PASSWORD', 'TirtaTama2026!');

        $ensureUser = static function (string $username, string $name, string $email, string $roleName) use ($roles, $defaultPass): User {
            $user = User::firstOrCreate(
                ['username' => $username],
                [
                    'role_id' => $roles[$roleName]->id,
                    'name' => $name,
                    'email' => $email,
                    'password' => Hash::make($defaultPass),
                    'is_active' => true,
                ]
            );
            $user->roles()->syncWithoutDetaching([$roles[$roleName]->id]);
            return $user;
        };

        $adminUser = User::withRole(Role::ADMIN)->where('is_active', true)->orderBy('id')->first()
            ?? $ensureUser('admin1', 'Sukur', 'admin1@tirtatama.local', Role::ADMIN);

        $bendaharaUser = User::withRole(Role::BENDAHARA)->where('is_active', true)->orderBy('id')->first()
            ?? $ensureUser('bendahara', 'Abdul Shomad Nawawi', 'bendahara@tirtatama.local', Role::BENDAHARA);

        $pimpinanUser = User::withRole(Role::PIMPINAN)->where('is_active', true)->orderBy('id')->first()
            ?? $ensureUser('pimpinan', 'Gunadi', 'pimpinan@tirtatama.local', Role::PIMPINAN);

        $caterUsers = User::withRole(Role::CATER)->where('is_active', true)->orderBy('id')->get();
        if ($caterUsers->isEmpty()) {
            $caterUsers = collect([
                $ensureUser('cater1', 'Sugiyanto', 'cater1@tirtatama.local', Role::CATER),
                $ensureUser('cater2', 'Mai Harianto', 'cater2@tirtatama.local', Role::CATER),
                $ensureUser('cater3', 'Saudin', 'cater3@tirtatama.local', Role::CATER),
            ]);
        }

        return [$adminUser, $bendaharaUser, $pimpinanUser, $caterUsers];
    }

    /**
     * @return array{0: array<string, Golongan>, 1: array<int, VersiTarif>}
     */
    private function ensureGolonganAndTarif(User $adminUser, User $pimpinanUser): array
    {
        $golSpec = [
            ['kode' => 'RT',  'nama' => 'Rumah Tangga',    'tarif' => 2500, 'abodemen' => 5000],
            ['kode' => 'USH', 'nama' => 'Usaha / Niaga',   'tarif' => 4000, 'abodemen' => 5000],
            ['kode' => 'SOS', 'nama' => 'Sosial / Ibadah', 'tarif' => 1500, 'abodemen' => 5000],
        ];

        $golongans = [];
        $tarifsByGolId = [];

        foreach ($golSpec as $gs) {
            $gol = Golongan::firstOrCreate(
                ['kode_golongan' => $gs['kode']],
                ['nama_golongan' => $gs['nama'], 'deskripsi' => 'Golongan ' . $gs['nama']]
            );
            $golongans[$gs['kode']] = $gol;

            $tarif = VersiTarif::where('golongan_id', $gol->id)->where('status', 'aktif')->latest('nomor_versi')->first();
            if (! $tarif) {
                $tarif = VersiTarif::firstOrCreate(
                    ['golongan_id' => $gol->id, 'nomor_versi' => 1],
                    [
                        'tarif_per_m3' => $gs['tarif'],
                        'biaya_abodemen' => $gs['abodemen'],
                        'biaya_admin' => 0,
                        'denda_keterlambatan' => 0,
                        'subsidi' => 0,
                        'berlaku_mulai' => now()->subYear()->startOfMonth()->toDateString(),
                        'status' => 'aktif',
                        'diajukan_oleh' => $adminUser->id,
                        'disetujui_oleh' => $pimpinanUser->id,
                        'catatan_persetujuan' => 'Tarif resmi aktif KP-SPAMS Tirta Tama.',
                    ]
                );
                if ($tarif->status !== 'aktif') {
                    $tarif->update(['status' => 'aktif']);
                }
            }
            $tarifsByGolId[$gol->id] = $tarif;
        }

        return [$golongans, $tarifsByGolId];
    }

    /**
     * Membuat 12 berkas foto meter air dummy JPEG yang ringan (~10-14 KB/file) di disk public
     * sehingga ribuan pembacaan meter tetap menampilkan gambar realistis tanpa membebani storage.
     *
     * @return list<array{path: string, size_kb: int}>
     */
    private function ensureDummyMeterPhotos(): array
    {
        $disk = Storage::disk('public');
        $dir = 'meter-photos/dummy';
        if (! $disk->exists($dir)) {
            $disk->makeDirectory($dir);
        }

        $photos = [];
        $sampleReadings = [
            '00124', '00158', '00192', '00237', '00281', '00319',
            '00365', '00412', '00478', '00523', '00589', '00641',
        ];

        foreach ($sampleReadings as $idx => $digits) {
            $relPath = sprintf('%s/meter_%02d.jpg', $dir, $idx + 1);
            $absPath = $disk->path($relPath);

            if (! is_file($absPath) || filesize($absPath) < 512) {
                $this->generateMeterImageFile($absPath, $digits, $idx + 1);
            }

            $sizeBytes = is_file($absPath) ? (int) filesize($absPath) : 12288;
            $photos[] = [
                'path' => $relPath,
                'size_kb' => max(1, (int) round($sizeBytes / 1024)),
            ];
        }

        return $photos;
    }

    private function generateMeterImageFile(string $absPath, string $digits, int $variant): void
    {
        $parent = dirname($absPath);
        if (! is_dir($parent)) {
            @mkdir($parent, 0775, true);
        }

        if (! function_exists('imagecreatetruecolor')) {
            // Minimal valid 1x1 JPEG fallback jika ekstensi GD tidak aktif
            $minimalJpg = base64_decode(
                '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/'
                . 'wAALCAABAAEBAREA/8QAFAABAAAAAAAAAAAAAAAAAAAACf/EABQQAQAAAAAAAAAAAAAAAAAAAAD/2gAIAQEAAD8AVN//2Q=='
            );
            file_put_contents($absPath, $minimalJpg ?: '');
            return;
        }

        $w = 480;
        $h = 360;
        $img = imagecreatetruecolor($w, $h);
        if ($img === false) {
            return;
        }

        // Latar belakang beton/tanah lembut
        $bg = imagecolorallocate($img, 224 + ($variant % 12), 232, 240);
        imagefilledrectangle($img, 0, 0, $w, $h, $bg);

        // Badan luar meteran air (biru khas PDAM/SPAMS)
        $cx = 240;
        $cy = 172;
        $navy = imagecolorallocate($img, 14, 74, 148);
        $blueRing = imagecolorallocate($img, 25, 118, 210);
        $brass = imagecolorallocate($img, 178, 134, 52);
        $white = imagecolorallocate($img, 250, 252, 255);
        $lightGray = imagecolorallocate($img, 203, 213, 225);
        $darkText = imagecolorallocate($img, 24, 34, 48);
        $counterBg = imagecolorallocate($img, 18, 24, 32);
        $red = imagecolorallocate($img, 217, 45, 32);
        $muted = imagecolorallocate($img, 100, 116, 139);

        // Konektor pipa kiri-kanan
        imagefilledrectangle($img, 30, $cy - 26, 105, $cy + 26, $brass);
        imagefilledrectangle($img, 375, $cy - 26, 450, $cy + 26, $brass);

        // Cincin housing meter air
        imagefilledellipse($img, $cx, $cy, 276, 276, $navy);
        imagefilledellipse($img, $cx, $cy, 254, 254, $blueRing);
        imagefilledellipse($img, $cx, $cy, 220, 220, $white);
        imageellipse($img, $cx, $cy, 220, 220, $lightGray);

        // Header label di dial
        imagestring($img, 3, $cx - 64, $cy - 80, 'KP-SPAMS TIRTA TAMA', $navy);
        imagestring($img, 2, $cx - 38, $cy - 62, 'SNI WATER METER', $muted);

        // Kotak angka odometer stan meter (hitam + digit putih + digit desimal merah)
        $boxX1 = $cx - 78;
        $boxY1 = $cy - 34;
        $boxX2 = $cx + 78;
        $boxY2 = $cy + 2;
        imagefilledrectangle($img, $boxX1, $boxY1, $boxX2, $boxY2, $counterBg);
        imagerectangle($img, $boxX1, $boxY1, $boxX2, $boxY2, $navy);

        for ($i = 0; $i < 5; $i++) {
            $cellX = $boxX1 + 6 + ($i * 26);
            $digit = $digits[$i] ?? '0';
            imagestring($img, 5, $cellX + 7, $boxY1 + 10, $digit, $white);
            if ($i < 4) {
                imageline($img, $cellX + 24, $boxY1 + 3, $cellX + 24, $boxY2 - 3, $muted);
            }
        }
        // Kotak merah satuan desimal
        imagefilledrectangle($img, $boxX2 - 22, $boxY1 + 2, $boxX2 - 2, $boxY2 - 2, $red);
        imagestring($img, 5, $boxX2 - 16, $boxY1 + 10, (string) ($variant % 10), $white);

        // Label m3
        imagestring($img, 3, $cx + 56, $cy + 10, 'm3', $darkText);

        // 3 sub-dial kecil dengan jarum merah
        $subCenters = [[$cx - 46, $cy + 48], [$cx, $cy + 62], [$cx + 46, $cy + 48]];
        foreach ($subCenters as $sIdx => [$sx, $sy]) {
            imagefilledellipse($img, $sx, $sy, 32, 32, $white);
            imageellipse($img, $sx, $sy, 32, 32, $muted);
            $angle = deg2rad((($variant * 47) + ($sIdx * 115)) % 360);
            $nx = (int) round($sx + cos($angle) * 11);
            $ny = (int) round($sy + sin($angle) * 11);
            imageline($img, $sx, $sy, $nx, $ny, $red);
            imagefilledellipse($img, $sx, $sy, 5, 5, $red);
        }

        // Footer watermark info dummy
        imagefilledrectangle($img, 0, $h - 34, $w, $h, $navy);
        imagestring($img, 3, 16, $h - 24, sprintf('FOTO DUMMY UAT #%02d  |  STAN %s m3', $variant, $digits), $white);

        imagejpeg($img, $absPath, 78);
        imagedestroy($img);
    }

    private function resetOperationalTables(): void
    {
        Schema::disableForeignKeyConstraints();
        try {
            $tables = [
                'notifications',
                'jejak_koreksi',
                'transaksi_payment_gateway',
                'setoran_cater_alokasi',
                'pembayaran',
                'setoran_cater',
                'tagihan',
                'foto_meter',
                'pembacaan_meter',
                'periode_pencatatan',
                'pelanggan',
                'penugasan_cater',
                'jalur',
            ];

            foreach ($tables as $table) {
                if (Schema::hasTable($table)) {
                    DB::table($table)->delete();
                }
            }
        } finally {
            Schema::enableForeignKeyConstraints();
        }
    }

    /**
     * @param  \Illuminate\Support\Collection<int, User>  $caterUsers
     * @return array{0: array<string, Jalur>, 1: array<int, int>}
     */
    private function seedJalursAndAssignments($caterUsers, Carbon $now): array
    {
        $jalurs = [];
        $jalurCaterMap = [];
        $caterList = $caterUsers->values();
        $caterCount = max(1, $caterList->count());
        $totalJalurs = count(self::JALUR_SPECS);

        // Distribusikan 6 jalur secara berurutan & seimbang ke semua akun Cater aktif
        $basePerCater = intdiv($totalJalurs, $caterCount);
        $extra = $totalJalurs % $caterCount;

        $assignmentOwner = [];
        $cursor = 0;
        for ($cIdx = 0; $cIdx < $caterCount && $cursor < $totalJalurs; $cIdx++) {
            $take = $basePerCater + ($cIdx < $extra ? 1 : 0);
            for ($k = 0; $k < $take && $cursor < $totalJalurs; $k++) {
                $assignmentOwner[$cursor] = $caterList[$cIdx];
                $cursor++;
            }
        }

        $startDate = $now->copy()->subMonths(14)->startOfMonth()->toDateString();

        foreach (self::JALUR_SPECS as $jIdx => $spec) {
            $jalur = Jalur::create([
                'kode_jalur' => $spec['kode'],
                'nama_jalur' => $spec['nama'],
                'deskripsi' => sprintf('Jalur %s — %s (%s, Desa Tanjung Makmur)', $spec['kode'], $spec['nama'], $spec['blok']),
                'is_active' => true,
            ]);
            $jalurs[$spec['kode']] = $jalur;

            /** @var User $owner */
            $owner = $assignmentOwner[$jIdx] ?? $caterList[0];
            PenugasanCater::create([
                'user_id' => $owner->id,
                'jalur_id' => $jalur->id,
                'tanggal_mulai' => $startDate,
                'is_active' => true,
            ]);
            $jalurCaterMap[$jalur->id] = (int) $owner->id;
        }

        return [$jalurs, $jalurCaterMap];
    }

    /**
     * @return list<array{index: int, periode: string, start: Carbon, end: Carbon, is_active: bool}>
     */
    private function seedTwelvePeriods(User $adminUser, Carbon $now): array
    {
        $periods = [];
        $baseMonth = $now->copy()->startOfMonth();

        for ($i = 0; $i < 12; $i++) {
            $monthsAgo = 11 - $i;
            $start = $baseMonth->copy()->subMonths($monthsAgo)->startOfMonth();
            $end = $start->copy()->endOfMonth();
            $periodeStr = $start->format('Y-m');
            $isActive = ($i === 11);

            PeriodePencatatan::create([
                'periode' => $periodeStr,
                'tanggal_mulai' => $start->toDateString(),
                'tanggal_selesai' => $end->toDateString(),
                'jatuh_tempo_hari' => 25,
                'status' => $isActive ? 'dibuka' : 'ditutup',
                'is_aktif' => $isActive,
                'catatan' => $isActive
                    ? 'Periode pencatatan meter aktif bulan berjalan.'
                    : 'Periode pencatatan historis (ditutup).',
                'diatur_oleh' => $adminUser->id,
            ]);

            $periods[] = [
                'index' => $i,
                'periode' => $periodeStr,
                'start' => $start,
                'end' => $end,
                'is_active' => $isActive,
            ];
        }

        return $periods;
    }

    /**
     * @param  array<string, Jalur>  $jalurs
     * @param  array<string, Golongan>  $golongans
     * @param  list<array{index: int, periode: string, start: Carbon, end: Carbon, is_active: bool}>  $periods
     * @return list<array{
     *   id: int, nomor_id: string, jalur_id: int, jalur_idx: int, seq: int,
     *   golongan_id: int, gol_kode: string, status: string, stan_awal: int,
     *   cohort: string, start_month_idx: int, end_month_idx: int
     * }>
     */
    private function seedCustomers450(array $jalurs, array $golongans, array $periods, Carbon $now): array
    {
        $rows = [];
        $metaByNomorId = [];
        $globalIdx = 0;

        foreach (self::JALUR_SPECS as $jIdx => $spec) {
            $jalur = $jalurs[$spec['kode']];
            $usedSuffixes = [];

            // Total 430 aktif, 12 putus_sementara (2/jalur), 8 nonaktif (2 pada jalur 05 & 06, 1 pada jalur 01..04)
            $nonaktifCount = $jIdx >= 4 ? 2 : 1;
            $putusCount = 2;
            $aktifMaxSeq = $spec['count'] - $putusCount - $nonaktifCount; // 72 untuk jalur 01..04, 71 untuk jalur 05..06

            for ($seq = 1; $seq <= $spec['count']; $seq++) {
                // ID berpola 6 digit: <2 digit kode_jalur><4 digit deterministik unik 1000..9999>
                $suffix = 1000 + ((($jIdx * 1307) + ($seq * 113) + 211) % 8999);
                while (isset($usedSuffixes[$suffix])) {
                    $suffix = 1000 + (($suffix - 999) % 8999);
                }
                $usedSuffixes[$suffix] = true;
                $nomorId = str_pad($spec['kode'], 2, '0', STR_PAD_LEFT) . (string) $suffix;

                // Distribusi golongan: ~80% RT, ~12% USH, ~8% SOS
                if ($seq % 13 === 0) {
                    $golKode = 'SOS';
                } elseif ($seq % 8 === 0) {
                    $golKode = 'USH';
                } else {
                    $golKode = 'RT';
                }

                // Tentukan status & cohort uji fungsional
                if ($seq <= $aktifMaxSeq) {
                    $status = 'aktif';
                    if ($seq <= 3) {
                        $cohort = 'arrears_4m'; // 18 plg menunggak 4 bln berturut-turut -> Butuh Tindakan
                    } elseif ($seq <= 5) {
                        $cohort = 'arrears_3m'; // 12 plg menunggak 3 bln berturut-turut -> Butuh Tindakan
                    } elseif ($seq <= 9) {
                        $cohort = 'arrears_2m'; // 24 plg menunggak 2 bln
                    } elseif ($seq <= 17) {
                        $cohort = 'arrears_1m'; // 48 plg menunggak bulan aktif
                    } elseif ($seq <= 49) {
                        $cohort = 'current_paid'; // 192 plg tercatat & sudah bayar bulan aktif
                    } else {
                        $cohort = 'current_unrecorded'; // 136 plg belum dicatat bulan aktif
                    }
                } elseif ($seq <= $aktifMaxSeq + $putusCount) {
                    $status = 'putus_sementara';
                    $putusPos = $seq - $aktifMaxSeq; // 1 atau 2
                    // 8 dari 12 pelanggan putus_sementara masih punya tunggakan tersisa (untuk uji portal)
                    $cohort = ($putusPos === 1 || $jIdx < 2) ? 'putus_arrears' : 'putus_settled';
                } else {
                    $status = 'nonaktif';
                    $cohort = 'nonaktif';
                }

                // Tanggal bergabung: mayoritas > 12 bulan lalu; 10 pelanggan aktif per jalur bergabung bertahap di 11 bulan terakhir
                $startMonthIdx = 0;
                if ($status === 'aktif' && $seq >= 56 && $seq <= 65) {
                    $startMonthIdx = (($seq - 56) + $jIdx) % 11; // 0..10
                    $joinedDate = $periods[$startMonthIdx]['start']->copy()->addDays(2 + ($seq % 15))->toDateString();
                } else {
                    $monthsBeforeWindow = 1 + (($globalIdx * 3) % 14); // 13..26 bulan lalu
                    $joinedDate = $periods[0]['start']->copy()->subMonths($monthsBeforeWindow)->addDays(($seq % 20))->toDateString();
                }

                $endMonthIdx = match ($cohort) {
                    'current_unrecorded' => 10, // Bulan ke-12 sengaja belum dicatat
                    'putus_arrears', 'putus_settled' => 9, // Diputus setelah bulan ke-10
                    'nonaktif' => 7, // Nonaktif setelah bulan ke-8
                    default => 11,
                };

                $stanAwal = 40 + (($globalIdx * 11) % 180);
                $rt = str_pad((string) (($seq % 6) + 1), 3, '0', STR_PAD_LEFT);
                $rw = str_pad((string) ($jIdx + 1), 3, '0', STR_PAD_LEFT);

                $rows[] = [
                    'nomor_id_pelanggan' => $nomorId,
                    'nomor_meter' => 'WM-' . $nomorId,
                    'jalur_id' => $jalur->id,
                    'urutan_jalur' => $seq,
                    'golongan_id' => $golongans[$golKode]->id,
                    'nama_lengkap' => IndonesianCustomerNameSeeder::nameForIndex($globalIdx),
                    'alamat' => sprintf('Jl. %s No. %d RT %s/RW %s, Dusun Setia Tama', $spec['nama'], $seq, $rt, $rw),
                    'nomor_telepon' => sprintf('0812%02d%06d', (int) $spec['kode'], $seq),
                    'stan_awal' => $stanAwal,
                    'status' => $status,
                    'tanggal_bergabung' => $joinedDate,
                    'created_at' => $now,
                    'updated_at' => $now,
                ];

                $metaByNomorId[$nomorId] = [
                    'nomor_id' => $nomorId,
                    'jalur_id' => $jalur->id,
                    'jalur_idx' => $jIdx,
                    'seq' => $seq,
                    'golongan_id' => $golongans[$golKode]->id,
                    'gol_kode' => $golKode,
                    'status' => $status,
                    'stan_awal' => $stanAwal,
                    'cohort' => $cohort,
                    'start_month_idx' => $startMonthIdx,
                    'end_month_idx' => $endMonthIdx,
                ];

                $globalIdx++;
            }
        }

        foreach (array_chunk($rows, 150) as $chunk) {
            DB::table('pelanggan')->insert($chunk);
        }

        $idMap = DB::table('pelanggan')->pluck('id', 'nomor_id_pelanggan')->all();
        $profiles = [];
        foreach ($metaByNomorId as $nomorId => $meta) {
            $meta['id'] = (int) $idMap[$nomorId];
            $profiles[] = $meta;
        }

        return $profiles;
    }

    /**
     * @param  list<array<string, mixed>>  $customerProfiles
     * @param  array<int, int>  $jalurCaterMap
     * @param  array<int, VersiTarif>  $tarifsByGolId
     * @param  list<array{index: int, periode: string, start: Carbon, end: Carbon, is_active: bool}>  $periods
     * @param  list<array{path: string, size_kb: int}>  $dummyPhotos
     * @return array{
     *   midtrans_payments: list<array{pembayaran_id: int, tagihan_id: int, nominal: int, periode: string, tanggal_bayar: string, nomor_id: string}>,
     *   unpaid_current_tagihan_ids: list<int>,
     *   arrears_4m_pelanggan_ids: list<int>
     * }
     */
    private function seedReadingsBillsAndPayments(
        array $customerProfiles,
        array $jalurCaterMap,
        array $tarifsByGolId,
        array $periods,
        array $dummyPhotos,
        User $bendaharaUser,
        Carbon $now,
    ): array {
        $readingRows = [];
        $readingMeta = []; // key "pelanggan_id|periode" => meta untuk foto & tagihan
        $arrears4mPelangganIds = [];

        foreach ($customerProfiles as $c) {
            if ($c['cohort'] === 'arrears_4m') {
                $arrears4mPelangganIds[] = $c['id'];
            }

            $caterId = $jalurCaterMap[$c['jalur_id']];
            $runningStan = $c['stan_awal'];

            for ($mIdx = $c['start_month_idx']; $mIdx <= $c['end_month_idx']; $mIdx++) {
                $p = $periods[$mIdx];

                // Pemakaian realistis berdasarkan golongan + sedikit tren musiman
                $seasonalBoost = in_array((int) $p['start']->month, [6, 7, 8, 9], true) ? 3 : 0;
                $seedHash = ($c['id'] * 31 + $mIdx * 17 + $c['jalur_idx'] * 7);
                $usage = match ($c['gol_kode']) {
                    'USH' => 18 + ($seedHash % 28) + $seasonalBoost,
                    'SOS' => 6 + ($seedHash % 12) + intdiv($seasonalBoost, 2),
                    default => 8 + ($seedHash % 19) + $seasonalBoost,
                };

                $stanLalu = $runningStan;
                $stanKini = $stanLalu + $usage;
                $runningStan = $stanKini;

                $dayOfMonth = min(22, 3 + (($c['seq'] + $mIdx * 2) % 18));
                $readAt = $p['start']->copy()->addDays($dayOfMonth - 1)->setTime(8 + ($c['seq'] % 8), ($c['seq'] * 7) % 60, 0);
                if ($readAt->greaterThan($now)) {
                    $readAt = $now->copy()->subHours(2 + ($c['seq'] % 12));
                }

                $readAtStr = $readAt->format('Y-m-d H:i:s');
                $readingRows[] = [
                    'client_submission_id' => (string) Str::uuid(),
                    'pelanggan_id' => $c['id'],
                    'cater_id' => $caterId,
                    'periode' => $p['periode'],
                    'tanggal_baca' => $readAtStr,
                    'stan_lalu' => $stanLalu,
                    'stan_kini' => $stanKini,
                    'pemakaian_m3' => $usage,
                    'tipe_pembacaan' => 'normal',
                    'catatan_pengecualian' => null,
                    'status_validasi' => 'tervalidasi',
                    'created_at' => $readAtStr,
                    'updated_at' => $readAtStr,
                ];

                $photoSpec = $dummyPhotos[($c['id'] + $mIdx) % count($dummyPhotos)];

                // Tentukan apakah tagihan bulan ini tetap 'belum_bayar' atau dibayar
                $isUnpaid = match ($c['cohort']) {
                    'arrears_4m' => $mIdx >= 8, // 4 bulan berturut-turut (8, 9, 10, 11)
                    'arrears_3m' => $mIdx >= 9, // 3 bulan berturut-turut (9, 10, 11)
                    'arrears_2m' => $mIdx >= 10, // 2 bulan berturut-turut (10, 11)
                    'arrears_1m' => $mIdx === 11, // bulan aktif
                    'putus_arrears' => $mIdx >= 7, // 3 bulan tunggakan (7, 8, 9) sebelum diputus
                    default => false,
                };

                $readingMeta[$c['id'] . '|' . $p['periode']] = [
                    'pelanggan_id' => $c['id'],
                    'nomor_id' => $c['nomor_id'],
                    'cater_id' => $caterId,
                    'golongan_id' => $c['golongan_id'],
                    'periode' => $p['periode'],
                    'm_idx' => $mIdx,
                    'usage' => $usage,
                    'read_at' => $readAt,
                    'photo_path' => $photoSpec['path'],
                    'photo_size_kb' => $photoSpec['size_kb'],
                    'is_unpaid' => $isUnpaid,
                    'seq' => $c['seq'],
                    'jalur_idx' => $c['jalur_idx'],
                ];
            }
        }

        // Bulk insert pembacaan_meter
        foreach (array_chunk($readingRows, 500) as $chunk) {
            DB::table('pembacaan_meter')->insert($chunk);
        }

        // Ambil ID pembacaan_meter untuk foto_meter & tagihan
        $readingIdMap = [];
        DB::table('pembacaan_meter')
            ->select('id', 'pelanggan_id', 'periode')
            ->orderBy('id')
            ->chunk(1000, function ($rows) use (&$readingIdMap): void {
                foreach ($rows as $row) {
                    $readingIdMap[$row->pelanggan_id . '|' . $row->periode] = (int) $row->id;
                }
            });

        $fotoRows = [];
        $tagihanRows = [];
        $tagihanPayPlan = []; // nomor_tagihan => plan pembayaran

        foreach ($readingMeta as $key => $meta) {
            $readingId = $readingIdMap[$key];
            $readAtStr = $meta['read_at']->format('Y-m-d H:i:s');

            $fotoRows[] = [
                'pembacaan_meter_id' => $readingId,
                'file_path' => $meta['photo_path'],
                'file_size_kb' => $meta['photo_size_kb'],
                'status_upload' => 'uploaded',
                'uploaded_at' => $readAtStr,
                'created_at' => $readAtStr,
                'updated_at' => $readAtStr,
            ];

            /** @var VersiTarif $tarif */
            $tarif = $tarifsByGolId[$meta['golongan_id']];
            $biayaPemakaian = $meta['usage'] * (int) $tarif->tarif_per_m3;
            $biayaAbodemen = (int) $tarif->biaya_abodemen;
            $biayaTambahan = (int) $tarif->biaya_admin;
            $subsidi = (int) $tarif->subsidi;
            $totalTagihan = max(0, $biayaPemakaian + $biayaAbodemen + $biayaTambahan - $subsidi);

            $nomorTagihan = sprintf('TGH-%s-%s', str_replace('-', '', $meta['periode']), $meta['nomor_id']);
            $jatuhTempo = Carbon::createFromFormat('Y-m', $meta['periode'])->day(25)->toDateString();

            // Tentukan kanal bayar jika lunas
            $kanal = null;
            if (! $meta['is_unpaid']) {
                $bucket = ($meta['pelanggan_id'] + $meta['m_idx'] * 3) % 20;
                if ($bucket < 13) {
                    $kanal = 'tunai_cater'; // 65%
                } elseif ($bucket < 17) {
                    $kanal = 'tunai_bendahara'; // 20%
                } else {
                    $kanal = 'midtrans'; // 15% Cashless QRIS
                }
            }

            $tagihanStatus = match (true) {
                $meta['is_unpaid'] => 'belum_bayar',
                $kanal === 'tunai_cater' => 'menunggu_verifikasi_setoran', // akan di-upgrade ke 'lunas' oleh syncPeriodPaymentCoverage saat setoran disimulasikan
                default => 'lunas',
            };

            $tagihanRows[] = [
                'nomor_tagihan' => $nomorTagihan,
                'pelanggan_id' => $meta['pelanggan_id'],
                'pembacaan_meter_id' => $readingId,
                'versi_tarif_id' => $tarif->id,
                'periode' => $meta['periode'],
                'pemakaian_m3' => $meta['usage'],
                'tarif_per_m3_snapshot' => (int) $tarif->tarif_per_m3,
                'biaya_pemakaian' => $biayaPemakaian,
                'biaya_abodemen' => $biayaAbodemen,
                'biaya_tambahan' => $biayaTambahan,
                'subsidi' => $subsidi,
                'total_tagihan' => $totalTagihan,
                'status' => $tagihanStatus,
                'jatuh_tempo' => $jatuhTempo,
                'created_at' => $readAtStr,
                'updated_at' => $readAtStr,
            ];

            if (! $meta['is_unpaid'] && $kanal !== null) {
                $payAt = $meta['read_at']->copy()->addDays(1 + (($meta['seq'] + $meta['m_idx']) % 5));
                $monthEnd = Carbon::createFromFormat('Y-m', $meta['periode'])->endOfMonth()->setTime(17, 0, 0);
                if ($payAt->greaterThan($monthEnd)) {
                    $payAt = $monthEnd;
                }
                if ($payAt->greaterThan($now)) {
                    $payAt = $now->copy()->subMinutes(15 + ($meta['seq'] % 90));
                }

                $tagihanPayPlan[$nomorTagihan] = [
                    'kanal' => $kanal,
                    'nominal' => $totalTagihan,
                    'pay_at' => $payAt->format('Y-m-d H:i:s'),
                    'diterima_oleh' => match ($kanal) {
                        'tunai_cater' => $meta['cater_id'],
                        'tunai_bendahara' => $bendaharaUser->id,
                        default => null,
                    },
                    'periode' => $meta['periode'],
                    'nomor_id' => $meta['nomor_id'],
                    'm_idx' => $meta['m_idx'],
                ];
            }

            if (count($fotoRows) >= 500) {
                DB::table('foto_meter')->insert($fotoRows);
                $fotoRows = [];
            }
            if (count($tagihanRows) >= 500) {
                DB::table('tagihan')->insert($tagihanRows);
                $tagihanRows = [];
            }
        }

        if (! empty($fotoRows)) {
            DB::table('foto_meter')->insert($fotoRows);
            unset($fotoRows);
        }

        if (! empty($tagihanRows)) {
            DB::table('tagihan')->insert($tagihanRows);
            unset($tagihanRows);
        }
        unset($readingMeta, $readingIdMap);

        // Ambil ID tagihan untuk bulk insert pembayaran
        $tagihanIdMap = [];
        $unpaidCurrentTagihanIds = [];
        $currentPeriode = $periods[11]['periode'];

        DB::table('tagihan')
            ->select('id', 'nomor_tagihan', 'periode', 'status')
            ->orderBy('id')
            ->chunk(1000, function ($rows) use (&$tagihanIdMap, &$unpaidCurrentTagihanIds, $currentPeriode): void {
                foreach ($rows as $row) {
                    $tagihanIdMap[$row->nomor_tagihan] = (int) $row->id;
                    if ($row->periode === $currentPeriode && $row->status === 'belum_bayar') {
                        $unpaidCurrentTagihanIds[] = (int) $row->id;
                    }
                }
            });

        $paymentRows = [];
        $payCounter = 1;
        foreach ($tagihanPayPlan as $nomorTagihan => $plan) {
            $tagihanId = $tagihanIdMap[$nomorTagihan];
            $prefix = match ($plan['kanal']) {
                'tunai_cater' => 'KWC',
                'tunai_bendahara' => 'KWB',
                default => 'KWM',
            };
            $nomorBukti = sprintf('%s-%s-%05d', $prefix, str_replace('-', '', $plan['periode']), $payCounter++);
            $payAtStr = is_string($plan['pay_at']) ? $plan['pay_at'] : $plan['pay_at']->format('Y-m-d H:i:s');

            $paymentRows[] = [
                'client_submission_id' => $plan['kanal'] === 'tunai_cater' ? (string) Str::uuid() : null,
                'nomor_bukti' => $nomorBukti,
                'tagihan_id' => $tagihanId,
                'kanal_bayar' => $plan['kanal'],
                'nominal_bayar' => $plan['nominal'],
                'tanggal_bayar' => $payAtStr,
                'diterima_oleh' => $plan['diterima_oleh'],
                'status_dana' => $plan['kanal'] === 'tunai_cater' ? 'diterima_petugas' : 'masuk_kas',
                'setoran_cater_id' => null,
                'is_locked' => true,
                'created_at' => $payAtStr,
                'updated_at' => $payAtStr,
            ];

            if (count($paymentRows) >= 500) {
                DB::table('pembayaran')->insert($paymentRows);
                $paymentRows = [];
            }
        }

        if (! empty($paymentRows)) {
            DB::table('pembayaran')->insert($paymentRows);
            unset($paymentRows);
        }
        unset($tagihanPayPlan, $tagihanIdMap);

        // Ambil 20 pembayaran cashless terbaru untuk ditautkan ke TransaksiPaymentGateway
        $midtransPayments = DB::table('pembayaran')
            ->join('tagihan', 'tagihan.id', '=', 'pembayaran.tagihan_id')
            ->join('pelanggan', 'pelanggan.id', '=', 'tagihan.pelanggan_id')
            ->where('pembayaran.kanal_bayar', 'midtrans')
            ->orderByDesc('pembayaran.tanggal_bayar')
            ->limit(18)
            ->get([
                'pembayaran.id as pembayaran_id',
                'pembayaran.tagihan_id',
                'pembayaran.nominal_bayar as nominal',
                'pembayaran.tanggal_bayar',
                'tagihan.periode',
                'pelanggan.nomor_id_pelanggan as nomor_id',
            ])
            ->map(fn ($r) => [
                'pembayaran_id' => (int) $r->pembayaran_id,
                'tagihan_id' => (int) $r->tagihan_id,
                'nominal' => (int) $r->nominal,
                'periode' => (string) $r->periode,
                'tanggal_bayar' => (string) $r->tanggal_bayar,
                'nomor_id' => (string) $r->nomor_id,
            ])
            ->values()
            ->all();

        return [
            'midtrans_payments' => $midtransPayments,
            'unpaid_current_tagihan_ids' => $unpaidCurrentTagihanIds,
            'arrears_4m_pelanggan_ids' => $arrears4mPelangganIds,
        ];
    }

    /**
     * Mensimulasikan riwayat Setoran Cater FIFO 12 bulan per petugas:
     * - Bulan 1..10: 100% disetor penuh (masuk_kas)
     * - Bulan 11 (bulan lalu): Cater #1 & #2 setor parsial (~65%) -> memicu Sisa Periode Sebelumnya & badge Tercukupi/Sebagian/Belum
     * - Bulan 12 (bulan aktif): Cater #1 & #3 setor parsial (~40%), sisanya belum disetor -> siap uji verifikasi FIFO
     *
     * @param  \Illuminate\Support\Collection<int, User>  $caterUsers
     * @param  list<array{index: int, periode: string, start: Carbon, end: Carbon, is_active: bool}>  $periods
     * @return array{revision_target_setoran_id: int|null}
     */
    private function seedSetoranCaterHistory(
        $caterUsers,
        User $bendaharaUser,
        User $pimpinanUser,
        array $periods,
        CaterCashLedgerService $ledgerService,
        Carbon $now,
    ): array {
        $revisionTargetSetoranId = null;
        $partialAlertSent = false;

        foreach ($caterUsers->values() as $cIdx => $cater) {
            // Agregasi tunai_cater per periode untuk Cater ini
            $byPeriod = DB::table('pembayaran')
                ->join('tagihan', 'tagihan.id', '=', 'pembayaran.tagihan_id')
                ->where('pembayaran.diterima_oleh', $cater->id)
                ->where('pembayaran.kanal_bayar', 'tunai_cater')
                ->where('pembayaran.status_dana', '!=', 'dibatalkan')
                ->groupBy('tagihan.periode')
                ->selectRaw('tagihan.periode, COUNT(pembayaran.id) as tx_count, COALESCE(SUM(pembayaran.nominal_bayar), 0) as total_rp')
                ->get()
                ->keyBy('periode');

            $runningArrears = 0;

            foreach ($periods as $pIdx => $p) {
                $row = $byPeriod->get($p['periode']);
                if (! $row || (int) $row->total_rp <= 0) {
                    continue;
                }

                $periodTotal = (int) $row->total_rp;
                $txCount = (int) $row->tx_count;
                $totalOwed = $runningArrears + $periodTotal;

                // Tentukan proporsi setoran
                $depositAmount = 0;
                $catatan = 'Setoran rutin akhir periode ' . $p['periode'];

                if ($pIdx <= 9) {
                    // 10 bulan pertama: lunas 100%
                    $depositAmount = $periodTotal;
                } elseif ($pIdx === 10) {
                    // Bulan lalu: Cater #0 & #1 setor parsial ~65% agar Sisa Periode Sebelumnya & FIFO teruji
                    if ($cIdx <= 1) {
                        $depositAmount = (int) (floor(($periodTotal * 0.65) / 5000) * 5000);
                        $depositAmount = max(5000, min($periodTotal - 5000, $depositAmount));
                        $catatan = 'Setoran tahap 1 (sebagian) — sisa kas akan disetor bersama periode berikutnya.';
                    } else {
                        $depositAmount = $periodTotal;
                    }
                } else {
                    // Bulan berjalan (pIdx === 11): sebagian Cater sudah setor tahap 1 (~40%), sisanya belum setor
                    if ($cIdx % 2 === 0 && $runningArrears === 0 && $periodTotal >= 50000) {
                        $depositAmount = (int) (floor(($periodTotal * 0.40) / 5000) * 5000);
                        $depositAmount = max(5000, min($periodTotal - 5000, $depositAmount));
                        $catatan = 'Setoran tunai tahap 1 periode berjalan.';
                    } else {
                        $depositAmount = 0; // Masih dipegang petugas (diterima_petugas)
                    }
                }

                if ($depositAmount <= 0) {
                    $runningArrears = $totalOwed;
                    continue;
                }

                $sisaSesudah = max(0, $totalOwed - $depositAmount);
                $setorAt = $pIdx < 11
                    ? $p['end']->copy()->setTime(15, 30, 0)
                    : $now->copy()->subHours(5 + $cIdx);
                if ($setorAt->greaterThan($now)) {
                    $setorAt = $now->copy()->subHours(3);
                }

                $kodeSetoran = sprintf(
                    'STR-%s-%02d-%02d',
                    str_replace('-', '', $p['periode']),
                    $cater->id,
                    $pIdx + 1
                );

                $setoran = SetoranCater::create([
                    'kode_setoran' => $kodeSetoran,
                    'cater_id' => $cater->id,
                    'bendahara_id' => $bendaharaUser->id,
                    'periode' => $p['periode'],
                    'jumlah_transaksi' => $txCount,
                    'total_nominal_sistem' => $totalOwed,
                    'total_nominal_fisik' => $depositAmount,
                    'selisih' => $depositAmount - $totalOwed,
                    'sisa_sebelum_setor' => $totalOwed,
                    'sisa_sesudah_setor' => $sisaSesudah,
                    'mode_alokasi' => 'fifo',
                    'tanggal_serah_terima' => $setorAt,
                    'status' => $sisaSesudah === 0 ? 'masuk_kas' : 'parsial',
                    'catatan' => $catatan,
                    'created_at' => $setorAt,
                    'updated_at' => $setorAt,
                ]);

                SetoranCaterAlokasi::create([
                    'setoran_cater_id' => $setoran->id,
                    'periode' => $p['periode'],
                    'nominal_dialokasikan' => $depositAmount,
                    'status_periode_sesudah' => ($periodTotal - $depositAmount) <= 0 ? 'lunas' : 'parsial',
                    'created_at' => $setorAt,
                    'updated_at' => $setorAt,
                ]);

                $ledgerService->syncPeriodPaymentCoverage($cater->id, $p['periode'], $setoran->id);

                $runningArrears = $sisaSesudah;

                // Simpan 1 setoran bulan lalu sebagai target pengajuan revisi (badge Diajukan Revisi)
                if ($pIdx === 10 && $revisionTargetSetoranId === null) {
                    $revisionTargetSetoranId = (int) $setoran->id;
                }

                // Kirim 1 notifikasi SetoranPartialAlertNotification ke Pimpinan
                if ($sisaSesudah > 0 && ! $partialAlertSent) {
                    $pimpinanUsers = User::withRole(Role::PIMPINAN)->where('is_active', true)->get();
                    if ($pimpinanUsers->isNotEmpty()) {
                        Notification::send($pimpinanUsers, new SetoranPartialAlertNotification($setoran, $cater, $bendaharaUser));
                        $partialAlertSent = true;
                    }
                }
            }
        }

        return ['revision_target_setoran_id' => $revisionTargetSetoranId];
    }

    /**
     * @param  list<array{pembayaran_id: int, tagihan_id: int, nominal: int, periode: string, tanggal_bayar: string, nomor_id: string}>  $midtransPayments
     * @param  list<int>  $unpaidCurrentTagihanIds
     */
    private function seedCashlessQrisTransactions(
        QrisDynamicService $qrisService,
        User $bendaharaUser,
        string $currentPeriode,
        array $midtransPayments,
        array $unpaidCurrentTagihanIds,
        Carbon $now,
    ): void {
        $staticQris = AppSetting::getString(AppSetting::QRIS_STATIC_PAYLOAD) ?: QrisDynamicService::demoStaticQris();
        $merchantName = AppSetting::getString(AppSetting::QRIS_MERCHANT_NAME, 'KP-SPAMS TIRTA TAMA') ?: 'KP-SPAMS TIRTA TAMA';
        $merchantCity = AppSetting::getString(AppSetting::QRIS_MERCHANT_CITY, 'TANJUNG MAKMUR') ?: 'TANJUNG MAKMUR';

        $apps = [
            ['pkg' => 'id.dana', 'name' => 'DANA Bisnis'],
            ['pkg' => 'com.gojek.app', 'name' => 'GoPay Merchant'],
            ['pkg' => 'com.shopee.id', 'name' => 'ShopeePay'],
            ['pkg' => 'id.co.bri.brimo', 'name' => 'BRImo Merchant'],
        ];

        // 1. 18 transaksi SETTLEMENT (dengan log listener lengkap & sebagian konfirmasi manual Bendahara)
        foreach ($midtransPayments as $idx => $mp) {
            $uniqueCode = 111 + (($idx * 23) % 350);
            $grossAmount = $mp['nominal'] + $uniqueCode;
            $qrString = $qrisService->convertStaticToDynamic($staticQris, $grossAmount);
            $orderId = sprintf('QRIS-%s-%s-%02d', str_replace('-', '', $mp['periode']), $mp['nomor_id'], $idx + 1);
            $isManual = ($idx % 5 === 4);
            $app = $apps[$idx % count($apps)];
            $settledAt = Carbon::parse($mp['tanggal_bayar']);

            $meta = [
                'provider' => 'android_listener',
                'source' => $idx % 2 === 0 ? 'portal' : 'cater_qris',
                'base_amount' => $mp['nominal'],
                'unique_code' => $uniqueCode,
                'merchant_name' => $merchantName,
                'merchant_city' => $merchantCity,
                'settled_via' => $isManual ? 'manual_bendahara' : 'android_listener_webhook',
            ];

            if ($isManual) {
                $meta['confirmed_by'] = $bendaharaUser->name;
                $meta['manual_note'] = 'Cocok dengan mutasi QRIS rekening kas KP-SPAMS.';
            } else {
                $meta['listener_package'] = $app['pkg'];
                $meta['listener_app'] = $app['name'];
                $meta['listener_title'] = 'Pembayaran QRIS Masuk';
                $meta['listener_text'] = sprintf(
                    'Anda menerima dana masuk sebesar Rp %s via QRIS (%s).',
                    number_format($grossAmount, 0, ',', '.'),
                    $app['name']
                );
                $meta['listener_reference'] = sprintf('REF-QRIS-%s-%04d', $settledAt->format('Ymd'), 1000 + $idx);
                $meta['received_at'] = $settledAt->toIso8601String();
            }

            TransaksiPaymentGateway::create([
                'tagihan_id' => $mp['tagihan_id'],
                'batch_tagihan_ids' => [$mp['tagihan_id']],
                'pembayaran_id' => $mp['pembayaran_id'],
                'order_id' => $orderId,
                'payment_type' => 'qris_android_listener',
                'gross_amount' => $grossAmount,
                'qr_string' => $qrString,
                'transaction_status' => 'settlement',
                'idempotency_key' => hash('sha256', $orderId),
                'signature_verified' => true,
                'raw_webhook_payload' => $meta,
                'expired_at' => $settledAt->copy()->addMinutes(30),
                'settled_at' => $settledAt,
                'created_at' => $settledAt->copy()->subMinutes(4),
                'updated_at' => $settledAt,
            ]);
        }

        // 2. 4 transaksi PENDING aktif (siap diuji: tampil QRIS dinamis, Terima Pembayaran, Batalkan)
        $unpaidBills = Tagihan::with('pelanggan')
            ->whereIn('id', array_slice($unpaidCurrentTagihanIds, 0, 12))
            ->get();

        foreach ($unpaidBills->take(4)->values() as $idx => $bill) {
            $uniqueCode = 215 + ($idx * 37);
            $grossAmount = (int) $bill->total_tagihan + $uniqueCode;
            $qrString = $qrisService->convertStaticToDynamic($staticQris, $grossAmount);
            $orderId = sprintf('QRIS-PEND-%s-%02d', $bill->pelanggan->nomor_id_pelanggan, $idx + 1);

            TransaksiPaymentGateway::create([
                'tagihan_id' => $bill->id,
                'batch_tagihan_ids' => [$bill->id],
                'order_id' => $orderId,
                'payment_type' => 'qris_android_listener',
                'gross_amount' => $grossAmount,
                'qr_string' => $qrString,
                'transaction_status' => 'pending',
                'idempotency_key' => hash('sha256', $orderId),
                'signature_verified' => false,
                'raw_webhook_payload' => [
                    'provider' => 'android_listener',
                    'source' => $idx % 2 === 0 ? 'portal' : 'cater_qris',
                    'base_amount' => (int) $bill->total_tagihan,
                    'unique_code' => $uniqueCode,
                    'merchant_name' => $merchantName,
                    'merchant_city' => $merchantCity,
                ],
                'expired_at' => $now->copy()->addHours(12),
                'created_at' => $now->copy()->subMinutes(10 + ($idx * 5)),
                'updated_at' => $now->copy()->subMinutes(10 + ($idx * 5)),
            ]);
        }

        // 3. 3 transaksi CANCEL & 2 transaksi EXPIRE
        foreach ($unpaidBills->slice(4, 3)->values() as $idx => $bill) {
            $uniqueCode = 340 + ($idx * 19);
            $grossAmount = (int) $bill->total_tagihan + $uniqueCode;
            $orderId = sprintf('QRIS-CANC-%s-%02d', $bill->pelanggan->nomor_id_pelanggan, $idx + 1);

            TransaksiPaymentGateway::create([
                'tagihan_id' => $bill->id,
                'batch_tagihan_ids' => [$bill->id],
                'order_id' => $orderId,
                'payment_type' => 'qris_android_listener',
                'gross_amount' => $grossAmount,
                'qr_string' => $qrisService->convertStaticToDynamic($staticQris, $grossAmount),
                'transaction_status' => 'cancel',
                'idempotency_key' => hash('sha256', $orderId),
                'signature_verified' => false,
                'raw_webhook_payload' => [
                    'provider' => 'android_listener',
                    'source' => 'portal',
                    'base_amount' => (int) $bill->total_tagihan,
                    'unique_code' => $uniqueCode,
                    'merchant_name' => $merchantName,
                    'merchant_city' => $merchantCity,
                    'cancelled_reason' => $idx === 0
                        ? 'Pelanggan memilih menunda pembayaran hingga gajian.'
                        : 'Dibatalkan oleh Bendahara atas permintaan pelanggan.',
                    'cancelled_by' => $bendaharaUser->name,
                ],
                'expired_at' => $now->copy()->subHours(2),
                'created_at' => $now->copy()->subHours(3),
                'updated_at' => $now->copy()->subHours(2),
            ]);
        }

        foreach ($unpaidBills->slice(7, 2)->values() as $idx => $bill) {
            $uniqueCode = 412 + ($idx * 29);
            $grossAmount = (int) $bill->total_tagihan + $uniqueCode;
            $orderId = sprintf('QRIS-EXP-%s-%02d', $bill->pelanggan->nomor_id_pelanggan, $idx + 1);

            TransaksiPaymentGateway::create([
                'tagihan_id' => $bill->id,
                'batch_tagihan_ids' => [$bill->id],
                'order_id' => $orderId,
                'payment_type' => 'qris_android_listener',
                'gross_amount' => $grossAmount,
                'qr_string' => $qrisService->convertStaticToDynamic($staticQris, $grossAmount),
                'transaction_status' => 'expire',
                'idempotency_key' => hash('sha256', $orderId),
                'signature_verified' => false,
                'raw_webhook_payload' => [
                    'provider' => 'android_listener',
                    'source' => 'portal',
                    'base_amount' => (int) $bill->total_tagihan,
                    'unique_code' => $uniqueCode,
                    'merchant_name' => $merchantName,
                    'merchant_city' => $merchantCity,
                    'cancelled_reason' => 'QRIS kedaluwarsa karena melewati batas waktu pembayaran.',
                ],
                'expired_at' => $now->copy()->subHours(5),
                'created_at' => $now->copy()->subHours(6),
                'updated_at' => $now->copy()->subHours(5),
            ]);
        }
    }

    /**
     * @param  \Illuminate\Support\Collection<int, User>  $caterUsers
     * @param  list<int>  $arrears4mPelangganIds
     */
    private function seedKoreksiAndNotifications(
        User $adminUser,
        User $bendaharaUser,
        User $pimpinanUser,
        $caterUsers,
        string $currentPeriode,
        ?int $revisionTargetSetoranId,
        array $arrears4mPelangganIds,
    ): void {
        $primaryCater = $caterUsers->first();

        // 1. 2 Laporan salah catat meter (status menunggu) -> Notifikasi ke Admin
        $sampleReadings = PembacaanMeter::with(['pelanggan', 'tagihan'])
            ->where('periode', $currentPeriode)
            ->whereHas('tagihan', fn ($q) => $q->where('status', 'belum_bayar'))
            ->limit(2)
            ->get();

        $adminUsers = User::withRole(Role::ADMIN)->where('is_active', true)->get();
        foreach ($sampleReadings as $idx => $reading) {
            $usulan = max((int) $reading->stan_lalu + 5, (int) $reading->stan_kini - 4);
            $cater = User::find($reading->cater_id) ?? $primaryCater;
            $koreksi = JejakKoreksi::create([
                'entitas_tipe' => 'pembacaan_meter',
                'entitas_id' => $reading->id,
                'pemohon_id' => $cater->id,
                'alasan_koreksi' => $idx === 0
                    ? 'Salah ketik digit terakhir angka meter karena kaca meter berembun.'
                    : 'Angka stan terbaca terlalu tinggi, sudah dikonfirmasi ulang dengan pemilik rumah.',
                'nilai_sebelum' => [
                    'nomor_id_pelanggan' => $reading->pelanggan?->nomor_id_pelanggan,
                    'nama_lengkap' => $reading->pelanggan?->nama_lengkap,
                    'periode' => $reading->periode,
                    'stan_lalu' => (int) $reading->stan_lalu,
                    'stan_kini' => (int) $reading->stan_kini,
                    'pemakaian_m3' => (int) $reading->pemakaian_m3,
                ],
                'nilai_sesudah' => [
                    'stan_kini_usulan' => $usulan,
                    'pemakaian_usulan_m3' => max(0, $usulan - (int) $reading->stan_lalu),
                ],
                'status' => 'menunggu',
            ]);

            if ($adminUsers->isNotEmpty()) {
                Notification::send($adminUsers, new CaterMisreadReportNotification($koreksi, $reading, $cater));
            }
        }

        // 2. 1 Laporan salah input bayar tunai Cater (status menunggu) -> Notifikasi ke Bendahara
        $uncoveredPayment = Pembayaran::with(['tagihan.pelanggan'])
            ->where('kanal_bayar', 'tunai_cater')
            ->where('status_dana', 'diterima_petugas')
            ->latest('id')
            ->first();

        if ($uncoveredPayment) {
            $cater = User::find($uncoveredPayment->diterima_oleh) ?? $primaryCater;
            $koreksiPay = JejakKoreksi::create([
                'entitas_tipe' => 'pembayaran',
                'entitas_id' => $uncoveredPayment->id,
                'pemohon_id' => $cater->id,
                'alasan_koreksi' => 'Salah klik pelanggan tetangga saat input pembayaran tunai di lapangan.',
                'nilai_sebelum' => [
                    'nomor_bukti' => $uncoveredPayment->nomor_bukti,
                    'nomor_id_pelanggan' => $uncoveredPayment->tagihan?->pelanggan?->nomor_id_pelanggan,
                    'nama_lengkap' => $uncoveredPayment->tagihan?->pelanggan?->nama_lengkap,
                    'periode' => $uncoveredPayment->tagihan?->periode,
                    'nominal_bayar' => (int) $uncoveredPayment->nominal_bayar,
                ],
                'nilai_sesudah' => [
                    'status_dana' => 'dibatalkan',
                    'status_tagihan' => 'belum_bayar',
                ],
                'status' => 'menunggu',
            ]);

            $bendaharaUsers = User::withRole(Role::BENDAHARA)->where('is_active', true)->get();
            if ($bendaharaUsers->isNotEmpty()) {
                Notification::send($bendaharaUsers, new CaterPaymentErrorNotification($koreksiPay, $uncoveredPayment, $cater));
            }
        }

        // 3. 1 Pengajuan revisi setoran Cater (status menunggu) -> badge 'Diajukan Revisi' di Riwayat Setoran
        if ($revisionTargetSetoranId !== null) {
            $setoran = SetoranCater::with('cater')->find($revisionTargetSetoranId);
            if ($setoran) {
                JejakKoreksi::create([
                    'entitas_tipe' => 'setoran_cater',
                    'entitas_id' => $setoran->id,
                    'pemohon_id' => $bendaharaUser->id,
                    'alasan_koreksi' => 'Selisih hitung uang tunai fisik saat serah terima, mohon pembatalan agar dapat diinput ulang.',
                    'nilai_sebelum' => [
                        'kode_setoran' => $setoran->kode_setoran,
                        'cater_name' => $setoran->cater?->name ?? '-',
                        'periode' => $setoran->periode,
                        'total_nominal_fisik' => (int) $setoran->total_nominal_fisik,
                    ],
                    'nilai_sesudah' => [
                        'status' => 'dibatalkan',
                    ],
                    'status' => 'menunggu',
                ]);
            }
        }

        // 4. 1 Pengajuan pemutusan sementara untuk pelanggan aktif menunggak 4 bulan berturut-turut
        if (! empty($arrears4mPelangganIds)) {
            $targetPel = Pelanggan::find($arrears4mPelangganIds[0]);
            if ($targetPel) {
                $totalArrears = (int) Tagihan::where('pelanggan_id', $targetPel->id)
                    ->where('status', 'belum_bayar')
                    ->sum('total_tagihan');

                JejakKoreksi::create([
                    'entitas_tipe' => 'putus_sementara',
                    'entitas_id' => $targetPel->id,
                    'pemohon_id' => $bendaharaUser->id,
                    'alasan_koreksi' => sprintf(
                        'Tunggakan 4 bulan berturut-turut sebesar Rp %s dan surat peringatan sudah disampaikan.',
                        number_format($totalArrears, 0, ',', '.')
                    ),
                    'nilai_sebelum' => [
                        'nomor_id_pelanggan' => $targetPel->nomor_id_pelanggan,
                        'nama_lengkap' => $targetPel->nama_lengkap,
                        'status' => $targetPel->status,
                        'consecutive_unpaid_months' => 4,
                        'total_tunggakan' => $totalArrears,
                    ],
                    'nilai_sesudah' => [
                        'status_usulan' => 'putus_sementara',
                    ],
                    'status' => 'menunggu',
                ]);
            }
        }

        // 5. 1 Riwayat koreksi historis yang sudah disetujui Pimpinan (untuk tab Riwayat Audit)
        $historicalReading = PembacaanMeter::with('pelanggan')
            ->where('periode', '<', $currentPeriode)
            ->first();
        if ($historicalReading) {
            JejakKoreksi::create([
                'entitas_tipe' => 'pembacaan_meter',
                'entitas_id' => $historicalReading->id,
                'pemohon_id' => $adminUser->id,
                'penyetuju_id' => $pimpinanUser->id,
                'alasan_koreksi' => 'Verifikasi ulang foto meter air periode sebelumnya (selesai).',
                'nilai_sebelum' => [
                    'nomor_id_pelanggan' => $historicalReading->pelanggan?->nomor_id_pelanggan,
                    'stan_kini' => (int) $historicalReading->stan_kini + 2,
                ],
                'nilai_sesudah' => [
                    'stan_kini' => (int) $historicalReading->stan_kini,
                ],
                'status' => 'disetujui',
                'catatan_pimpinan' => 'Disetujui sesuai foto meter fisik yang terlampir.',
                'disetujui_pada' => now()->subDays(12),
            ]);
        }
    }
}
