<?php

namespace Tests\Feature;

use App\Models\Golongan;
use App\Models\Jalur;
use App\Models\JejakKoreksi;
use App\Models\Pelanggan;
use App\Models\PembacaanMeter;
use App\Models\Pembayaran;
use App\Models\PeriodePencatatan;
use App\Models\Role;
use App\Models\SetoranCater;
use App\Models\Tagihan;
use App\Models\TransaksiPaymentGateway;
use App\Models\User;
use App\Models\VersiTarif;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\TestCase;

class MultiRoleFullMobileApiTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(DatabaseSeeder::class);
    }

    public function test_multi_role_gunadi_pimpinan_and_bendahara_works_with_strict_rbac(): void
    {
        // 1. Admin login via Android API
        $adminLogin = $this->postJson('/api/v1/auth/login', [
            'username' => 'admin1',
            'password' => 'TirtaTama2026!',
        ])->assertOk();

        $adminToken = $adminLogin->json('data.token');
        $this->assertEquals(['admin'], $adminLogin->json('data.user.roles'));

        // 2. Admin memberi role ganda (Pimpinan + Bendahara) kepada Gunadi
        $gunadi = User::where('username', 'pimpinan')->firstOrFail();
        $pimpinanRoleId = Role::where('name', Role::PIMPINAN)->value('id');
        $bendaharaRoleId = Role::where('name', Role::BENDAHARA)->value('id');

        $this->withToken($adminToken)
            ->putJson("/api/v1/admin/users/{$gunadi->id}", [
                'name' => $gunadi->name,
                'username' => $gunadi->username,
                'email' => $gunadi->email,
                'role_ids' => [$pimpinanRoleId, $bendaharaRoleId],
                'is_active' => true,
            ])
            ->assertOk()
            ->assertJsonPath('success', true);

        $this->flushHeaders();
        $this->app['auth']->forgetGuards();

        // 3. Gunadi login Android -> menerima array multi-role & is_multi_role = true
        $gunadiLogin = $this->postJson('/api/v1/auth/login', [
            'username' => 'pimpinan',
            'password' => 'TirtaTama2026!',
        ])->assertOk()
            ->assertJsonPath('data.user.is_multi_role', true);

        $gunadiToken = $gunadiLogin->json('data.token');
        $roles = $gunadiLogin->json('data.user.roles');
        $this->assertContains('pimpinan', $roles);
        $this->assertContains('bendahara', $roles);

        // 4. Unified Hub Summary memuat section pimpinan & bendahara sekaligus, admin = null
        $this->app['auth']->forgetGuards();
        $hub = $this->withToken($gunadiToken)->getJson('/api/v1/hub/summary')->assertOk();
        $this->assertNotNull($hub->json('data.pimpinan'));
        $this->assertNotNull($hub->json('data.bendahara'));
        $this->assertNull($hub->json('data.admin'));

        // 5. Gunadi bisa akses API Pimpinan & Bendahara, namun ditolak 403 di Admin & Cater
        $this->withToken($gunadiToken)->getJson('/api/v1/pimpinan/dashboard')->assertOk();
        $this->withToken($gunadiToken)->getJson('/api/v1/pimpinan/tarif')->assertOk();
        $this->withToken($gunadiToken)->getJson('/api/v1/pimpinan/audit')->assertOk();
        $this->withToken($gunadiToken)->getJson('/api/v1/pimpinan/laporan')->assertOk();
        $this->withToken($gunadiToken)->getJson('/api/v1/pimpinan/customer-growth')->assertOk();

        $this->withToken($gunadiToken)->getJson('/api/v1/bendahara/setoran')->assertOk();
        $this->withToken($gunadiToken)->getJson('/api/v1/bendahara/pelanggan')->assertOk();
        $this->withToken($gunadiToken)->getJson('/api/v1/bendahara/tunggakan')->assertOk();
        $this->withToken($gunadiToken)->getJson('/api/v1/bendahara/midtrans')->assertOk();
        $this->withToken($gunadiToken)->getJson('/api/v1/bendahara/rekap')->assertOk();

        $this->withToken($gunadiToken)->getJson('/api/v1/admin/users')->assertForbidden();
        $this->withToken($gunadiToken)->getJson('/api/v1/cater/dashboard')->assertForbidden();
    }

    public function test_full_end_to_end_admin_bendahara_pimpinan_mobile_api_flows(): void
    {
        $adminToken = $this->postJson('/api/v1/auth/login', [
            'username' => 'admin1',
            'password' => 'TirtaTama2026!',
        ])->json('data.token');

        $bendaharaToken = $this->postJson('/api/v1/auth/login', [
            'username' => 'bendahara',
            'password' => 'TirtaTama2026!',
        ])->json('data.token');

        $pimpinanToken = $this->postJson('/api/v1/auth/login', [
            'username' => 'pimpinan',
            'password' => 'TirtaTama2026!',
        ])->json('data.token');

        $caterToken = $this->postJson('/api/v1/auth/login', [
            'username' => 'cater1',
            'password' => 'TirtaTama2026!',
        ])->json('data.token');

        // 1. Admin CRUD Pelanggan, Periode, Tarif, Sistem & Backup
        $jalur = Jalur::where('kode_jalur', '01')->firstOrFail();
        $golongan = Golongan::firstOrFail();

        $this->withToken($adminToken)
            ->getJson("/api/v1/admin/pelanggan/next-number?jalur_id={$jalur->id}")
            ->assertOk();

        $createdPelanggan = $this->withToken($adminToken)
            ->postJson('/api/v1/admin/pelanggan', [
                'jalur_id' => $jalur->id,
                'golongan_id' => $golongan->id,
                'nama_lengkap' => 'Budi Santoso Mobile',
                'alamat' => 'Jl. Melati No. 10',
                'nomor_telepon' => '081234567890',
                'stan_awal' => 50,
            ])
            ->assertCreated();

        $pelangganId = $createdPelanggan->json('data.id');
        $this->withToken($adminToken)->getJson("/api/v1/admin/pelanggan/{$pelangganId}")->assertOk();

        // Aktifkan mode persetujuan tarif opsional -> Admin ajukan tarif baru -> Pimpinan setujui
        $this->withToken($adminToken)
            ->putJson('/api/v1/admin/settings', ['require_tarif_approval' => true])
            ->assertOk()
            ->assertJsonPath('data.require_tarif_approval', true);

        $proposeTarif = $this->withToken($adminToken)
            ->postJson('/api/v1/admin/tarif/propose', [
                'golongan_id' => $golongan->id,
                'tarif_per_m3' => 3000,
                'biaya_abodemen' => 5000,
                'berlaku_mulai' => now()->addMonth()->toDateString(),
            ])
            ->assertCreated();

        $tarifId = $proposeTarif->json('data.id');
        $this->app['auth']->forgetGuards();
        $this->withToken($pimpinanToken)
            ->postJson("/api/v1/pimpinan/tarif/{$tarifId}/decide", [
                'aksi' => 'setujui',
                'catatan_persetujuan' => 'Disetujui rapat pengurus desa 2026.',
            ])
            ->assertOk();

        // Admin cek sistem & buat backup
        $this->app['auth']->forgetGuards();
        $this->withToken($adminToken)->getJson('/api/v1/admin/sistem')->assertOk();
        $backupRes = $this->withToken($adminToken)->postJson('/api/v1/admin/sistem/backup')->assertOk();
        $backupFile = $backupRes->json('data.filename');
        $this->withToken($adminToken)->deleteJson("/api/v1/admin/sistem/backup/{$backupFile}")->assertOk();

        // 2. Cater catat meter -> Bendahara bayar langsung tunai kantor -> Ekspor PDF & Excel
        $pelanggan = Pelanggan::where('jalur_id', $jalur->id)->firstOrFail();
        $periode = now()->format('Y-m');

        $this->app['auth']->forgetGuards();
        $this->withToken($caterToken)
            ->postJson('/api/v1/cater/readings', [
                'client_submission_id' => (string) \Illuminate\Support\Str::uuid(),
                'pelanggan_id' => $pelanggan->id,
                'periode' => $periode,
                'stan_kini' => $pelanggan->stan_awal + 10,
            ])
            ->assertCreated();

        $tagihan = Tagihan::where('pelanggan_id', $pelanggan->id)->where('periode', $periode)->firstOrFail();

        $this->app['auth']->forgetGuards();
        $this->withToken($bendaharaToken)
            ->postJson("/api/v1/bendahara/tunggakan/{$tagihan->id}/pay")
            ->assertOk()
            ->assertJsonPath('data.status_dana', 'masuk_kas');

        // 3. Ekspor PDF & Excel dari Bendahara dan Pimpinan
        $this->withToken($bendaharaToken)
            ->get("/api/v1/bendahara/rekap/export/pdf?periode={$periode}")
            ->assertOk();
        $this->withToken($bendaharaToken)
            ->get("/api/v1/bendahara/rekap/export/excel?periode={$periode}")
            ->assertOk();
        $this->app['auth']->forgetGuards();
        $this->withToken($pimpinanToken)
            ->get("/api/v1/pimpinan/laporan/export/pdf?periode={$periode}")
            ->assertOk();
        $this->withToken($pimpinanToken)
            ->get("/api/v1/pimpinan/laporan/export/excel?periode={$periode}")
            ->assertOk();

        // 4. Notifikasi & Quick Search
        $this->app['auth']->forgetGuards();
        $this->withToken($adminToken)->getJson('/api/v1/notifications')->assertOk();
        $this->withToken($adminToken)->postJson('/api/v1/notifications/read-all')->assertOk();
        $this->withToken($adminToken)->getJson('/api/v1/quick-search?q=Budi')->assertOk();
    }

    public function test_all_bendahara_api_endpoints_and_json_midtrans_filters_return_ok(): void
    {
        $bendaharaToken = $this->postJson('/api/v1/auth/login', [
            'username' => 'bendahara',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        $caterToken = $this->postJson('/api/v1/auth/login', [
            'username' => 'cater1',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        $cater = User::where('username', 'cater1')->firstOrFail();
        $jalur = Jalur::where('kode_jalur', '01')->firstOrFail();
        $pelanggans = Pelanggan::where('jalur_id', $jalur->id)->take(2)->get();
        $p1 = $pelanggans[0];
        $p2 = $pelanggans[1];
        $periode = now()->format('Y-m');

        $this->app['auth']->forgetGuards();
        $this->withToken($caterToken)->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) \Illuminate\Support\Str::uuid(),
            'pelanggan_id' => $p1->id,
            'periode' => $periode,
            'stan_kini' => $p1->stan_awal + 10,
        ])->assertCreated();

        $this->withToken($caterToken)->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) \Illuminate\Support\Str::uuid(),
            'pelanggan_id' => $p2->id,
            'periode' => $periode,
            'stan_kini' => $p2->stan_awal + 8,
        ])->assertCreated();

        $t1 = Tagihan::where('pelanggan_id', $p1->id)->where('periode', $periode)->firstOrFail();
        $t2 = Tagihan::where('pelanggan_id', $p2->id)->where('periode', $periode)->firstOrFail();

        // Cater terima tunai untuk t1 & ajukan laporan salah bayar
        $this->withToken($caterToken)->postJson('/api/v1/cater/payments', [
            'client_submission_id' => (string) \Illuminate\Support\Str::uuid(),
            'tagihan_id' => $t1->id,
        ])->assertCreated();

        $pay1 = Pembayaran::where('tagihan_id', $t1->id)->firstOrFail();
        $this->withToken($caterToken)->postJson("/api/v1/cater/payments/{$pay1->id}/report-error", [
            'alasan_koreksi' => 'Salah pilih pelanggan saat menerima tunai',
        ])->assertCreated();
        $koreksiPay = JejakKoreksi::where('entitas_tipe', 'pembayaran')->firstOrFail();

        // Buat 3 baris transaksi gateway: pending tanpa payload, settlement dengan payload normal, dan cancel superseded_by_cash
        $txPending = TransaksiPaymentGateway::create([
            'tagihan_id' => $t2->id,
            'order_id' => 'TT-BEN-PENDING-01',
            'gross_amount' => $t2->total_tagihan,
            'transaction_status' => 'pending',
            'idempotency_key' => 'idem-ben-pending-01',
            'raw_webhook_payload' => null,
        ]);
        TransaksiPaymentGateway::create([
            'tagihan_id' => $t1->id,
            'order_id' => 'TT-BEN-SETTLED-02',
            'gross_amount' => $t1->total_tagihan,
            'transaction_status' => 'settlement',
            'idempotency_key' => 'idem-ben-settled-02',
            'raw_webhook_payload' => ['order_id' => 'TT-BEN-SETTLED-02', 'transaction_status' => 'settlement'],
        ]);
        TransaksiPaymentGateway::create([
            'tagihan_id' => $t2->id,
            'order_id' => 'TT-BEN-CASH-03',
            'gross_amount' => $t2->total_tagihan,
            'transaction_status' => 'cancel',
            'idempotency_key' => 'idem-ben-cash-03',
            'raw_webhook_payload' => ['superseded_by_cash' => true, 'cancelled_reason' => 'Beralih tunai'],
        ]);

        // Uji seluruh endpoint Bendahara + variasi filter JSON Midtrans
        $this->app['auth']->forgetGuards();
        $this->withToken($bendaharaToken)->getJson('/api/v1/bendahara/setoran')->assertOk();
        $this->withToken($bendaharaToken)->getJson("/api/v1/bendahara/setoran/{$cater->id}/periode/{$periode}")->assertOk();
        $this->withToken($bendaharaToken)->postJson("/api/v1/bendahara/setoran/{$cater->id}/verify", [
            'nominal_fisik' => $t1->total_tagihan,
            'catatan' => 'Cocok sesuai buku kas',
        ])->assertOk();

        $setoran = SetoranCater::firstOrFail();
        $this->withToken($bendaharaToken)->postJson("/api/v1/bendahara/setoran/{$setoran->id}/report-error", [
            'alasan_koreksi' => 'Koreksi jumlah uang fisik yang diserahkan',
        ])->assertOk();

        $this->withToken($bendaharaToken)->postJson("/api/v1/bendahara/koreksi-bayar/{$koreksiPay->id}/resolve", [
            'aksi' => 'tolak',
            'catatan_bendahara' => 'Bukti setoran sudah cocok',
        ])->assertOk();

        $this->withToken($bendaharaToken)->getJson('/api/v1/bendahara/pelanggan?status_bayar=menunggak')->assertOk();
        $this->withToken($bendaharaToken)->getJson("/api/v1/bendahara/pelanggan/{$p2->id}")->assertOk();
        $this->withToken($bendaharaToken)->getJson("/api/v1/bendahara/tunggakan?jalur_id={$jalur->id}&periode={$periode}")->assertOk();

        // Default midtrans menyembunyikan superseded_by_cash -> hanya 2 baris
        $defaultMidtrans = $this->withToken($bendaharaToken)->getJson('/api/v1/bendahara/midtrans')->assertOk();
        $this->assertCount(2, $defaultMidtrans->json('data.items'));

        // Filter cancelled_cash -> tepat 1 baris
        $cashCancelled = $this->withToken($bendaharaToken)->getJson('/api/v1/bendahara/midtrans?status=cancelled_cash')->assertOk();
        $this->assertCount(1, $cashCancelled->json('data.items'));
        $this->assertSame('TT-BEN-CASH-03', $cashCancelled->json('data.items.0.order_id'));

        // Filter all_with_archive -> semua 3 baris
        $allArchive = $this->withToken($bendaharaToken)->getJson('/api/v1/bendahara/midtrans?status=all_with_archive')->assertOk();
        $this->assertCount(3, $allArchive->json('data.items'));

        $this->withToken($bendaharaToken)->postJson("/api/v1/bendahara/midtrans/{$txPending->id}/sync")->assertOk();
        $this->withToken($bendaharaToken)->postJson("/api/v1/bendahara/tunggakan/{$t2->id}/pay")->assertOk();
        $this->withToken($bendaharaToken)->get("/api/v1/bendahara/tagihan/{$t2->id}/bukti-pdf")->assertOk();
        $this->withToken($bendaharaToken)->getJson("/api/v1/bendahara/rekap?periode={$periode}")->assertOk();
        $this->withToken($bendaharaToken)->getJson("/api/v1/bendahara/pelanggan?periode={$periode}")->assertOk()->assertJsonPath('data.selected_periode', $periode);
    }

    public function test_avatar_upload_admin_settings_direct_tarif_pdf_export_and_cater_write_scope(): void
    {
        \Illuminate\Support\Facades\Storage::fake('public');

        $adminToken = $this->postJson('/api/v1/auth/login', [
            'username' => 'admin1',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        $caterToken = $this->postJson('/api/v1/auth/login', [
            'username' => 'cater1',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        // 1. Upload & hapus foto profil
        $this->app['auth']->forgetGuards();
        $fakePng = \Illuminate\Http\UploadedFile::fake()->createWithContent(
            'avatar.png',
            base64_decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==')
        );
        $upload = $this->withToken($adminToken)
            ->post('/api/v1/auth/avatar', ['avatar' => $fakePng], ['Accept' => 'application/json'])
            ->assertOk();
        $this->assertNotNull($upload->json('data.avatar_url'));
        $adminUser = User::where('username', 'admin1')->firstOrFail();
        $this->get("/api/v1/media/avatars/{$adminUser->id}")->assertOk();
        $this->withToken($adminToken)->deleteJson('/api/v1/auth/avatar')->assertOk();

        // 2. Default require_tarif_approval = false -> Admin langsung menetapkan tarif aktif
        $gol = Golongan::firstOrFail();
        $this->withToken($adminToken)
            ->postJson('/api/v1/admin/tarif/propose', [
                'golongan_id' => $gol->id,
                'tarif_per_m3' => 3200,
                'biaya_abodemen' => 5000,
                'berlaku_mulai' => now()->toDateString(),
            ])
            ->assertCreated()
            ->assertJsonPath('data.status', 'aktif');

        // 3. Master Pelanggan PDF export + Detail riwayat_cater & riwayat_pembayaran + Periode filter tahun
        $pelanggan = Pelanggan::firstOrFail();
        $this->withToken($adminToken)->get('/api/v1/admin/pelanggan/export/pdf')->assertOk();
        $this->withToken($adminToken)
            ->getJson("/api/v1/admin/pelanggan/{$pelanggan->id}")
            ->assertOk()
            ->assertJsonStructure(['data' => ['pelanggan', 'usage_chart', 'riwayat_cater', 'riwayat_pembayaran']]);

        $year = now()->format('Y');
        $this->withToken($adminToken)
            ->getJson("/api/v1/admin/periode?tahun={$year}")
            ->assertOk()
            ->assertJsonPath('meta.selected_year', $year)
            ->assertJsonStructure(['data' => [['estimasi_pendapatan', 'pendapatan_real', 'total_pelanggan', 'volume_air_m3']]]);

        // 4. Cater Read-Only vs Read/Write + isolasi jalur penugasan
        $jalur01 = Jalur::where('kode_jalur', '01')->firstOrFail();
        $jalur02 = Jalur::where('kode_jalur', '02')->firstOrFail();

        $this->app['auth']->forgetGuards();
        $this->withToken($caterToken)->postJson('/api/v1/cater/customers', [
            'jalur_id' => $jalur01->id,
            'golongan_id' => $gol->id,
            'nama_lengkap' => 'Warga Ditolak ReadOnly',
            'alamat' => 'Jl. Test',
            'stan_awal' => 0,
        ])->assertForbidden();

        // Admin aktifkan cater_customer_write_enabled
        $this->app['auth']->forgetGuards();
        $this->withToken($adminToken)
            ->putJson('/api/v1/admin/settings', ['cater_customer_write_enabled' => true])
            ->assertOk();

        // Cater boleh tambah di Jalur 01 (penugasannya), ditolak 403 di Jalur 02
        $this->app['auth']->forgetGuards();
        $this->withToken($caterToken)->getJson('/api/v1/cater/customers/form-meta')->assertOk();
        $created = $this->withToken($caterToken)->postJson('/api/v1/cater/customers', [
            'jalur_id' => $jalur01->id,
            'golongan_id' => $gol->id,
            'nama_lengkap' => 'Warga Baru Jalur 01',
            'alamat' => 'Blok A No. 7',
            'stan_awal' => 10,
        ])->assertCreated();
        $newId = $created->json('data.id');

        $this->withToken($caterToken)->putJson("/api/v1/cater/customers/{$newId}", [
            'golongan_id' => $gol->id,
            'nama_lengkap' => 'Warga Baru Jalur 01 Revisi',
            'alamat' => 'Blok A No. 7B',
            'stan_awal' => 12,
        ])->assertOk();

        $this->withToken($caterToken)->postJson('/api/v1/cater/customers', [
            'jalur_id' => $jalur02->id,
            'golongan_id' => $gol->id,
            'nama_lengkap' => 'Warga Luar Jalur',
            'alamat' => 'Blok B',
            'stan_awal' => 0,
        ])->assertForbidden();
    }

    public function test_fourteen_point_upgrades_phone_login_golongan_admin_cater_multicater_impersonate_and_reports(): void
    {
        $adminToken = $this->postJson('/api/v1/auth/login', [
            'username' => 'admin1',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        // 1. Poin #2: Admin tambah, ubah, hapus Jenis Tarif (Golongan)
        $golRes = $this->withToken($adminToken)->postJson('/api/v1/admin/golongan', [
            'kode_golongan' => 'IND',
            'nama_golongan' => 'Industri Kecil',
            'deskripsi' => 'Usaha skala kecil',
            'tarif_per_m3' => 4500,
            'biaya_abodemen' => 7500,
        ])->assertCreated();
        $golId = $golRes->json('data.id');
        $this->withToken($adminToken)->putJson("/api/v1/admin/golongan/{$golId}", [
            'kode_golongan' => 'IND',
            'nama_golongan' => 'Industri UMKM',
        ])->assertOk();
        $this->withToken($adminToken)->deleteJson("/api/v1/admin/golongan/{$golId}")->assertOk();

        // 2. Poin #4: Multi-Cater per Jalur
        $jalur01 = Jalur::where('kode_jalur', '01')->firstOrFail();
        $cater1 = User::where('username', 'cater1')->firstOrFail();
        $cater2 = User::where('username', 'cater2')->firstOrFail();
        $this->withToken($adminToken)->postJson("/api/v1/admin/jalur/{$jalur01->id}/assign", [
            'user_ids' => [$cater1->id, $cater2->id],
        ])->assertOk();
        $jalursList = $this->withToken($adminToken)->getJson('/api/v1/admin/jalur')->assertOk()->json('data.jalurs');
        $j01Data = collect($jalursList)->firstWhere('id', $jalur01->id);
        $this->assertCount(2, $j01Data['cater_ids']);

        // 3. Poin #3: Admin otomatis ter-assign semua jalur, bisa catat langsung, ubah stan, & batalkan stan
        $pullAdmin = $this->withToken($adminToken)->getJson('/api/v1/cater/sync/pull')->assertOk();
        $this->assertGreaterThanOrEqual(Jalur::where('is_active', true)->count(), count($pullAdmin->json('data.jalur_penugasan')));

        $pelanggan = Pelanggan::where('jalur_id', $jalur01->id)->firstOrFail();
        $periode = PeriodePencatatan::active()->periode;
        $readRes = $this->withToken($adminToken)->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) \Illuminate\Support\Str::uuid(),
            'pelanggan_id' => $pelanggan->id,
            'periode' => $periode,
            'stan_kini' => (int) $pelanggan->stan_awal + 10,
            'tipe_pembacaan' => 'normal',
        ])->assertCreated();
        $readingId = $readRes->json('data.reading.id');

        // Cek pullSync menampilkan cater_name
        $pullAfter = $this->withToken($adminToken)->getJson('/api/v1/cater/sync/pull')->assertOk();
        $custMatch = collect($pullAfter->json('data.pelanggan'))->firstWhere('id', $pelanggan->id);
        $this->assertNotEmpty($custMatch['catatan_periode_ini']['cater_name'] ?? null);

        // Admin edit stan langsung
        $this->withToken($adminToken)->putJson("/api/v1/cater/readings/{$readingId}", [
            'stan_kini' => (int) $pelanggan->stan_awal + 15,
            'alasan' => 'Koreksi langsung oleh Admin',
        ])->assertOk()->assertJsonPath('data.pemakaian_m3', 15);

        // Admin batalkan catatan meter langsung
        $this->withToken($adminToken)->deleteJson("/api/v1/cater/readings/{$readingId}")->assertOk();

        // 4. Poin #8: Tambah nomor telepon user & login menggunakan nomor telepon (08xx & 628xx)
        $roleIds = [$cater1->role_id];
        $this->withToken($adminToken)->putJson("/api/v1/admin/users/{$cater1->id}", [
            'name' => $cater1->name,
            'username' => $cater1->username,
            'email' => $cater1->email,
            'phone' => '+62 812-3456-7890',
            'role_ids' => $roleIds,
            'is_active' => true,
        ])->assertOk();

        $this->app['auth']->forgetGuards();
        $this->postJson('/api/v1/auth/login', [
            'username' => '081234567890',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->assertJsonPath('data.user.phone', '081234567890');

        $this->postJson('/api/v1/auth/login', [
            'username' => '6281234567890',
            'password' => 'TirtaTama2026!',
        ])->assertOk();

        // 5. Poin #13: Admin Login-As (Impersonate) & Stop Impersonate kembali ke Admin
        $this->app['auth']->forgetGuards();
        $impRes = $this->withToken($adminToken)
            ->postJson("/api/v1/admin/users/{$cater1->id}/impersonate")
            ->assertOk()
            ->assertJsonPath('data.user.username', 'cater1')
            ->assertJsonPath('data.impersonated_by.username', 'admin1');
        $impToken = $impRes->json('data.token');

        $this->app['auth']->forgetGuards();
        $this->withToken($impToken)
            ->postJson('/api/v1/auth/stop-impersonate')
            ->assertOk()
            ->assertJsonPath('data.user.username', 'admin1');

        // 6. Poin #5: Filter Tahun pada Analitik Pimpinan + Poin #11 TTD PDF
        $pimpinanToken = $this->postJson('/api/v1/auth/login', [
            'username' => 'pimpinan',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        $this->app['auth']->forgetGuards();
        $year = now()->format('Y');
        $this->withToken($pimpinanToken)
            ->getJson("/api/v1/pimpinan/dashboard?mode=tahunan&tahun={$year}")
            ->assertOk()
            ->assertJsonPath('data.mode', 'tahunan')
            ->assertJsonPath('data.tahun', $year)
            ->assertJsonCount(12, 'data.chart_volume.labels');

        $this->withToken($pimpinanToken)
            ->get("/api/v1/pimpinan/laporan/export/pdf?periode={$periode}")
            ->assertOk();

        // 7. Poin #7 & #9: Bendahara Detail Setoran Cater + Grouped Tunggakan + Batch Direct Cash
        $bendaharaToken = $this->postJson('/api/v1/auth/login', [
            'username' => 'bendahara',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        $this->app['auth']->forgetGuards();
        $this->withToken($bendaharaToken)
            ->getJson("/api/v1/bendahara/setoran/{$cater1->id}/detail?tahun={$year}")
            ->assertOk()
            ->assertJsonStructure(['data' => ['cater', 'summary', 'available_years', 'available_periodes', 'pembayaran_cash', 'riwayat_setoran']]);

        // Buat 2 tagihan belum bayar untuk pelanggan yang sama agar cek grouping 1 pelanggan = 2 bulan
        $tarif = VersiTarif::where('status', 'aktif')->firstOrFail();
        $r1 = PembacaanMeter::create([
            'client_submission_id' => (string) \Illuminate\Support\Str::uuid(),
            'pelanggan_id' => $pelanggan->id,
            'cater_id' => $cater1->id,
            'periode' => '2026-09',
            'tanggal_baca' => now(),
            'stan_lalu' => 10,
            'stan_kini' => 15,
            'pemakaian_m3' => 5,
            'tipe_pembacaan' => 'normal',
            'status_validasi' => 'tervalidasi',
        ]);
        $tA = Tagihan::create([
            'nomor_tagihan' => 'INV-GRP-01',
            'pelanggan_id' => $pelanggan->id,
            'pembacaan_meter_id' => $r1->id,
            'versi_tarif_id' => $tarif->id,
            'periode' => '2026-09',
            'pemakaian_m3' => 5,
            'tarif_per_m3_snapshot' => 2500,
            'biaya_pemakaian' => 12500,
            'biaya_abodemen' => 5000,
            'total_tagihan' => 17500,
            'status' => 'belum_bayar',
            'jatuh_tempo' => now()->addDays(10)->toDateString(),
        ]);
        $r2 = PembacaanMeter::create([
            'client_submission_id' => (string) \Illuminate\Support\Str::uuid(),
            'pelanggan_id' => $pelanggan->id,
            'cater_id' => $cater1->id,
            'periode' => '2026-10',
            'tanggal_baca' => now(),
            'stan_lalu' => 15,
            'stan_kini' => 21,
            'pemakaian_m3' => 6,
            'tipe_pembacaan' => 'normal',
            'status_validasi' => 'tervalidasi',
        ]);
        $tB = Tagihan::create([
            'nomor_tagihan' => 'INV-GRP-02',
            'pelanggan_id' => $pelanggan->id,
            'pembacaan_meter_id' => $r2->id,
            'versi_tarif_id' => $tarif->id,
            'periode' => '2026-10',
            'pemakaian_m3' => 6,
            'tarif_per_m3_snapshot' => 2500,
            'biaya_pemakaian' => 15000,
            'biaya_abodemen' => 5000,
            'total_tagihan' => 20000,
            'status' => 'belum_bayar',
            'jatuh_tempo' => now()->addDays(10)->toDateString(),
        ]);

        $tungRes = $this->withToken($bendaharaToken)
            ->getJson("/api/v1/bendahara/tunggakan?jalur_id={$jalur01->id}")
            ->assertOk();
        $grp = collect($tungRes->json('data.customers'))->firstWhere('pelanggan_id', $pelanggan->id);
        $this->assertNotNull($grp);
        $this->assertSame(2, $grp['jumlah_bulan']);
        $this->assertSame(37500, $grp['total_tunggakan']);

        $this->withToken($bendaharaToken)
            ->postJson('/api/v1/bendahara/payments/batch', [
                'tagihan_ids' => [$tA->id, $tB->id],
            ])
            ->assertOk()
            ->assertJsonPath('data.count', 2);

        $this->withToken($bendaharaToken)
            ->get("/api/v1/bendahara/rekap/export/pdf?periode={$periode}")
            ->assertOk();
    }

    public function test_ten_point_and_four_revisions_qris_gateway_periode_activate_cancel_pay_setoran_adjust_and_disconnect(): void
    {
        \Illuminate\Support\Facades\Storage::fake('public');

        $adminToken = $this->postJson('/api/v1/auth/login', [
            'username' => 'admin1',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        $bendaharaToken = $this->postJson('/api/v1/auth/login', [
            'username' => 'bendahara',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        $pimpinanToken = $this->postJson('/api/v1/auth/login', [
            'username' => 'pimpinan',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        $cater1 = User::where('username', 'cater1')->firstOrFail();
        $jalur01 = Jalur::where('kode_jalur', '01')->firstOrFail();
        $pelanggan = Pelanggan::where('jalur_id', $jalur01->id)->orderBy('id')->firstOrFail();

        // 1. Poin #1: Jadikan Aktif periode lampau TIDAK tertimpa auto-rollover saat periodeIndex dipanggil ulang
        $this->app['auth']->forgetGuards();
        $this->withToken($adminToken)->getJson('/api/v1/admin/periode')->assertOk();
        $oldPer = PeriodePencatatan::create([
            'periode' => '2026-10',
            'tanggal_mulai' => '2026-10-01',
            'tanggal_selesai' => '2026-10-31',
            'jatuh_tempo_hari' => 25,
            'status' => 'dibuka',
            'is_aktif' => false,
        ]);
        $this->withToken($adminToken)->postJson("/api/v1/admin/periode/{$oldPer->id}/activate")->assertOk();
        $listAfter = $this->withToken($adminToken)->getJson('/api/v1/admin/periode')->assertOk();
        $oldRow = collect($listAfter->json('data'))->firstWhere('periode', '2026-10');
        $this->assertTrue((bool) ($oldRow['is_aktif'] ?? false));

        // 2. Revisi #2: Upload gambar QRIS statis PNG -> server decode otomatis & ekstrak Merchant Name/City
        $qrisService = app(\App\Services\QrisDynamicService::class);
        $pngBinary = $qrisService->renderPngBinary(\App\Services\QrisDynamicService::demoStaticQris());
        $qrisFile = \Illuminate\Http\UploadedFile::fake()->createWithContent('qris_statis.png', $pngBinary);

        $uploadRes = $this->withToken($adminToken)
            ->post('/api/v1/admin/settings/qris-image', ['qris_image' => $qrisFile], ['Accept' => 'application/json'])
            ->assertOk();
        $this->assertTrue((bool) $uploadRes->json('data.gateway.qris_configured'));
        $this->assertSame('KP-SPAMS TIRTA TAMA', $uploadRes->json('data.gateway.merchant_name'));
        $this->assertNotEmpty($uploadRes->json('data.gateway.listener_secret'));

        // 3. Poin #5 + #6 + #7: Payment Gateway ON/OFF & Admin Batalkan Pelunasan
        $tarif = VersiTarif::where('golongan_id', $pelanggan->golongan_id)->where('status', 'aktif')->firstOrFail();
        $bills = [];
        foreach (['2026-08', '2026-09', '2026-10'] as $idx => $per) {
            $reading = PembacaanMeter::create([
                'client_submission_id' => (string) \Illuminate\Support\Str::uuid(),
                'pelanggan_id' => $pelanggan->id,
                'cater_id' => $cater1->id,
                'periode' => $per,
                'tanggal_baca' => now(),
                'stan_lalu' => 100 + ($idx * 10),
                'stan_kini' => 110 + ($idx * 10),
                'pemakaian_m3' => 10,
                'tipe_pembacaan' => 'normal',
                'status_validasi' => 'tervalidasi',
            ]);
            $bills[$per] = Tagihan::create([
                'nomor_tagihan' => 'INV-NEW-' . str_replace('-', '', $per),
                'pelanggan_id' => $pelanggan->id,
                'pembacaan_meter_id' => $reading->id,
                'versi_tarif_id' => $tarif->id,
                'periode' => $per,
                'pemakaian_m3' => 10,
                'tarif_per_m3_snapshot' => 2500,
                'biaya_pemakaian' => 25000,
                'biaya_abodemen' => 5000,
                'total_tagihan' => 30000,
                'status' => 'belum_bayar',
                'jatuh_tempo' => now()->addDays(10)->toDateString(),
            ]);
        }

        // Cek Poin #10: detail pelanggan menyertakan rata_rata_pemakaian_m3 & tunggakan
        $detailPel = $this->withToken($adminToken)
            ->getJson("/api/v1/admin/pelanggan/{$pelanggan->id}")
            ->assertOk();
        $this->assertEquals(10.0, (float) $detailPel->json('data.pelanggan.rata_rata_pemakaian_m3'));
        $this->assertCount(3, $detailPel->json('data.tunggakan'));

        // Cek Revisi #4: 3 bulan berturut-turut -> needs_action = true, Bendahara ajukan pemutusan, Admin/Pimpinan ubah status
        $this->app['auth']->forgetGuards();
        $tungRes = $this->withToken($bendaharaToken)->getJson('/api/v1/bendahara/tunggakan')->assertOk();
        $custRow = collect($tungRes->json('data.customers'))->firstWhere('pelanggan_id', $pelanggan->id);
        $this->assertTrue((bool) ($custRow['needs_action'] ?? false));
        $this->assertSame(3, (int) ($custRow['consecutive_unpaid_months'] ?? 0));

        // Bendahara ajukan pemutusan sementara
        $this->withToken($bendaharaToken)
            ->postJson("/api/v1/bendahara/pelanggan/{$pelanggan->id}/request-disconnect", [
                'alasan' => 'Menunggak 3 bulan berturut-turut tanpa konfirmasi.',
            ])
            ->assertCreated();

        // Admin ubah status langsung menjadi putus_sementara -> otomatis menyelesaikan pengajuan
        $this->app['auth']->forgetGuards();
        $this->withToken($adminToken)
            ->postJson("/api/v1/pelanggan/{$pelanggan->id}/status", [
                'status' => 'putus_sementara',
                'alasan' => 'Pemutusan sementara ditindaklanjuti Admin.',
            ])
            ->assertOk()
            ->assertJsonPath('data.status', 'putus_sementara');
        $this->assertSame('putus_sementara', $pelanggan->fresh()->status);

        // Kembalikan ke aktif untuk uji pembayaran & setoran
        $this->withToken($adminToken)
            ->postJson("/api/v1/pelanggan/{$pelanggan->id}/status", ['status' => 'aktif'])
            ->assertOk();

        // Matikan Payment Gateway -> checkout harus 403 & Portal Web menyembunyikan tombol Cashless
        $this->withToken($adminToken)
            ->putJson('/api/v1/admin/settings', ['payment_gateway_enabled' => false])
            ->assertOk()
            ->assertJsonPath('data.payment_gateway_enabled', false);

        $this->postJson("/api/v1/public/bills/{$pelanggan->nomor_id_pelanggan}/checkout", [
            'tagihan_id' => $bills['2026-08']->id,
        ])->assertForbidden();

        $this->withToken($adminToken)
            ->postJson('/api/v1/cater/payments/midtrans/qris', [
                'tagihan_ids' => [$bills['2026-08']->id],
            ])->assertForbidden();

        $this->flushHeaders();
        $this->app['auth']->forgetGuards();
        $this->get('/cek-tagihan?id=' . $pelanggan->nomor_id_pelanggan)
            ->assertOk()
            ->assertDontSee('Bayar QRIS Cashless');

        // Nyalakan kembali Payment Gateway + atur custom X-Listener-Secret -> Uji Webhook wajib diblokir 422 sebelum komunikasi real
        $this->withToken($adminToken)
            ->putJson('/api/v1/admin/settings', [
                'payment_gateway_enabled' => true,
                'android_listener_secret' => 'custom-secret-sitirta-99',
            ])
            ->assertOk()
            ->assertJsonPath('data.gateway.listener_secret', 'custom-secret-sitirta-99')
            ->assertJsonPath('data.gateway.listener_connected', false);

        $qrisSession = $this->withToken($adminToken)
            ->postJson('/api/v1/cater/payments/midtrans/qris', [
                'tagihan_ids' => [$bills['2026-08']->id],
            ])->assertCreated();
        $orderId = $qrisSession->json('data.order_id');
        $txRecord = \App\Models\TransaksiPaymentGateway::where('order_id', $orderId)->firstOrFail();

        // Cek endpoint detail transaksi Cashless saat pending -> mengembalikan qr_string aktif
        $this->app['auth']->forgetGuards();
        $this->withToken($bendaharaToken)
            ->getJson("/api/v1/bendahara/midtrans/{$txRecord->id}")
            ->assertOk()
            ->assertJsonPath('data.transaction_status', 'pending')
            ->assertJsonPath('data.order_id', $orderId);
        $this->assertNotEmpty(
            $this->withToken($bendaharaToken)->getJson("/api/v1/bendahara/midtrans/{$txRecord->id}")->json('data.qr_string')
        );
        $this->app['auth']->forgetGuards();

        // Sebelum ada komunikasi dari aplikasi Notif Listener -> Uji Webhook harus ditolak 422
        $this->withToken($adminToken)
            ->postJson('/api/v1/admin/settings/qris-test', ['order_id' => $orderId])
            ->assertStatus(422)
            ->assertJsonPath('listener_connected', false);

        // Aplikasi Jualan Notification Listener mengirim Test Koneksi dengan HMAC-SHA256 (X-Timestamp + X-Signature)
        $ts = (string) time();
        $testBody = json_encode(['device_id' => 'android-device', 'app_version' => '0.1.0']);
        $sig = hash_hmac('sha256', $ts . '.' . $testBody, 'custom-secret-sitirta-99');

        $this->call(
            'POST',
            '/api/v1/webhooks/android-listener/listener/test-connection',
            [],
            [],
            [],
            [
                'CONTENT_TYPE' => 'application/json',
                'HTTP_ACCEPT' => 'application/json',
                'HTTP_X_TIMESTAMP' => $ts,
                'HTTP_X_SIGNATURE' => $sig,
                'HTTP_X_IDEMPOTENCY_KEY' => 'test-' . $ts,
            ],
            $testBody
        )
            ->assertOk()
            ->assertJsonPath('connected', true);

        // Juga pastikan format payload real Jualan Listener (`amount`, `source_app`, `raw_text`) dengan HMAC diterima
        $payBody = json_encode([
            'amount' => 12345,
            'source_app' => 'id.dana',
            'reference' => 'REF-TEST',
            'raw_text' => 'Pembayaran berhasil Rp12.345',
            'metadata' => ['from' => 'android_listener'],
        ]);
        $paySig = hash_hmac('sha256', $ts . '.' . $payBody, 'custom-secret-sitirta-99');
        $this->call(
            'POST',
            '/api/v1/webhooks/android-listener',
            [],
            [],
            [],
            [
                'CONTENT_TYPE' => 'application/json',
                'HTTP_ACCEPT' => 'application/json',
                'HTTP_X_TIMESTAMP' => $ts,
                'HTTP_X_SIGNATURE' => $paySig,
            ],
            $payBody
        )
            ->assertOk()
            ->assertJsonPath('parsed_amount', 12345);

        // Setelah komunikasi real terjalin -> Uji Webhook sekarang berfungsi dan melunasi tagihan
        $this->withToken($adminToken)
            ->postJson('/api/v1/admin/settings/qris-test', ['order_id' => $orderId])
            ->assertOk()
            ->assertJsonPath('matched', true);
        $this->assertSame('lunas', $bills['2026-08']->fresh()->status);

        // Cek endpoint detail transaksi Cashless setelah lunas -> memuat listener_log lengkap
        $this->app['auth']->forgetGuards();
        $settledDetail = $this->withToken($bendaharaToken)
            ->getJson("/api/v1/bendahara/midtrans/{$txRecord->id}")
            ->assertOk()
            ->assertJsonPath('data.transaction_status', 'settlement')
            ->assertJsonPath('data.listener_log.settled_via', 'android_listener_webhook');
        $this->assertNotEmpty($settledDetail->json('data.listener_log.listener_text'));
        $this->app['auth']->forgetGuards();

        // Poin #5: Admin batalkan pelunasan yang baru saja lunas -> kembali ke belum_bayar
        $payRow = Pembayaran::where('tagihan_id', $bills['2026-08']->id)->firstOrFail();
        $this->withToken($adminToken)
            ->deleteJson("/api/v1/cater/payments/{$payRow->id}", ['alasan' => 'Uji batal pelunasan Admin'])
            ->assertOk();
        $this->assertSame('belum_bayar', $bills['2026-08']->fresh()->status);

        // Revisi #3: Ubah nominal setor Cater langsung tanpa ACC Pimpinan via toggle skip_setoran_approval
        $caterToken = $this->postJson('/api/v1/auth/login', [
            'username' => 'cater1',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        $this->app['auth']->forgetGuards();
        $this->withToken($caterToken)->postJson('/api/v1/cater/payments', [
            'client_submission_id' => (string) \Illuminate\Support\Str::uuid(),
            'tagihan_id' => $bills['2026-09']->id,
        ])->assertCreated();
        $this->withToken($caterToken)->postJson('/api/v1/cater/payments', [
            'client_submission_id' => (string) \Illuminate\Support\Str::uuid(),
            'tagihan_id' => $bills['2026-10']->id,
        ])->assertCreated();

        $this->app['auth']->forgetGuards();
        $setoranRes = $this->withToken($bendaharaToken)
            ->postJson("/api/v1/bendahara/setoran/{$cater1->id}/verify", [
                'nominal_fisik' => 40000,
                'catatan' => 'Setor awal 40rb',
            ])->assertOk();
        $setoranId = $setoranRes->json('data.id');

        // Default skip_setoran_approval = false -> Bendahara tunggal ditolak 403
        $this->withToken($bendaharaToken)
            ->putJson("/api/v1/bendahara/setoran/{$setoranId}/adjust", [
                'nominal_fisik' => 60000,
                'catatan' => 'Ubah jadi lunas',
            ])->assertForbidden();

        // Admin aktifkan skip_setoran_approval = true -> Bendahara bisa langsung ubah nominal setor
        $this->app['auth']->forgetGuards();
        $this->withToken($adminToken)
            ->putJson('/api/v1/admin/settings', ['skip_setoran_approval' => true])
            ->assertOk();

        $this->app['auth']->forgetGuards();
        $this->withToken($bendaharaToken)
            ->putJson("/api/v1/bendahara/setoran/{$setoranId}/adjust", [
                'nominal_fisik' => 60000,
                'catatan' => 'Koreksi fisik sesuai hitungan ulang',
            ])
            ->assertOk()
            ->assertJsonPath('data.nominal_fisik', 60000)
            ->assertJsonPath('data.sisa_sesudah', 0)
            ->assertJsonPath('data.status', 'masuk_kas');
    }

    public function test_bendahara_customer_permissions_reading_edit_cancel_payment_setoran_revision_badge_and_notification_read(): void
    {
        $bendahara = User::where('username', 'bendahara')->firstOrFail();
        $cater1 = User::where('username', 'cater1')->firstOrFail();
        $jalur01 = Jalur::where('kode_jalur', '01')->firstOrFail();
        $pelanggan = Pelanggan::where('jalur_id', $jalur01->id)->orderBy('id')->firstOrFail();
        $tarif = VersiTarif::where('golongan_id', $pelanggan->golongan_id)->where('status', 'aktif')->firstOrFail();

        $bendaharaToken = $this->postJson('/api/v1/auth/login', [
            'username' => 'bendahara',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        $caterToken = $this->postJson('/api/v1/auth/login', [
            'username' => 'cater1',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        // 1. Bendahara tanpa penugasan jalur -> can_manage_customer = false, edit/hapus dibatasi 403
        $this->app['auth']->forgetGuards();
        $this->withToken($bendaharaToken)
            ->getJson("/api/v1/bendahara/pelanggan/{$pelanggan->id}")
            ->assertOk()
            ->assertJsonPath('data.pelanggan.can_manage_customer', false);

        $this->withToken($bendaharaToken)
            ->putJson("/api/v1/bendahara/pelanggan/{$pelanggan->id}", [
                'golongan_id' => $pelanggan->golongan_id,
                'nama_lengkap' => $pelanggan->nama_lengkap,
                'alamat' => 'Alamat Coba Edit Luar Jalur',
                'stan_awal' => $pelanggan->stan_awal,
                'status' => 'aktif',
            ])
            ->assertForbidden();

        // Assign jalur01 ke user bendahara -> can_manage_customer = true & edit berhasil
        \App\Models\PenugasanCater::create([
            'user_id' => $bendahara->id,
            'jalur_id' => $jalur01->id,
            'is_active' => true,
            'tanggal_mulai' => now()->toDateString(),
        ]);

        $this->withToken($bendaharaToken)
            ->getJson("/api/v1/bendahara/pelanggan/{$pelanggan->id}")
            ->assertOk()
            ->assertJsonPath('data.pelanggan.can_manage_customer', true);

        $this->withToken($bendaharaToken)
            ->putJson("/api/v1/bendahara/pelanggan/{$pelanggan->id}", [
                'golongan_id' => $pelanggan->golongan_id,
                'nama_lengkap' => $pelanggan->nama_lengkap,
                'alamat' => 'Alamat Baru Dalam Jalur Tugas',
                'stan_awal' => $pelanggan->stan_awal,
                'status' => 'aktif',
            ])
            ->assertOk();

        // 2. Bendahara ubah stan meter & batalkan pelunasan dari Pelanggan & Bayar
        $reading = PembacaanMeter::create([
            'client_submission_id' => (string) \Illuminate\Support\Str::uuid(),
            'pelanggan_id' => $pelanggan->id,
            'cater_id' => $cater1->id,
            'periode' => '2026-11',
            'tanggal_baca' => now(),
            'stan_lalu' => 100,
            'stan_kini' => 110,
            'pemakaian_m3' => 10,
            'tipe_pembacaan' => 'normal',
            'status_validasi' => 'tervalidasi',
        ]);
        $tagihan = Tagihan::create([
            'nomor_tagihan' => 'INV-BND-EDIT-01',
            'pelanggan_id' => $pelanggan->id,
            'pembacaan_meter_id' => $reading->id,
            'versi_tarif_id' => $tarif->id,
            'periode' => '2026-11',
            'pemakaian_m3' => 10,
            'tarif_per_m3_snapshot' => 2500,
            'biaya_pemakaian' => 25000,
            'biaya_abodemen' => 5000,
            'total_tagihan' => 30000,
            'status' => 'belum_bayar',
            'jatuh_tempo' => now()->addDays(10)->toDateString(),
        ]);

        // Ubah stan meter 110 -> 115 (15 m3 * 2500 + 5000 = 42500)
        $this->withToken($bendaharaToken)
            ->putJson("/api/v1/bendahara/readings/{$reading->id}", [
                'stan_kini' => 115,
                'alasan' => 'Koreksi salah baca dari loket Bendahara',
            ])
            ->assertOk()
            ->assertJsonPath('data.stan_kini', 115)
            ->assertJsonPath('data.pemakaian_m3', 15)
            ->assertJsonPath('data.total_tagihan', 42500);

        // Bayar tunai via Cater -> cek setoranCaterDetail membawa detail reading + revisi badge
        $this->app['auth']->forgetGuards();
        $payRes = $this->withToken($caterToken)->postJson('/api/v1/cater/payments', [
            'client_submission_id' => (string) \Illuminate\Support\Str::uuid(),
            'tagihan_id' => $tagihan->id,
        ])->assertCreated();
        $pembayaranId = (int) $payRes->json('data.pembayaran.id');

        $this->app['auth']->forgetGuards();
        $setoranRes = $this->withToken($bendaharaToken)
            ->postJson("/api/v1/bendahara/setoran/{$cater1->id}/verify", [
                'nominal_fisik' => 42500,
                'catatan' => 'Setor penuh',
            ])->assertOk();
        $setoranId = (int) $setoranRes->json('data.id');

        // Ajukan revisi salah setor -> riwayat setoran wajib punya koreksi_status = menunggu
        $this->withToken($bendaharaToken)
            ->postJson("/api/v1/bendahara/setoran/{$setoranId}/report-error", [
                'alasan_koreksi' => 'Salah catat lembar uang fisik',
            ])->assertOk();

        $detailSetoran = $this->withToken($bendaharaToken)
            ->getJson("/api/v1/bendahara/setoran/{$cater1->id}/detail")
            ->assertOk();
        $cashItem = collect($detailSetoran->json('data.pembayaran_cash'))->firstWhere('id', $pembayaranId);
        $this->assertSame(115, (int) ($cashItem['stan_kini'] ?? 0));
        $this->assertSame($reading->id, (int) ($cashItem['reading_id'] ?? 0));

        $revRow = collect($detailSetoran->json('data.riwayat_setoran'))->firstWhere('id', $setoranId);
        $this->assertSame('menunggu', $revRow['koreksi_status'] ?? null);

        // Detail pelanggan Bendahara juga memuat stan_lalu/stan_kini di riwayat_pembayaran & Bendahara bisa batalkan pelunasan
        $pelShow = $this->withToken($bendaharaToken)
            ->getJson("/api/v1/bendahara/pelanggan/{$pelanggan->id}")
            ->assertOk();
        $payHist = collect($pelShow->json('data.riwayat_pembayaran'))->firstWhere('id', $pembayaranId);
        $this->assertSame(115, (int) ($payHist['stan_kini'] ?? 0));

        $this->withToken($bendaharaToken)
            ->deleteJson("/api/v1/bendahara/payments/{$pembayaranId}", ['alasan' => 'Batal dari Pelanggan & Bayar'])
            ->assertOk();
        $this->assertSame('belum_bayar', $tagihan->fresh()->status);

        // 3. Notifikasi: target_route & mark-as-read per item
        $this->app['auth']->forgetGuards();
        $this->withToken($caterToken)->postJson("/api/v1/cater/readings/{$reading->id}/report-error", [
            'alasan_koreksi' => 'Salah input angka di lapangan',
            'stan_usulan' => 116,
        ])->assertCreated();

        $adminToken = $this->postJson('/api/v1/auth/login', [
            'username' => 'admin1',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        $this->app['auth']->forgetGuards();
        $notifRes = $this->withToken($adminToken)->getJson('/api/v1/notifications')->assertOk();
        $firstNotif = $notifRes->json('data.items.0');
        $this->assertNotNull($firstNotif);
        $this->assertSame('/admin/koreksi', $firstNotif['target_route']);
        $this->assertNull($firstNotif['read_at']);

        $this->withToken($adminToken)
            ->postJson("/api/v1/notifications/{$firstNotif['id']}/read")
            ->assertOk()
            ->assertJsonPath('data.unread_count', 0);
    }

    public function test_inactive_and_putus_sementara_hidden_from_cater_and_portal_shows_reactivation_notice_on_payment(): void
    {
        $cater1 = User::where('username', 'cater1')->firstOrFail();
        $jalur01 = Jalur::where('kode_jalur', '01')->firstOrFail();
        $pelanggan = Pelanggan::where('jalur_id', $jalur01->id)->orderBy('id')->get();
        $pPutus = $pelanggan[0];
        $pNonaktif = $pelanggan[1];
        $tarif = VersiTarif::where('golongan_id', $pPutus->golongan_id)->where('status', 'aktif')->firstOrFail();

        // Buat tagihan belum bayar sebelum diputus sementara
        $r = PembacaanMeter::create([
            'client_submission_id' => (string) \Illuminate\Support\Str::uuid(),
            'pelanggan_id' => $pPutus->id,
            'cater_id' => $cater1->id,
            'periode' => '2026-10',
            'tanggal_baca' => now(),
            'stan_lalu' => 10,
            'stan_kini' => 20,
            'pemakaian_m3' => 10,
            'tipe_pembacaan' => 'normal',
            'status_validasi' => 'tervalidasi',
        ]);
        $bill = Tagihan::create([
            'nomor_tagihan' => 'INV-PUTUS-01',
            'pelanggan_id' => $pPutus->id,
            'pembacaan_meter_id' => $r->id,
            'versi_tarif_id' => $tarif->id,
            'periode' => '2026-10',
            'pemakaian_m3' => 10,
            'tarif_per_m3_snapshot' => 2500,
            'biaya_pemakaian' => 25000,
            'biaya_abodemen' => 5000,
            'total_tagihan' => 30000,
            'status' => 'belum_bayar',
            'jatuh_tempo' => now()->addDays(10)->toDateString(),
        ]);

        // Ubah status menjadi putus_sementara & nonaktif
        $pPutus->update(['status' => 'putus_sementara']);
        $pNonaktif->update(['status' => 'nonaktif']);

        $caterToken = $this->postJson('/api/v1/auth/login', [
            'username' => 'cater1',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        // 1. Cater pullSync, customers, arrears, quick-search tidak menampilkan pelanggan putus_sementara/nonaktif
        $this->app['auth']->forgetGuards();
        $syncIds = collect($this->withToken($caterToken)->getJson('/api/v1/cater/sync/pull')->assertOk()->json('data.pelanggan'))
            ->pluck('id')->all();
        $this->assertNotContains($pPutus->id, $syncIds);
        $this->assertNotContains($pNonaktif->id, $syncIds);

        $arrearsIds = collect($this->withToken($caterToken)->getJson('/api/v1/cater/arrears')->assertOk()->json('data.pelanggan'))
            ->pluck('id')->all();
        $this->assertNotContains($pPutus->id, $arrearsIds);

        $searchIds = collect($this->withToken($caterToken)->getJson('/api/v1/quick-search?q=' . $pPutus->nomor_id_pelanggan)->assertOk()->json('data'))
            ->pluck('id')->all();
        $this->assertNotContains($pPutus->id, $searchIds);

        // Cater tidak bisa mengakses detail atau mencatat meter pelanggan putus_sementara / nonaktif
        $this->withToken($caterToken)
            ->getJson("/api/v1/cater/customers/{$pPutus->nomor_id_pelanggan}")
            ->assertNotFound();

        $activePer = PeriodePencatatan::active()->periode;
        $this->withToken($caterToken)
            ->postJson('/api/v1/cater/readings', [
                'client_submission_id' => (string) \Illuminate\Support\Str::uuid(),
                'pelanggan_id' => $pPutus->id,
                'periode' => $activePer,
                'stan_kini' => 25,
            ])
            ->assertStatus(422);

        // 2. Portal Pelanggan Web & API menampilkan info pemutusan sementara + anjuran melunasi tunggakan tersisa saat cek tagihan & saat checkout bayar
        $this->flushHeaders();
        $this->app['auth']->forgetGuards();

        $this->get('/cek-tagihan?id=' . $pPutus->nomor_id_pelanggan)
            ->assertOk()
            ->assertSee('Pemutusan Sementara')
            ->assertSee('melunasi tunggakan tersisa');

        $billsRes = $this->getJson("/api/v1/public/bills/{$pPutus->nomor_id_pelanggan}")
            ->assertOk()
            ->assertJsonPath('data.pelanggan.status', 'putus_sementara')
            ->assertJsonPath('data.status_notice.code', 'putus_sementara');
        $this->assertStringContainsString('pemutusan sementara', strtolower((string) $billsRes->json('data.status_notice.message')));
        $this->assertStringContainsString('melunasi tunggakan tersisa', strtolower((string) $billsRes->json('data.status_notice.message')));

        $checkoutRes = $this->postJson("/api/v1/public/bills/{$pPutus->nomor_id_pelanggan}/checkout", [
            'tagihan_id' => $bill->id,
        ])
            ->assertCreated()
            ->assertJsonPath('data.pelanggan_status', 'putus_sementara')
            ->assertJsonPath('data.status_notice.code', 'putus_sementara');
        $this->assertStringContainsString('pemutusan sementara', strtolower((string) $checkoutRes->json('data.status_notice.message')));
    }

    public function test_demo_uat_data_seeder_seeds_450_customers_six_jalurs_12_months_and_full_operational_data(): void
    {
        // Simpan setting custom sebelum seed untuk memastikan DemoUatDataSeeder tidak menimpa system_settings
        \App\Models\AppSetting::setString(\App\Models\AppSetting::ANDROID_LISTENER_SECRET, 'preserve-my-secret-77');

        $this->seed(\Database\Seeders\DemoUatDataSeeder::class);

        // 1. 450 pelanggan terbagi rata 75/jalur ke 6 jalur yang diminta
        $this->assertSame(450, Pelanggan::count());
        $expectedJalurs = [
            '01' => 'Lavender',
            '02' => 'Kamboja',
            '03' => 'Terate',
            '04' => 'Melati',
            '05' => 'Anggrek',
            '06' => 'Reflesia',
        ];
        $this->assertSame(6, Jalur::count());
        foreach ($expectedJalurs as $kode => $nama) {
            $j = Jalur::where('kode_jalur', $kode)->first();
            $this->assertNotNull($j, "Jalur {$kode} tidak ditemukan.");
            $this->assertSame($nama, $j->nama_jalur);
            $this->assertSame(75, Pelanggan::where('jalur_id', $j->id)->count());
        }

        // Status mix: 430 aktif, 12 putus_sementara, 8 nonaktif
        $this->assertSame(430, Pelanggan::where('status', 'aktif')->count());
        $this->assertSame(12, Pelanggan::where('status', 'putus_sementara')->count());
        $this->assertSame(8, Pelanggan::where('status', 'nonaktif')->count());

        // Setting sistem tetap utuh
        $this->assertSame('preserve-my-secret-77', \App\Models\AppSetting::getString(\App\Models\AppSetting::ANDROID_LISTENER_SECRET));

        // 2. 12 periode pencatatan (11 ditutup, 1 aktif dibuka)
        $this->assertSame(12, PeriodePencatatan::count());
        $this->assertSame(1, PeriodePencatatan::where('is_aktif', true)->where('status', 'dibuka')->count());
        $this->assertSame(11, PeriodePencatatan::where('status', 'ditutup')->count());

        // 3. Pembacaan meter + foto dummy 12 bulan (file benar-benar ada di disk public)
        $this->assertGreaterThan(4500, PembacaanMeter::count());
        $this->assertSame(PembacaanMeter::count(), \App\Models\FotoMeter::count());
        $sampleFoto = \App\Models\FotoMeter::firstOrFail();
        $this->assertTrue(\Illuminate\Support\Facades\Storage::disk('public')->exists($sampleFoto->file_path));

        // 4. Pelanggan menunggak (termasuk 3+ bulan -> needs_action) & setoran + cashless QRIS + koreksi
        $this->assertGreaterThan(50, Tagihan::where('status', 'belum_bayar')->count());
        $this->assertGreaterThan(20, \App\Models\SetoranCater::count());
        $this->assertGreaterThan(0, \App\Models\SetoranCater::where('status', 'parsial')->count());
        $this->assertGreaterThan(0, \App\Models\TransaksiPaymentGateway::where('transaction_status', 'settlement')->count());
        $this->assertGreaterThan(0, \App\Models\TransaksiPaymentGateway::where('transaction_status', 'pending')->whereNotNull('qr_string')->count());
        $this->assertGreaterThan(0, \App\Models\JejakKoreksi::where('entitas_tipe', 'setoran_cater')->where('status', 'menunggu')->count());
        $this->assertGreaterThan(0, \App\Models\JejakKoreksi::where('entitas_tipe', 'putus_sementara')->where('status', 'menunggu')->count());

        // 5. Verifikasi endpoint Daftar Tunggakan & Dashboard Pimpinan berfungsi lancar dengan dataset 450 pelanggan
        $bendaharaToken = $this->postJson('/api/v1/auth/login', [
            'username' => 'bendahara',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        $this->app['auth']->forgetGuards();
        $tungRes = $this->withToken($bendaharaToken)->getJson('/api/v1/bendahara/tunggakan')->assertOk();
        $needsActionCount = collect($tungRes->json('data.customers'))->where('needs_action', true)->count();
        $this->assertGreaterThanOrEqual(30, $needsActionCount);

        $pimpinanToken = $this->postJson('/api/v1/auth/login', [
            'username' => 'pimpinan',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        $this->app['auth']->forgetGuards();
        $this->withToken($pimpinanToken)
            ->getJson('/api/v1/pimpinan/dashboard')
            ->assertOk()
            ->assertJsonPath('data.kpi.total_pelanggan_aktif', 430);
    }
}
