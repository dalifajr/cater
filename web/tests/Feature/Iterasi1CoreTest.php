<?php

namespace Tests\Feature;

use App\Models\AuditLog;
use App\Models\Golongan;
use App\Models\Jalur;
use App\Models\Pelanggan;
use App\Models\PembacaanMeter;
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
    }
}
