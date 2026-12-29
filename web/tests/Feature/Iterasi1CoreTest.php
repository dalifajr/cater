<?php

namespace Tests\Feature;

use App\Models\AuditLog;
use App\Models\Golongan;
use App\Models\Jalur;
use App\Models\JejakKoreksi;
use App\Models\Pelanggan;
use App\Models\PembacaanMeter;
use App\Models\PeriodePencatatan;
use App\Models\Tagihan;
use App\Models\User;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Tests\TestCase;

class Iterasi1CoreTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(DatabaseSeeder::class);
    }

    public function test_seeder_creates_457_customers_with_6_digit_jalur_prefixed_ids(): void
    {
        $this->assertSame(457, Pelanggan::count());
        $this->assertTrue(Pelanggan::where('nomor_id_pelanggan', '010001')->exists());
        $this->assertTrue(Pelanggan::where('nomor_id_pelanggan', '020001')->exists());
        $this->assertTrue(Pelanggan::where('nomor_id_pelanggan', '030152')->exists());

        // Pastikan seluruh 457 pelanggan menggunakan nama khas Indonesia yang unik (bukan placeholder generik)
        $names = Pelanggan::pluck('nama_lengkap')->all();
        $this->assertSame(0, Pelanggan::where('nama_lengkap', 'like', 'Pelanggan Tirta %')->count());
        $this->assertCount(457, array_unique($names));

        // Pastikan replaceDefaultPlaceholderNames hanya mengganti placeholder & mempertahankan nama edit manual
        $p1 = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();
        $p4 = Pelanggan::where('nomor_id_pelanggan', '010004')->firstOrFail();
        $p1->update(['nama_lengkap' => 'Pelanggan Tirta 01-0001']);
        $p4->update(['nama_lengkap' => 'Dzulfikri Alifajri']);

        $replaced = \Database\Seeders\IndonesianCustomerNameSeeder::replaceDefaultPlaceholderNames();
        $this->assertSame(1, $replaced);
        $this->assertNotSame('Pelanggan Tirta 01-0001', $p1->fresh()->nama_lengkap);
        $this->assertSame('Dzulfikri Alifajri', $p4->fresh()->nama_lengkap);
    }

    public function test_single_role_web_rbac_blocks_cross_role_and_blocks_cater_from_web(): void
    {
        // Cater tidak boleh login di website
        $this->post('/login', [
            'username' => 'cater1',
            'password' => 'TirtaTama2026!',
        ])->assertSessionHasErrors('username');
        $this->assertGuest();

        // Admin bisa login dan akses /admin, tapi ditolak 403 di /bendahara & /pimpinan
        $this->post('/login', [
            'username' => 'admin1',
            'password' => 'TirtaTama2026!',
        ])->assertRedirect('/admin');

        $this->get('/admin')->assertOk();
        $this->get('/admin/pelanggan')->assertOk();
        $this->get('/bendahara')->assertForbidden();
        $this->get('/pimpinan')->assertForbidden();

        $this->assertTrue(AuditLog::where('action', 'access_denied_cross_role')->exists());
    }

    public function test_admin_can_create_customer_with_auto_6_digit_id_and_propose_tarif(): void
    {
        $admin = User::where('username', 'admin1')->firstOrFail();
        $jalur1 = Jalur::where('kode_jalur', '01')->firstOrFail();
        $golonganRt = Golongan::where('kode_golongan', 'RT')->firstOrFail();

        $this->actingAs($admin)
            ->getJson('/api/v1/panel/pelanggan/next-number?jalur_id=' . $jalur1->id)
            ->assertOk()
            ->assertJsonPath('data.nomor_id_pelanggan', '010154');

        $this->actingAs($admin)
            ->post('/admin/pelanggan', [
                'jalur_id' => $jalur1->id,
                'golongan_id' => $golonganRt->id,
                'nama_lengkap' => 'Budi Santoso',
                'alamat' => 'Blok A No. 154 RT 001/RW 001',
                'nomor_telepon' => '081299990001',
                'stan_awal' => 25,
            ])
            ->assertRedirect('/admin/pelanggan');

        $this->assertDatabaseHas('pelanggan', [
            'nomor_id_pelanggan' => '010154',
            'nama_lengkap' => 'Budi Santoso',
        ]);

        // Quick search
        $this->actingAs($admin)
            ->getJson('/api/v1/panel/quick-search?q=010154')
            ->assertOk()
            ->assertJsonPath('data.pelanggan.0.nomor_id_pelanggan', '010154');
    }

    public function test_android_api_enforces_cater_only_and_route_isolation(): void
    {
        // Admin ditolak 403 di API Android
        $this->postJson('/api/v1/auth/login', [
            'username' => 'admin1',
            'password' => 'TirtaTama2026!',
        ])->assertForbidden();

        // Cater1 berhasil login & dapat token Sanctum
        $login = $this->postJson('/api/v1/auth/login', [
            'username' => 'cater1',
            'password' => 'TirtaTama2026!',
            'device_name' => 'Redmi Note Test',
        ])->assertOk();

        $token = $login->json('data.token');
        $this->assertNotEmpty($token);

        // Pull-sync hanya mengembalikan pelanggan Jalur 01 (153 pelanggan) + tarif abodemen 5000
        $pull = $this->withToken($token)
            ->getJson('/api/v1/cater/sync/pull?periode=2026-12')
            ->assertOk();

        $this->assertCount(153, $pull->json('data.pelanggan'));
        $this->assertSame(5000, $pull->json('data.tarif_aktif.0.biaya_abodemen'));

        // Akses pelanggan di luar jalur penugasan (020001 milik jalur 02) ditolak 403
        $this->withToken($token)
            ->getJson('/api/v1/cater/customers/020001')
            ->assertForbidden();

        // Akses pelanggan di jalurnya sendiri (010001) berhasil 200
        $this->withToken($token)
            ->getJson('/api/v1/cater/customers/010001')
            ->assertOk()
            ->assertJsonPath('data.nomor_id_pelanggan', '010001');
    }

    public function test_cater_reading_auto_billing_idempotency_decrease_guard_and_photo_upload(): void
    {
        Storage::fake('public');

        $login = $this->postJson('/api/v1/auth/login', [
            'username' => 'cater1',
            'password' => 'TirtaTama2026!',
        ])->assertOk();
        $token = $login->json('data.token');

        $pelanggan1 = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();
        $stanAwal = $pelanggan1->stan_awal;
        $uuid = (string) Str::uuid();

        // 1. Tolak angka meter turun tanpa alasan/pengecualian
        $this->withToken($token)
            ->postJson('/api/v1/cater/readings', [
                'client_submission_id' => (string) Str::uuid(),
                'pelanggan_id' => $pelanggan1->id,
                'periode' => '2026-12',
                'stan_kini' => max(0, $stanAwal - 5),
                'tipe_pembacaan' => 'normal',
            ])
            ->assertUnprocessable();

        // 2. Simpan pembacaan valid (+10 m3) -> tagihan otomatis = (10 * 2500) + 5000 = 30000
        $created = $this->withToken($token)
            ->postJson('/api/v1/cater/readings', [
                'client_submission_id' => $uuid,
                'pelanggan_id' => $pelanggan1->id,
                'periode' => '2026-12',
                'stan_kini' => $stanAwal + 10,
                'tipe_pembacaan' => 'normal',
            ])
            ->assertCreated()
            ->assertJsonPath('data.reading.pemakaian_m3', 10)
            ->assertJsonPath('data.bill.biaya_abodemen', 5000)
            ->assertJsonPath('data.bill.total_tagihan', 30000);

        $readingId = $created->json('data.reading.id');

        // 3. Uji Idempotency: kirim ulang UUID yang sama -> 200 OK, 0 duplikasi
        $this->withToken($token)
            ->postJson('/api/v1/cater/readings', [
                'client_submission_id' => $uuid,
                'pelanggan_id' => $pelanggan1->id,
                'periode' => '2026-12',
                'stan_kini' => $stanAwal + 10,
                'tipe_pembacaan' => 'normal',
            ])
            ->assertOk()
            ->assertJsonPath('data.idempotent_replay', true);

        $this->assertSame(1, PembacaanMeter::count());
        $this->assertSame(1, Tagihan::count());

        // 4. Unggah foto meter terpisah (Proposal Bab 2.8.6)
        $fakePhoto = UploadedFile::fake()->image('meter_010001.jpg', 800, 600);
        $photoRes = $this->withToken($token)
            ->post('/api/v1/cater/readings/' . $readingId . '/photo', [
                'photo' => $fakePhoto,
            ], ['Accept' => 'application/json'])
            ->assertCreated()
            ->assertJsonPath('data.status_upload', 'uploaded');

        Storage::disk('public')->assertExists($photoRes->json('data.file_path'));

        // 5. Pelanggan kedua: angka meter turun dengan tipe pergantian_meter + alasan -> diterima sebagai butuh_tinjauan
        $pelanggan2 = Pelanggan::where('nomor_id_pelanggan', '010002')->firstOrFail();
        $this->withToken($token)
            ->postJson('/api/v1/cater/readings', [
                'client_submission_id' => (string) Str::uuid(),
                'pelanggan_id' => $pelanggan2->id,
                'periode' => '2026-12',
                'stan_kini' => 12,
                'tipe_pembacaan' => 'pergantian_meter',
                'catatan_pengecualian' => 'Meteran lama pecah, diganti unit baru dari stan 0.',
            ])
            ->assertCreated()
            ->assertJsonPath('data.reading.status_validasi', 'butuh_tinjauan')
            ->assertJsonPath('data.reading.pemakaian_m3', 12);

        // 6. Cegah input ulang pelanggan yang sudah tercatat pada periode sama (UUID baru -> 422)
        $this->withToken($token)
            ->postJson('/api/v1/cater/readings', [
                'client_submission_id' => (string) Str::uuid(),
                'pelanggan_id' => $pelanggan1->id,
                'periode' => '2026-12',
                'stan_kini' => $stanAwal + 25,
                'tipe_pembacaan' => 'normal',
            ])
            ->assertUnprocessable();
    }

    public function test_admin_can_configure_periode_and_lock_closed_period_readings(): void
    {
        $admin = User::where('username', 'admin1')->firstOrFail();
        $pelanggan1 = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();

        $login = $this->postJson('/api/v1/auth/login', [
            'username' => 'cater1',
            'password' => 'TirtaTama2026!',
        ])->assertOk();
        $token = $login->json('data.token');

        // Admin membuka halaman periode & mengatur periode baru 2027-01 aktif
        $this->actingAs($admin)->get('/admin/periode')->assertOk();
        $this->actingAs($admin)
            ->post('/admin/periode', [
                'periode' => '2027-01',
                'tanggal_mulai' => '2027-01-20',
                'tanggal_selesai' => '2027-01-28',
                'jatuh_tempo_hari' => 25,
                'status' => 'dibuka',
                'catatan' => 'Pencatatan Januari 2027',
                'jadikan_aktif' => 1,
            ])
            ->assertRedirect('/admin/periode');

        // Reset web session guard agar Sanctum membaca Bearer token Cater1
        $this->app['auth']->forgetGuards();

        // Pull-sync Cater otomatis mengikuti periode aktif dari Admin (2027-01) & membawa daftar jalur penugasan
        $this->withToken($token)
            ->getJson('/api/v1/cater/sync/pull')
            ->assertOk()
            ->assertJsonPath('data.periode', '2027-01')
            ->assertJsonPath('data.periode_aktif.is_open', true)
            ->assertJsonPath('data.jalur_penugasan.0.kode_jalur', '01');

        // Kirim bacaan untuk periode yang BELUM dibuka Admin (2025-01) -> ditolak 422
        $this->withToken($token)
            ->postJson('/api/v1/cater/readings', [
                'client_submission_id' => (string) Str::uuid(),
                'pelanggan_id' => $pelanggan1->id,
                'periode' => '2025-01',
                'stan_kini' => $pelanggan1->stan_awal + 5,
                'tipe_pembacaan' => 'normal',
            ])
            ->assertUnprocessable();

        // Kirim bacaan untuk periode bulan sebelumnya yang MASIH DIBUKA Admin (2026-12) -> BERHASIL (multi-periode terbuka)
        $readingRes = $this->withToken($token)
            ->postJson('/api/v1/cater/readings', [
                'client_submission_id' => (string) Str::uuid(),
                'pelanggan_id' => $pelanggan1->id,
                'periode' => '2026-12',
                'stan_kini' => $pelanggan1->stan_awal + 8,
                'tipe_pembacaan' => 'normal',
            ])
            ->assertCreated();

        $readingId = $readingRes->json('data.reading.id');

        // Cater melaporkan salah catat -> Admin menerima notifikasi database & bisa mengoreksi stan
        $reportRes = $this->withToken($token)
            ->postJson('/api/v1/cater/readings/' . $readingId . '/report-error', [
                'alasan_koreksi' => 'Salah input digit terakhir, seharusnya tambah 5 m3 saja.',
                'stan_usulan' => $pelanggan1->stan_awal + 5,
            ])
            ->assertCreated()
            ->assertJsonPath('data.status', 'menunggu');

        $koreksiId = $reportRes->json('data.id');
        $this->assertGreaterThanOrEqual(1, $admin->fresh()->unreadNotifications()->count());

        // Admin membuka /admin/koreksi & detail /admin/koreksi/{id} lalu memverifikasi & meneruskan ke Pimpinan (Tabel 3.2)
        $pimpinan = User::where('username', 'pimpinan')->firstOrFail();
        $this->actingAs($admin)->get('/admin/koreksi')->assertOk();
        $this->actingAs($admin)->get('/admin/koreksi/' . $koreksiId)->assertOk();
        $this->actingAs($admin)
            ->post('/admin/koreksi/' . $koreksiId . '/resolve', [
                'aksi' => 'koreksi',
                'stan_kini_baru' => $pelanggan1->stan_awal + 5,
                'catatan_admin' => 'Diverifikasi sesuai foto meter.',
            ])
            ->assertRedirect();

        // Sebelum disetujui Pimpinan, angka meter belum berubah (tetap +8) dan status tetap menunggu
        $this->assertSame($pelanggan1->stan_awal + 8, PembacaanMeter::findOrFail($readingId)->stan_kini);
        $this->assertSame('menunggu', JejakKoreksi::findOrFail($koreksiId)->status);
        $this->assertSame('koreksi', JejakKoreksi::findOrFail($koreksiId)->nilai_sesudah['rekomendasi_admin'] ?? null);

        // Pimpinan (Ketua) mengeksekusi persetujuan final koreksi meter
        $this->actingAs($pimpinan)
            ->post('/pimpinan/koreksi/' . $koreksiId . '/resolve', [
                'aksi' => 'setujui',
                'stan_kini_baru' => $pelanggan1->stan_awal + 5,
                'catatan_pimpinan' => 'Disetujui Pimpinan sesuai verifikasi foto Admin.',
            ])
            ->assertRedirect();

        $this->assertSame($pelanggan1->stan_awal + 5, PembacaanMeter::findOrFail($readingId)->stan_kini);
        $this->assertSame(17500, Tagihan::where('pembacaan_meter_id', $readingId)->firstOrFail()->total_tagihan);
        $this->assertSame('disetujui', JejakKoreksi::findOrFail($koreksiId)->status);

        // Admin menutup periode aktif 2027-01 -> Cater ditolak 422 saat kirim bacaan
        $periodeObj = PeriodePencatatan::where('periode', '2027-01')->firstOrFail();
        $this->actingAs($admin)
            ->post('/admin/periode/' . $periodeObj->id . '/toggle')
            ->assertRedirect();

        $this->app['auth']->forgetGuards();

        $this->withToken($token)
            ->getJson('/api/v1/cater/sync/pull?periode=2027-01')
            ->assertOk()
            ->assertJsonPath('data.periode_aktif.is_open', false);

        $this->withToken($token)
            ->postJson('/api/v1/cater/readings', [
                'client_submission_id' => (string) Str::uuid(),
                'pelanggan_id' => $pelanggan1->id,
                'periode' => '2027-01',
                'stan_kini' => $pelanggan1->stan_awal + 10,
                'tipe_pembacaan' => 'normal',
            ])
            ->assertUnprocessable();
    }

    public function test_admin_crud_operations_for_pelanggan_jalur_user_tarif_and_periode(): void
    {
        $admin = User::where('username', 'admin1')->firstOrFail();
        $jalur1 = Jalur::where('kode_jalur', '01')->firstOrFail();
        $golRt = Golongan::where('kode_golongan', 'RT')->firstOrFail();
        $caterRole = \App\Models\Role::where('name', 'cater')->firstOrFail();

        // 1. Pelanggan: Create -> Edit -> Delete (tanpa riwayat)
        $this->actingAs($admin)->post('/admin/pelanggan', [
            'jalur_id' => $jalur1->id,
            'golongan_id' => $golRt->id,
            'nama_lengkap' => 'Budi Uji CRUD',
            'alamat' => 'Dusun Setia Tama Blok Z',
            'nomor_telepon' => '081200001111',
            'stan_awal' => 15,
        ])->assertRedirect('/admin/pelanggan');

        $cust = Pelanggan::where('nama_lengkap', 'Budi Uji CRUD')->firstOrFail();

        $this->actingAs($admin)->put('/admin/pelanggan/' . $cust->id, [
            'golongan_id' => $golRt->id,
            'nama_lengkap' => 'Budi Uji Diedit',
            'alamat' => 'Dusun Setia Tama Blok Z No. 9',
            'nomor_telepon' => '081200002222',
            'stan_awal' => 20,
            'status' => 'aktif',
        ])->assertRedirect();

        $cust->refresh();
        $this->assertSame('Budi Uji Diedit', $cust->nama_lengkap);
        $this->assertSame(20, (int) $cust->stan_awal);

        $this->actingAs($admin)->delete('/admin/pelanggan/' . $cust->id)
            ->assertRedirect('/admin/pelanggan');
        $this->assertNull(Pelanggan::find($cust->id));

        // 2. Jalur: Create -> Edit -> Delete (tanpa pelanggan)
        $this->actingAs($admin)->post('/admin/jalur', [
            'kode_jalur' => '04',
            'nama_jalur' => 'Jalur 04 — Uji Baru',
            'deskripsi' => 'Wilayah pengembangan',
        ])->assertRedirect();

        $jalur4 = Jalur::where('kode_jalur', '04')->firstOrFail();
        $this->actingAs($admin)->put('/admin/jalur/' . $jalur4->id, [
            'nama_jalur' => 'Jalur 04 — Dusun Timur',
            'deskripsi' => 'Wilayah timur',
            'is_active' => 1,
        ])->assertRedirect();
        $this->assertSame('Jalur 04 — Dusun Timur', $jalur4->fresh()->nama_jalur);

        $this->actingAs($admin)->delete('/admin/jalur/' . $jalur4->id)
            ->assertRedirect('/admin/jalur');
        $this->assertNull(Jalur::find($jalur4->id));

        // 3. User: Create -> Edit -> Delete
        $this->actingAs($admin)->post('/admin/users', [
            'name' => 'Cater Uji',
            'username' => 'cater_uji',
            'email' => 'cater_uji@tirtatama.local',
            'role_id' => $caterRole->id,
            'password' => 'PasswordBaru123!',
        ])->assertRedirect();

        $u = User::where('username', 'cater_uji')->firstOrFail();
        $this->actingAs($admin)->put('/admin/users/' . $u->id, [
            'name' => 'Cater Uji Diedit',
            'username' => 'cater_uji',
            'email' => 'cater_uji@tirtatama.local',
            'role_id' => $caterRole->id,
            'is_active' => 1,
        ])->assertRedirect();
        $this->assertSame('Cater Uji Diedit', $u->fresh()->name);

        $this->actingAs($admin)->delete('/admin/users/' . $u->id)
            ->assertRedirect('/admin/users');
        $this->assertNull(User::find($u->id));

        // 4. Usulan Tarif: Propose -> Edit -> Delete (menunggu_persetujuan)
        $this->actingAs($admin)->post('/admin/tarif/propose', [
            'golongan_id' => $golRt->id,
            'tarif_per_m3' => 3000,
            'biaya_abodemen' => 5000,
            'berlaku_mulai' => '2027-02-01',
            'catatan_persetujuan' => 'Usulan awal',
        ])->assertRedirect();

        $draftTarif = \App\Models\VersiTarif::where('golongan_id', $golRt->id)
            ->where('status', 'menunggu_persetujuan')
            ->latest('id')
            ->firstOrFail();

        $this->actingAs($admin)->put('/admin/tarif/' . $draftTarif->id, [
            'tarif_per_m3' => 2800,
            'biaya_abodemen' => 5000,
            'berlaku_mulai' => '2027-02-01',
            'catatan_persetujuan' => 'Revisi usulan',
        ])->assertRedirect();
        $this->assertSame(2800, (int) $draftTarif->fresh()->tarif_per_m3);

        $this->actingAs($admin)->delete('/admin/tarif/' . $draftTarif->id)->assertRedirect();
        $this->assertNull(\App\Models\VersiTarif::find($draftTarif->id));

        // 5. Periode non-aktif kosong dapat dihapus
        $this->actingAs($admin)->post('/admin/periode', [
            'periode' => '2027-06',
            'jatuh_tempo_hari' => 25,
            'status' => 'dibuka',
            'jadikan_aktif' => 0,
        ])->assertRedirect('/admin/periode');

        $pNew = PeriodePencatatan::where('periode', '2027-06')->firstOrFail();
        $this->actingAs($admin)->delete('/admin/periode/' . $pNew->id)
            ->assertRedirect('/admin/periode');
        $this->assertNull(PeriodePencatatan::find($pNew->id));
    }

    public function test_pull_sync_returns_pendapatan_kotor_diterima_and_volume_air_per_periode(): void
    {
        $login = $this->postJson('/api/v1/auth/login', [
            'username' => 'cater1',
            'password' => 'TirtaTama2026!',
        ])->assertOk();
        $token = $login->json('data.token');

        $p1 = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();
        $p2 = Pelanggan::where('nomor_id_pelanggan', '010002')->firstOrFail();

        // Pelanggan 1: 10 m3 -> (10 * 2500) + 5000 = 30.000 (akan dibayar tunai)
        $r1 = $this->withToken($token)
            ->postJson('/api/v1/cater/readings', [
                'client_submission_id' => (string) Str::uuid(),
                'pelanggan_id' => $p1->id,
                'periode' => '2026-12',
                'stan_kini' => $p1->stan_awal + 10,
                'tipe_pembacaan' => 'normal',
            ])
            ->assertCreated();
        $bill1Id = $r1->json('data.bill.id');

        // Pelanggan 2: 20 m3 -> (20 * 2500) + 5000 = 55.000 (belum bayar)
        $this->withToken($token)
            ->postJson('/api/v1/cater/readings', [
                'client_submission_id' => (string) Str::uuid(),
                'pelanggan_id' => $p2->id,
                'periode' => '2026-12',
                'stan_kini' => $p2->stan_awal + 20,
                'tipe_pembacaan' => 'normal',
            ])
            ->assertCreated();

        // Bayar tunai tagihan Pelanggan 1 saja (Rp 30.000)
        $this->withToken($token)
            ->postJson('/api/v1/cater/payments', [
                'client_submission_id' => (string) Str::uuid(),
                'tagihan_id' => $bill1Id,
            ])
            ->assertCreated();

        // Pull-sync harus menampilkan pendapatan_kotor=85000, pendapatan_diterima=30000, total_pemakaian_m3=30
        $pull = $this->withToken($token)
            ->getJson('/api/v1/cater/sync/pull?periode=2026-12')
            ->assertOk()
            ->assertJsonPath('data.periode_aktif.sudah_dicatat', 2)
            ->assertJsonPath('data.periode_aktif.sudah_bayar', 1)
            ->assertJsonPath('data.periode_aktif.pendapatan_kotor', 85000)
            ->assertJsonPath('data.periode_aktif.pendapatan_diterima', 30000)
            ->assertJsonPath('data.periode_aktif.total_pemakaian_m3', 30);

        $daftar = collect($pull->json('data.daftar_periode'));
        $dec = $daftar->firstWhere('periode', '2026-12');
        $this->assertNotNull($dec);
        $this->assertSame(85000, $dec['pendapatan_kotor']);
        $this->assertSame(30000, $dec['pendapatan_diterima']);
        $this->assertSame(30, $dec['total_pemakaian_m3']);
    }
}
