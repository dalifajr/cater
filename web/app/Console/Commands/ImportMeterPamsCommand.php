<?php

namespace App\Console\Commands;

use App\Models\Golongan;
use App\Models\Jalur;
use App\Models\Pelanggan;
use App\Models\PembacaanMeter;
use App\Models\Pembayaran;
use App\Models\PenugasanCater;
use App\Models\PeriodePencatatan;
use App\Models\Role;
use App\Models\SetoranCater;
use App\Models\SetoranCaterAlokasi;
use App\Models\Tagihan;
use App\Models\User;
use App\Models\VersiTarif;
use App\Services\CaterCashLedgerService;
use Carbon\Carbon;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use PDO;

class ImportMeterPamsCommand extends Command
{
    protected $signature = 'meterpams:import
        {--db= : Path absolut ke file mpams.db}
        {--loket-json= : Path absolut ke loket_transactions.json hasil parse PDF Mitra Loket}
        {--photos-dir= : Path folder foto sumber (opsional, untuk mencatat ukuran KB & path relatif)}
        {--apply-actual-balances : Kurangi setoran terbaru tiap petugas agar sisa kewajiban cocok dengan saldo aktual Mitra Loket MeterPAMS}
        {--dry-run : Hanya tampilkan ringkasan tanpa mengubah database}';

    protected $description = 'Migrasi data asli MeterPAMS (golongan, 6 jalur, 462 pelanggan, 21 bulan histori cater, foto, pembayaran, setoran) ke SiTirta';

    private const GOLONGAN_MAP = [
        'Rumah Tangga'   => ['kode' => 'RT',     'tarif' => 2500, 'abodemen' => 5000, 'desc' => 'Golongan Rumah Tangga (MeterPAMS)'],
        'Fasilitas Umum' => ['kode' => 'FASUM',  'tarif' => 0,    'abodemen' => 0,    'desc' => 'Golongan Fasilitas Umum / Ibadah (MeterPAMS)'],
        'Subsidi 50%'    => ['kode' => 'SUB50',  'tarif' => 1250, 'abodemen' => 5000, 'desc' => 'Golongan Subsidi 50% (MeterPAMS)'],
        'Subsidi 60%'    => ['kode' => 'SUB60',  'tarif' => 1500, 'abodemen' => 5000, 'desc' => 'Golongan Subsidi 60% (MeterPAMS)'],
        'Subsidi 100%'   => ['kode' => 'SUB100', 'tarif' => 0,    'abodemen' => 5000, 'desc' => 'Golongan Subsidi 100% (MeterPAMS)'],
    ];

    private const JALUR_ORDER = [
        'ANGGREK'  => ['kode' => '01', 'nama' => 'Anggrek',  'officer' => 'sukur'],
        'KAMBOJA'  => ['kode' => '02', 'nama' => 'Kamboja',  'officer' => 'sugiyanto'],
        'LAVENDER' => ['kode' => '03', 'nama' => 'Lavender', 'officer' => 'saudin'],
        'MELATI'   => ['kode' => '04', 'nama' => 'Melati',   'officer' => 'somad'],
        'RAFLESIA' => ['kode' => '05', 'nama' => 'Raflesia', 'officer' => 'nurma'],
        'TERATE'   => ['kode' => '06', 'nama' => 'Terate',   'officer' => 'mai'],
    ];

    /**
     * Saldo belum disetor aktual per petugas dari menu Mitra Loket MeterPAMS (per 1 Jan 2027).
     */
    private const ACTUAL_UNDEPOSITED_BALANCES = [
        'sukur'     => 984195,
        'sugiyanto' => 335000,
        'saudin'    => 1129000,
        'somad'     => 4143500,
        'nurma'     => 7087000,
        'mai'       => 516250,
    ];

    public function handle(): int
    {
        $dbPath = (string) ($this->option('db') ?: base_path('../data/meterpams/mpams.db'));
        $loketJson = (string) ($this->option('loket-json') ?: base_path('../data/meterpams/loket_transactions.json'));
        $photosDir = (string) ($this->option('photos-dir') ?: base_path('../data/meterpams/photos'));
        $dryRun = (bool) $this->option('dry-run');

        if (! is_file($dbPath)) {
            $this->error("File mpams.db tidak ditemukan: {$dbPath}");
            return self::FAILURE;
        }

        $sqlite = new PDO('sqlite:' . $dbPath);
        $sqlite->setAttribute(PDO::ATTR_ERRMODE, PDO::ERRMODE_EXCEPTION);

        // 1. Baca mapping meter_month_id -> YYYY-MM dari cater_months
        // (dilengkapi fallback 12 bulan 2025 jika refresh 2026 di MeterPAMS membersihkan tabel metadata cater_months)
        $monthMap = [
            7266  => '2025-01',
            7558  => '2025-02',
            8103  => '2025-03',
            8333  => '2025-04',
            8565  => '2025-05',
            9061  => '2025-06',
            9419  => '2025-07',
            9460  => '2025-08',
            10153 => '2025-09',
            10611 => '2025-10',
            10851 => '2025-11',
            11069 => '2025-12',
        ];
        foreach ($sqlite->query('SELECT DISTINCT id, substr(month, 1, 7) as ym FROM cater_months')->fetchAll(PDO::FETCH_ASSOC) as $mr) {
            $monthMap[(int) $mr['id']] = (string) $mr['ym'];
        }
        $presentMonthIds = $sqlite->query('SELECT DISTINCT meter_month_id FROM caters')->fetchAll(PDO::FETCH_COLUMN);
        $uniquePeriods = [];
        foreach ($presentMonthIds as $mid) {
            if (isset($monthMap[(int) $mid])) {
                $uniquePeriods[] = $monthMap[(int) $mid];
            }
        }
        $uniquePeriods = array_values(array_unique($uniquePeriods));
        sort($uniquePeriods);

        // 2. Baca seluruh baris caters
        $rawRows = $sqlite->query('SELECT * FROM caters ORDER BY meter_month_id ASC, id ASC')->fetchAll(PDO::FETCH_ASSOC);
        if (empty($rawRows)) {
            $this->error('Tabel caters di mpams.db kosong.');
            return self::FAILURE;
        }

        // 3. Baca JSON hasil parse PDF Mitra Loket (opsional tapi sangat disarankan)
        $loketPaymentsByKey = []; // "nopel|bill_periode" => ['officer', 'tx_date', 'amount']
        $loketTopups = [];
        if (is_file($loketJson)) {
            $decoded = json_decode((string) file_get_contents($loketJson), true);
            if (is_array($decoded)) {
                foreach (($decoded['payments'] ?? []) as $p) {
                    $key = ((int) $p['nopel']) . '|' . (string) $p['bill_periode'];
                    $loketPaymentsByKey[$key] = $p;
                }
                $loketTopups = $decoded['topups'] ?? [];
            }
        }

        // 4. Agregasi pelanggan unik (gunakan data terbaru tiap customer id)
        $customersByMpamsId = [];
        $earliestStanByMpamsId = [];
        $earliestPeriodByMpamsId = [];

        foreach ($rawRows as $r) {
            $cid = (int) $r['id'];
            $ym = $monthMap[(int) $r['meter_month_id']] ?? null;
            if (! $ym) {
                continue;
            }
            $area = json_decode((string) $r['area'], true)['name'] ?? 'ANGGREK';
            $cat = json_decode((string) $r['category'], true)['name'] ?? 'Rumah Tangga';

            $customersByMpamsId[$cid] = [
                'mpams_id' => $cid,
                'nopel' => (int) $r['nopel'],
                'nama_lengkap' => trim((string) $r['name']) ?: ('Pelanggan ' . $r['nopel']),
                'alamat' => trim((string) ($r['address'] ?: 'Tanjung Makmur')),
                'nomor_telepon' => $this->normalizePhone($r['mobil'] ?? null),
                'nomor_meter' => trim((string) ($r['no_meter'] ?? '')) ?: null,
                'area_name' => strtoupper(trim($area)),
                'category_name' => trim($cat),
                'last_position' => (int) ($r['last_position'] ?? 0),
            ];

            if (! isset($earliestPeriodByMpamsId[$cid]) || $ym < $earliestPeriodByMpamsId[$cid]) {
                $earliestPeriodByMpamsId[$cid] = $ym;
                $meter = ! empty($r['meter']) ? json_decode((string) $r['meter'], true) : null;
                if (is_array($meter) && isset($meter['before'])) {
                    $earliestStanByMpamsId[$cid] = max(0, (int) round((float) $meter['before']));
                } else {
                    $earliestStanByMpamsId[$cid] = max(0, (int) ($r['last_position'] ?? 0));
                }
            }
        }

        $this->info(sprintf(
            'Terbaca dari mpams.db: %d baris, %d pelanggan unik, %d periode (%s s.d. %s), %d pembayaran PDF loket.',
            count($rawRows),
            count($customersByMpamsId),
            count($uniquePeriods),
            $uniquePeriods[0] ?? '-',
            end($uniquePeriods) ?: '-',
            count($loketPaymentsByKey),
        ));

        if ($dryRun) {
            $this->warn('Mode --dry-run aktif: tidak ada perubahan database.');
            return self::SUCCESS;
        }

        // 5. Pastikan peran & akun petugas tersedia (tanpa menghapus user/settings eksisting!)
        [$adminUser, $bendaharaUser, $pimpinanUser, $officerUsers] = $this->resolveUsers();

        // 6. Reset tabel operasional + golongan + versi_tarif (users, roles, system_settings, tokens AMAN!)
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
                'versi_tarif',
                'golongan',
            ];
            foreach ($tables as $t) {
                if (Schema::hasTable($t)) {
                    DB::table($t)->delete();
                }
            }
        } finally {
            Schema::enableForeignKeyConstraints();
        }

        $now = now();

        // 7. Buat 5 Golongan & Versi Tarif v1 sesuai MeterPAMS
        $golonganIdByName = [];
        $tarifByGolId = [];
        foreach (self::GOLONGAN_MAP as $name => $spec) {
            $gol = Golongan::create([
                'kode_golongan' => $spec['kode'],
                'nama_golongan' => $name,
                'deskripsi' => $spec['desc'],
            ]);
            $golonganIdByName[$name] = $gol->id;

            $tarif = VersiTarif::create([
                'golongan_id' => $gol->id,
                'nomor_versi' => 1,
                'tarif_per_m3' => $spec['tarif'],
                'biaya_abodemen' => $spec['abodemen'],
                'biaya_admin' => 0,
                'denda_keterlambatan' => 0,
                'subsidi' => 0,
                'berlaku_mulai' => ($uniquePeriods[0] ?? '2025-01') . '-01',
                'status' => 'aktif',
                'diajukan_oleh' => $adminUser->id,
                'disetujui_oleh' => $pimpinanUser->id,
                'catatan_persetujuan' => 'Tarif resmi hasil migrasi MeterPAMS.',
            ]);
            $tarifByGolId[$gol->id] = $tarif;
        }

        // 8. Buat 6 Jalur & tugaskan ke petugas sesuai Mitra Loket MeterPAMS
        $jalurIdByArea = [];
        $caterUserByJalurId = [];
        foreach (self::JALUR_ORDER as $areaKey => $spec) {
            $jalur = Jalur::create([
                'kode_jalur' => $spec['kode'],
                'nama_jalur' => $spec['nama'],
                'deskripsi' => 'Wilayah layanan ' . $spec['nama'] . ' (Migrasi MeterPAMS)',
                'is_active' => true,
            ]);
            $jalurIdByArea[$areaKey] = $jalur->id;

            $officer = $officerUsers[$spec['officer']] ?? $adminUser;
            $caterUserByJalurId[$jalur->id] = $officer;

            PenugasanCater::create([
                'user_id' => $officer->id,
                'jalur_id' => $jalur->id,
                'tanggal_mulai' => ($uniquePeriods[0] ?? '2025-01') . '-01',
                'is_active' => true,
            ]);
        }

        // 9. Buat 21 Periode Pencatatan (2025-01..2026-08 ditutup, 2026-09 aktif dibuka)
        $latestPeriod = end($uniquePeriods) ?: '2026-09';
        foreach ($uniquePeriods as $ym) {
            $start = Carbon::createFromFormat('Y-m', $ym)->startOfMonth();
            $isActive = ($ym === $latestPeriod);
            PeriodePencatatan::create([
                'periode' => $ym,
                'tanggal_mulai' => $start->toDateString(),
                'tanggal_selesai' => $start->copy()->endOfMonth()->toDateString(),
                'jatuh_tempo_hari' => 28,
                'status' => $isActive ? 'dibuka' : 'ditutup',
                'is_aktif' => $isActive,
                'catatan' => $isActive ? 'Periode aktif terbaru hasil migrasi MeterPAMS.' : 'Periode historis hasil migrasi MeterPAMS.',
                'diatur_oleh' => $adminUser->id,
            ]);
        }

        // 10. Insert 462 Pelanggan dengan ID berpola 6 digit: <2 digit jalur><4 digit nopel>
        $pelangganRows = [];
        $usedNomorIds = [];
        $urutanByJalur = [];
        $mpamsToNomorId = [];

        $sortedCustomers = collect($customersByMpamsId)->sortBy([
            ['area_name', 'asc'],
            ['nopel', 'asc'],
        ])->values();

        foreach ($sortedCustomers as $c) {
            $jalurId = $jalurIdByArea[$c['area_name']] ?? reset($jalurIdByArea);
            $kodeJalur = self::JALUR_ORDER[$c['area_name']]['kode'] ?? '01';
            $golId = $golonganIdByName[$c['category_name']] ?? $golonganIdByName['Rumah Tangga'];

            $urutanByJalur[$jalurId] = ($urutanByJalur[$jalurId] ?? 0) + 1;
            $seq = $urutanByJalur[$jalurId];

            $suffix = $c['nopel'] >= 1 && $c['nopel'] <= 9999 ? $c['nopel'] : $seq;
            $nomorId = $kodeJalur . str_pad((string) $suffix, 4, '0', STR_PAD_LEFT);
            while (isset($usedNomorIds[$nomorId])) {
                $suffix = ($suffix % 9999) + 1;
                $nomorId = $kodeJalur . str_pad((string) $suffix, 4, '0', STR_PAD_LEFT);
            }
            $usedNomorIds[$nomorId] = true;
            $mpamsToNomorId[$c['mpams_id']] = $nomorId;

            $pelangganRows[] = [
                'nomor_id_pelanggan' => $nomorId,
                'nomor_meter' => $c['nomor_meter'] ?: ('WM-' . $nomorId),
                'jalur_id' => $jalurId,
                'urutan_jalur' => $seq,
                'golongan_id' => $golId,
                'nama_lengkap' => $c['nama_lengkap'],
                'alamat' => $c['alamat'],
                'nomor_telepon' => $c['nomor_telepon'],
                'stan_awal' => $earliestStanByMpamsId[$c['mpams_id']] ?? 0,
                'status' => 'aktif',
                'tanggal_bergabung' => ($earliestPeriodByMpamsId[$c['mpams_id']] ?? '2025-01') . '-01',
                'created_at' => $now,
                'updated_at' => $now,
            ];
        }

        foreach (array_chunk($pelangganRows, 150) as $chunk) {
            DB::table('pelanggan')->insert($chunk);
        }

        $pelangganIdByNomor = DB::table('pelanggan')->pluck('id', 'nomor_id_pelanggan')->all();
        $pelangganMetaByMpams = [];
        foreach ($customersByMpamsId as $cid => $c) {
            $nomorId = $mpamsToNomorId[$cid];
            $jalurId = $jalurIdByArea[$c['area_name']] ?? reset($jalurIdByArea);
            $golId = $golonganIdByName[$c['category_name']] ?? $golonganIdByName['Rumah Tangga'];
            $pelangganMetaByMpams[$cid] = [
                'id' => (int) $pelangganIdByNomor[$nomorId],
                'nomor_id' => $nomorId,
                'nopel' => $c['nopel'],
                'jalur_id' => $jalurId,
                'golongan_id' => $golId,
            ];
        }

        // 11. Bulk insert PembacaanMeter + siapkan metadata FotoMeter, Tagihan, Pembayaran
        $readingRows = [];
        $readingMeta = []; // "pelanggan_id|periode" => meta

        foreach ($rawRows as $r) {
            if (empty($r['meter'])) {
                continue;
            }
            $m = json_decode((string) $r['meter'], true);
            if (! is_array($m)) {
                continue;
            }
            $ym = $monthMap[(int) $r['meter_month_id']] ?? null;
            $cid = (int) $r['id'];
            if (! $ym || ! isset($pelangganMetaByMpams[$cid])) {
                continue;
            }
            $pMeta = $pelangganMetaByMpams[$cid];
            $dedupKey = $pMeta['id'] . '|' . $ym;
            if (isset($readingMeta[$dedupKey])) {
                continue;
            }

            $stanLalu = max(0, (int) round((float) ($m['before'] ?? $r['last_position'] ?? 0)));
            $stanKini = max(0, (int) round((float) ($m['position'] ?? $stanLalu)));
            $pemakaian = max(0, $stanKini - $stanLalu);
            $readAt = ! empty($m['created_at']) ? Carbon::parse($m['created_at'])->setTimezone('Asia/Jakarta') : Carbon::createFromFormat('Y-m', $ym)->day(15)->setTime(9, 0);
            $readAtStr = $readAt->format('Y-m-d H:i:s');
            $cater = $caterUserByJalurId[$pMeta['jalur_id']] ?? $adminUser;

            $readingRows[] = [
                'client_submission_id' => (string) Str::uuid(),
                'pelanggan_id' => $pMeta['id'],
                'cater_id' => $cater->id,
                'periode' => $ym,
                'tanggal_baca' => $readAtStr,
                'stan_lalu' => $stanLalu,
                'stan_kini' => $stanKini,
                'pemakaian_m3' => $pemakaian,
                'tipe_pembacaan' => $stanKini < $stanLalu ? 'pergantian_meter' : 'normal',
                'catatan_pengecualian' => trim((string) ($m['note'] ?? '')) ?: null,
                'status_validasi' => 'tervalidasi',
                'created_at' => $readAtStr,
                'updated_at' => $readAtStr,
            ];

            $photoFile = null;
            $photoYm = $ym;
            if (! empty($m['meter_photos'][0]['file_name'])) {
                $photoFile = (string) $m['meter_photos'][0]['file_name'];
                if (! empty($m['meter_photos'][0]['path']) && preg_match('#/(\d{4}-\d{2})/#', (string) $m['meter_photos'][0]['path'], $pm)) {
                    $photoYm = $pm[1];
                }
            }

            $inv = is_array($m['invoice'] ?? null) ? $m['invoice'] : null;
            $isPaid = is_array($inv) ? ! empty($inv['status']) : false;
            $invAmount = is_array($inv) ? max(0, (int) round((float) ($inv['amount'] ?? 0))) : null;
            $tempo = (is_array($inv) && ! empty($inv['tempo']))
                ? Carbon::parse($inv['tempo'])->toDateString()
                : Carbon::createFromFormat('Y-m', $ym)->day(28)->toDateString();

            $readingMeta[$dedupKey] = [
                'pelanggan_id' => $pMeta['id'],
                'nomor_id' => $pMeta['nomor_id'],
                'nopel' => $pMeta['nopel'],
                'golongan_id' => $pMeta['golongan_id'],
                'periode' => $ym,
                'pemakaian' => $pemakaian,
                'read_at_str' => $readAtStr,
                'photo_file' => $photoFile,
                'photo_ym' => $photoYm,
                'is_paid' => $isPaid,
                'inv_amount' => $invAmount,
                'tempo' => $tempo,
            ];
        }

        foreach (array_chunk($readingRows, 500) as $chunk) {
            DB::table('pembacaan_meter')->insert($chunk);
        }

        $readingIdMap = [];
        DB::table('pembacaan_meter')
            ->select('id', 'pelanggan_id', 'periode')
            ->orderBy('id')
            ->chunk(1000, function ($rows) use (&$readingIdMap): void {
                foreach ($rows as $row) {
                    $readingIdMap[$row->pelanggan_id . '|' . $row->periode] = (int) $row->id;
                }
            });

        // 12. Bulk insert FotoMeter & Tagihan
        $fotoRows = [];
        $tagihanRows = [];
        $paidPlan = []; // nomor_tagihan => plan

        foreach ($readingMeta as $key => $meta) {
            $readingId = $readingIdMap[$key];

            if ($meta['photo_file'] !== null) {
                $relPath = 'meter-photos/meterpams/' . $meta['photo_ym'] . '/' . $meta['photo_file'];
                $srcPath = rtrim($photosDir, '/\\') . DIRECTORY_SEPARATOR . $meta['photo_ym'] . DIRECTORY_SEPARATOR . $meta['photo_file'];
                $sizeKb = is_file($srcPath) ? max(1, (int) round(filesize($srcPath) / 1024)) : 3;

                $fotoRows[] = [
                    'pembacaan_meter_id' => $readingId,
                    'file_path' => $relPath,
                    'file_size_kb' => $sizeKb,
                    'status_upload' => 'uploaded',
                    'uploaded_at' => $meta['read_at_str'],
                    'created_at' => $meta['read_at_str'],
                    'updated_at' => $meta['read_at_str'],
                ];
            }

            /** @var VersiTarif $tarif */
            $tarif = $tarifByGolId[$meta['golongan_id']];
            $biayaPemakaian = $meta['pemakaian'] * (int) $tarif->tarif_per_m3;
            $biayaAbodemen = (int) $tarif->biaya_abodemen;
            $totalTagihan = $meta['inv_amount'] !== null ? $meta['inv_amount'] : ($biayaPemakaian + $biayaAbodemen);
            $biayaTambahan = max(0, $totalTagihan - ($biayaPemakaian + $biayaAbodemen));

            $nomorTagihan = sprintf('TGH-%s-%s', str_replace('-', '', $meta['periode']), $meta['nomor_id']);

            $tagihanRows[] = [
                'nomor_tagihan' => $nomorTagihan,
                'pelanggan_id' => $meta['pelanggan_id'],
                'pembacaan_meter_id' => $readingId,
                'versi_tarif_id' => $tarif->id,
                'periode' => $meta['periode'],
                'pemakaian_m3' => $meta['pemakaian'],
                'tarif_per_m3_snapshot' => (int) $tarif->tarif_per_m3,
                'biaya_pemakaian' => $biayaPemakaian,
                'biaya_abodemen' => $biayaAbodemen,
                'biaya_tambahan' => $biayaTambahan,
                'subsidi' => 0,
                'total_tagihan' => $totalTagihan,
                'status' => $meta['is_paid'] ? 'lunas' : 'belum_bayar',
                'jatuh_tempo' => $meta['tempo'],
                'created_at' => $meta['read_at_str'],
                'updated_at' => $meta['read_at_str'],
            ];

            if ($meta['is_paid']) {
                $loketKey = $meta['nopel'] . '|' . $meta['periode'];
                $loketMatch = $loketPaymentsByKey[$loketKey] ?? null;

                if ($loketMatch) {
                    $receiver = $officerUsers[$loketMatch['officer']] ?? $bendaharaUser;
                    $payAt = Carbon::parse($loketMatch['tx_date'])->setTime(14, 0, 0)->format('Y-m-d H:i:s');
                    $kanal = 'tunai_cater';
                    $officerKey = (string) $loketMatch['officer'];
                } else {
                    $receiver = $bendaharaUser;
                    $payAt = $meta['read_at_str'];
                    $kanal = 'tunai_bendahara';
                    $officerKey = 'bendahara';
                }

                $paidPlan[$nomorTagihan] = [
                    'kanal' => $kanal,
                    'nominal' => $totalTagihan,
                    'pay_at' => $payAt,
                    'diterima_oleh' => $receiver->id,
                    'officer_key' => $officerKey,
                    'periode' => $meta['periode'],
                ];
            }
        }

        foreach (array_chunk($fotoRows, 500) as $chunk) {
            DB::table('foto_meter')->insert($chunk);
        }
        foreach (array_chunk($tagihanRows, 500) as $chunk) {
            DB::table('tagihan')->insert($chunk);
        }

        // 13. Bulk insert Pembayaran & rekap SetoranCater per petugas per bulan (agar historis masuk_kas bersih)
        $tagihanIdMap = DB::table('tagihan')->pluck('id', 'nomor_tagihan')->all();
        $caterBucketTotals = []; // "cater_id|periode" => ['count'=>, 'sum'=>]
        $payRows = [];
        $paySeq = 1;

        foreach ($paidPlan as $nomorTagihan => $plan) {
            $tagihanId = (int) $tagihanIdMap[$nomorTagihan];
            $prefix = $plan['kanal'] === 'tunai_cater' ? 'KWC' : 'KWB';
            $nomorBukti = sprintf('%s-%s-%05d', $prefix, str_replace('-', '', $plan['periode']), $paySeq++);

            if ($plan['kanal'] === 'tunai_cater') {
                $bk = $plan['diterima_oleh'] . '|' . $plan['periode'];
                $caterBucketTotals[$bk]['cater_id'] = $plan['diterima_oleh'];
                $caterBucketTotals[$bk]['periode'] = $plan['periode'];
                $caterBucketTotals[$bk]['count'] = ($caterBucketTotals[$bk]['count'] ?? 0) + 1;
                $caterBucketTotals[$bk]['sum'] = ($caterBucketTotals[$bk]['sum'] ?? 0) + $plan['nominal'];
            }

            $payRows[] = [
                'client_submission_id' => $plan['kanal'] === 'tunai_cater' ? (string) Str::uuid() : null,
                'nomor_bukti' => $nomorBukti,
                'tagihan_id' => $tagihanId,
                'kanal_bayar' => $plan['kanal'],
                'nominal_bayar' => $plan['nominal'],
                'tanggal_bayar' => $plan['pay_at'],
                'diterima_oleh' => $plan['diterima_oleh'],
                'status_dana' => 'masuk_kas',
                'setoran_cater_id' => null,
                'is_locked' => true,
                'created_at' => $plan['pay_at'],
                'updated_at' => $plan['pay_at'],
            ];
        }

        foreach (array_chunk($payRows, 500) as $chunk) {
            DB::table('pembayaran')->insert($chunk);
        }

        // Buat ringkasan SetoranCater per petugas/bulan sehingga buku besar CaterCashLedgerService selalu balance Rp 0 (masuk_kas)
        $setoranCount = 0;
        ksort($caterBucketTotals);
        foreach ($caterBucketTotals as $b) {
            if (($b['sum'] ?? 0) <= 0) {
                continue;
            }
            $setorAt = Carbon::createFromFormat('Y-m', $b['periode'])->endOfMonth()->setTime(16, 0, 0);
            $kode = sprintf('STR-MP-%s-%02d', str_replace('-', '', $b['periode']), $b['cater_id']);
            $setoran = SetoranCater::create([
                'kode_setoran' => $kode,
                'cater_id' => $b['cater_id'],
                'bendahara_id' => $bendaharaUser->id,
                'periode' => $b['periode'],
                'jumlah_transaksi' => $b['count'],
                'total_nominal_sistem' => $b['sum'],
                'total_nominal_fisik' => $b['sum'],
                'selisih' => 0,
                'sisa_sebelum_setor' => $b['sum'],
                'sisa_sesudah_setor' => 0,
                'mode_alokasi' => 'fifo',
                'tanggal_serah_terima' => $setorAt,
                'status' => 'masuk_kas',
                'catatan' => 'Rekonsiliasi historis hasil migrasi MeterPAMS (PDF Mitra Loket).',
            ]);
            SetoranCaterAlokasi::create([
                'setoran_cater_id' => $setoran->id,
                'periode' => $b['periode'],
                'nominal_dialokasikan' => $b['sum'],
                'status_periode_sesudah' => 'lunas',
            ]);
            $setoranCount++;
        }

        // 14. Jika diminta, terapkan sisa kewajiban aktual sesuai saldo Mitra Loket MeterPAMS
        if ((bool) $this->option('apply-actual-balances')) {
            $ledgerService = app(CaterCashLedgerService::class);
            $this->line('--- Menerapkan Sisa Kewajiban Aktual Mitra Loket ---');
            foreach (self::ACTUAL_UNDEPOSITED_BALANCES as $officerKey => $targetOwed) {
                $user = $officerUsers[$officerKey] ?? null;
                if (! $user) {
                    continue;
                }

                $remainingToDeduct = $targetOwed;
                $affectedPeriods = [];
                $deposits = SetoranCater::with('alokasi')
                    ->where('cater_id', $user->id)
                    ->where('status', '!=', 'dibatalkan')
                    ->orderByDesc('periode')
                    ->orderByDesc('id')
                    ->get();

                foreach ($deposits as $dep) {
                    if ($remainingToDeduct <= 0) {
                        break;
                    }
                    $currentFisik = (int) $dep->total_nominal_fisik;
                    if ($currentFisik <= 0) {
                        continue;
                    }
                    $deduct = min($remainingToDeduct, $currentFisik);
                    $newFisik = $currentFisik - $deduct;
                    $affectedPeriods[] = (string) $dep->periode;

                    if ($newFisik === 0) {
                        $dep->alokasi()->delete();
                        $dep->delete();
                    } else {
                        $dep->update([
                            'total_nominal_fisik' => $newFisik,
                            'selisih' => $newFisik - (int) $dep->total_nominal_sistem,
                            'sisa_sesudah_setor' => (int) $dep->sisa_sesudah_setor + $deduct,
                            'status' => 'parsial',
                            'catatan' => 'Setoran parsial (menyesuaikan saldo aktual Mitra Loket MeterPAMS).',
                        ]);

                        foreach ($dep->alokasi as $al) {
                            $newAlloc = max(0, (int) $al->nominal_dialokasikan - $deduct);
                            $al->update([
                                'nominal_dialokasikan' => $newAlloc,
                                'status_periode_sesudah' => $newAlloc >= (int) $dep->total_nominal_sistem ? 'lunas' : 'parsial',
                            ]);
                        }
                    }

                    $remainingToDeduct -= $deduct;
                }

                foreach (array_unique($affectedPeriods) as $per) {
                    $ledgerService->syncPeriodPaymentCoverage($user->id, $per);
                }

                $summary = $ledgerService->getCaterSummary($user->id, $latestPeriod);
                $this->line(sprintf(
                    '  %-10s (%-22s): sisa Rp %s (target Rp %s)',
                    $officerKey,
                    $user->name,
                    number_format((int) $summary['total_sisa_belum_disetor'], 0, ',', '.'),
                    number_format($targetOwed, 0, ',', '.'),
                ));
            }
        }

        $this->info('=== MIGRASI METERPAMS SELESAI ===');
        $this->line(sprintf('Golongan       : %d', Golongan::count()));
        $this->line(sprintf('Jalur          : %d', Jalur::count()));
        $this->line(sprintf('Periode        : %d (aktif: %s)', PeriodePencatatan::count(), $latestPeriod));
        $this->line(sprintf('Pelanggan      : %d', Pelanggan::count()));
        $this->line(sprintf('Pembacaan      : %d', PembacaanMeter::count()));
        $this->line(sprintf('Foto Meter     : %d', DB::table('foto_meter')->count()));
        $this->line(sprintf('Tagihan        : %d (lunas: %d, belum bayar: %d)',
            Tagihan::count(),
            Tagihan::where('status', 'lunas')->count(),
            Tagihan::where('status', 'belum_bayar')->count(),
        ));
        $this->line(sprintf('Pembayaran     : %d (tunai_cater: %d, tunai_bendahara: %d)',
            Pembayaran::count(),
            Pembayaran::where('kanal_bayar', 'tunai_cater')->count(),
            Pembayaran::where('kanal_bayar', 'tunai_bendahara')->count(),
        ));
        $this->line(sprintf('Setoran Cater  : %d (Topup PDF tersedia: %d transaksi)', $setoranCount, count($loketTopups)));

        return self::SUCCESS;
    }

    /**
     * @return array{0: User, 1: User, 2: User, 3: array<string, User>}
     */
    private function resolveUsers(): array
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

        $findByKeyword = static function (string $keyword): ?User {
            return User::where('username', $keyword)
                ->orWhere('name', 'like', "%{$keyword}%")
                ->first();
        };

        $admin = $findByKeyword('sukur') ?? User::withRole(Role::ADMIN)->orderBy('id')->first()
            ?? $this->ensureUser('admin1', 'Sukur', 'admin1@tirtatama.local', $roles[Role::ADMIN], $defaultPass);

        $bendahara = $findByKeyword('shomad') ?? $findByKeyword('somad') ?? User::withRole(Role::BENDAHARA)->orderBy('id')->first()
            ?? $this->ensureUser('bendahara', 'Abdul Shomad Nawawi', 'bendahara@tirtatama.local', $roles[Role::BENDAHARA], $defaultPass);

        $pimpinan = $findByKeyword('gunadi') ?? User::withRole(Role::PIMPINAN)->orderBy('id')->first()
            ?? $this->ensureUser('pimpinan', 'Gunadi', 'pimpinan@tirtatama.local', $roles[Role::PIMPINAN], $defaultPass);

        $sugiyanto = $findByKeyword('sugiyanto')
            ?? $this->ensureUser('cater1', 'Sugiyanto', 'cater1@tirtatama.local', $roles[Role::CATER], $defaultPass);

        $mai = $findByKeyword('mai')
            ?? $this->ensureUser('cater2', 'Mai Harianto', 'cater2@tirtatama.local', $roles[Role::CATER], $defaultPass);

        $saudin = $findByKeyword('saudin')
            ?? $this->ensureUser('cater3', 'Saudin', 'cater3@tirtatama.local', $roles[Role::CATER], $defaultPass);

        $nurma = $findByKeyword('nurma')
            ?? $this->ensureUser('cater4', 'Nurma Himawan', 'cater4@tirtatama.local', $roles[Role::CATER], $defaultPass);

        $officerUsers = [
            'sukur' => $admin,
            'somad' => $bendahara,
            'sugiyanto' => $sugiyanto,
            'mai' => $mai,
            'saudin' => $saudin,
            'nurma' => $nurma,
        ];

        // Pastikan seluruh petugas memiliki role cater agar muncul di daftar penugasan & setoran Cater
        foreach ($officerUsers as $u) {
            $u->roles()->syncWithoutDetaching([$roles[Role::CATER]->id]);
        }

        return [$admin, $bendahara, $pimpinan, $officerUsers];
    }

    private function ensureUser(string $username, string $name, string $email, Role $role, string $password): User
    {
        $user = User::firstOrCreate(
            ['username' => $username],
            [
                'role_id' => $role->id,
                'name' => $name,
                'email' => $email,
                'password' => Hash::make($password),
                'is_active' => true,
            ]
        );
        $user->roles()->syncWithoutDetaching([$role->id]);
        return $user;
    }

    private function normalizePhone(?string $raw): ?string
    {
        $digits = preg_replace('/\D+/', '', (string) $raw) ?? '';
        if ($digits === '' || strlen($digits) < 6) {
            return null;
        }
        return $digits;
    }
}
