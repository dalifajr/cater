<?php

namespace Tests\Feature;

use App\Models\Golongan;
use App\Models\Jalur;
use App\Models\Pelanggan;
use App\Models\PembacaanMeter;
use App\Models\PeriodePencatatan;
use App\Models\Role;
use App\Models\Tagihan;
use App\Models\User;
use App\Models\VersiTarif;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Laravel\Sanctum\Sanctum;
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
        $this->assertSame(4, Role::count());
        $this->assertSame(7, User::count());
        $this->assertSame(3, Jalur::count());
        $this->assertSame(3, Golongan::count());

        $this->assertDatabaseHas('pelanggan', ['nomor_id_pelanggan' => '010001']);
        $this->assertDatabaseHas('pelanggan', ['nomor_id_pelanggan' => '010153']);
        $this->assertDatabaseHas('pelanggan', ['nomor_id_pelanggan' => '020001']);
        $this->assertDatabaseHas('pelanggan', ['nomor_id_pelanggan' => '030152']);
    }

    public function test_web_pengurus_routes_redirect_to_mobile_info_and_api_enforces_rbac(): void
    {
        $this->get('/login')->assertRedirect('/aplikasi-pengurus');
        $this->get('/admin')->assertRedirect('/aplikasi-pengurus');
        $this->get('/bendahara')->assertRedirect('/aplikasi-pengurus');
        $this->get('/pimpinan')->assertRedirect('/aplikasi-pengurus');

        $admin = User::where('username', 'admin1')->firstOrFail();
        $bendahara = User::where('username', 'bendahara')->firstOrFail();
        $pimpinan = User::where('username', 'pimpinan')->firstOrFail();
        $cater = User::where('username', 'cater1')->firstOrFail();

        Sanctum::actingAs($admin);
        $this->getJson('/api/v1/admin/pelanggan')->assertOk();
        $this->getJson('/api/v1/bendahara/setoran')->assertForbidden();
        $this->getJson('/api/v1/pimpinan/dashboard')->assertForbidden();
        // Admin diizinkan melakukan Cater langsung (semua jalur otomatis tersedia)
        $this->getJson('/api/v1/cater/dashboard')->assertOk();

        Sanctum::actingAs($bendahara);
        $this->getJson('/api/v1/bendahara/setoran')->assertOk();
        $this->getJson('/api/v1/admin/pelanggan')->assertForbidden();
        $this->getJson('/api/v1/pimpinan/dashboard')->assertForbidden();

        Sanctum::actingAs($pimpinan);
        $this->getJson('/api/v1/pimpinan/dashboard')->assertOk();
        $this->getJson('/api/v1/admin/pelanggan')->assertForbidden();
        $this->getJson('/api/v1/bendahara/setoran')->assertForbidden();

        Sanctum::actingAs($cater);
        $this->getJson('/api/v1/cater/dashboard')->assertOk();
        $this->getJson('/api/v1/admin/pelanggan')->assertForbidden();
    }

    public function test_admin_api_can_create_customer_with_auto_6_digit_id_and_propose_tarif(): void
    {
        $admin = User::where('username', 'admin1')->firstOrFail();
        $jalur1 = Jalur::where('kode_jalur', '01')->firstOrFail();
        $golonganRt = Golongan::where('kode_golongan', 'RT')->firstOrFail();

        Sanctum::actingAs($admin);
        $this->getJson('/api/v1/admin/pelanggan/next-number?jalur_id=' . $jalur1->id)
            ->assertOk()
            ->assertJsonPath('data.nomor_id_pelanggan', '010154');

        $this->postJson('/api/v1/admin/pelanggan', [
            'jalur_id' => $jalur1->id,
            'golongan_id' => $golonganRt->id,
            'nama_lengkap' => 'Siti Aminah',
            'alamat' => 'Blok A No. 99 Dusun Setia Tama',
            'nomor_telepon' => '081234567890',
            'stan_awal' => 25,
        ])->assertCreated();

        $this->assertDatabaseHas('pelanggan', [
            'nomor_id_pelanggan' => '010154',
            'nama_lengkap' => 'Siti Aminah',
        ]);

        \App\Models\AppSetting::setBool(\App\Models\AppSetting::REQUIRE_TARIF_APPROVAL, true);
        $this->postJson('/api/v1/admin/tarif/propose', [
            'golongan_id' => $golonganRt->id,
            'tarif_per_m3' => 3000,
            'biaya_abodemen' => 5000,
            'berlaku_mulai' => '2027-01-01',
        ])->assertCreated();

        $this->assertDatabaseHas('versi_tarif', [
            'golongan_id' => $golonganRt->id,
            'tarif_per_m3' => 3000,
            'biaya_abodemen' => 5000,
            'status' => 'menunggu_persetujuan',
        ]);

        $this->getJson('/api/v1/quick-search?q=010154')
            ->assertOk()
            ->assertJsonPath('data.0.nomor_id_pelanggan', '010154');
    }

    public function test_android_api_enforces_route_isolation_and_cater_reading_flow(): void
    {
        Storage::fake('public');

        $cater1 = User::where('username', 'cater1')->firstOrFail();
        Sanctum::actingAs($cater1);

        $pull = $this->getJson('/api/v1/cater/sync/pull?periode=2026-12')->assertOk();
        $this->assertCount(153, $pull->json('data.pelanggan'));
        $this->assertSame(5000, $pull->json('data.tarif_aktif.0.biaya_abodemen'));

        $pelanggan = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();
        $pelangganJalur2 = Pelanggan::where('nomor_id_pelanggan', '020001')->firstOrFail();

        // Tolak pelanggan di luar jalur penugasan
        $this->getJson('/api/v1/cater/customers/' . $pelangganJalur2->nomor_id_pelanggan)
            ->assertForbidden();

        // Tolak angka meter turun tanpa pergantian_meter
        $this->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pelanggan->id,
            'periode' => '2026-12',
            'stan_kini' => max(0, $pelanggan->stan_awal - 5),
            'tipe_pembacaan' => 'normal',
        ])->assertStatus(422);

        $uuid = (string) Str::uuid();
        $create = $this->postJson('/api/v1/cater/readings', [
            'client_submission_id' => $uuid,
            'pelanggan_id' => $pelanggan->id,
            'periode' => '2026-12',
            'stan_kini' => $pelanggan->stan_awal + 12,
            'tipe_pembacaan' => 'normal',
        ])->assertCreated()
            ->assertJsonPath('data.bill.pemakaian_m3', 12)
            ->assertJsonPath('data.bill.biaya_abodemen', 5000);

        $readingId = $create->json('data.reading.id');

        // Idempotensi UUID
        $this->postJson('/api/v1/cater/readings', [
            'client_submission_id' => $uuid,
            'pelanggan_id' => $pelanggan->id,
            'periode' => '2026-12',
            'stan_kini' => $pelanggan->stan_awal + 12,
        ])->assertOk()->assertJsonPath('data.idempotent_replay', true);

        // Upload foto meter terpisah
        $this->post("/api/v1/cater/readings/{$readingId}/photo", [
            'photo' => UploadedFile::fake()->image('meter.jpg', 600, 400),
        ])->assertCreated()->assertJsonPath('data.status_upload', 'uploaded');

        $this->assertSame(1, PembacaanMeter::count());
        $this->assertSame(1, Tagihan::count());
    }

    public function test_admin_api_can_configure_periode_and_lock_closed_period_readings(): void
    {
        $admin = User::where('username', 'admin1')->firstOrFail();
        $cater1 = User::where('username', 'cater1')->firstOrFail();

        Sanctum::actingAs($admin);
        $this->postJson('/api/v1/admin/periode', [
            'periode' => '2027-01',
            'jatuh_tempo_hari' => 25,
            'set_aktif' => true,
        ])->assertCreated();

        $periodeRow = PeriodePencatatan::where('periode', '2027-01')->firstOrFail();
        $this->postJson("/api/v1/admin/periode/{$periodeRow->id}/toggle")->assertOk();

        Sanctum::actingAs($cater1);
        $pelanggan = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();
        $this->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pelanggan->id,
            'periode' => '2027-01',
            'stan_kini' => $pelanggan->stan_awal + 8,
        ])->assertStatus(422);
    }

    public function test_admin_api_crud_for_pelanggan_jalur_user_tarif_and_periode(): void
    {
        $admin = User::where('username', 'admin1')->firstOrFail();
        $jalur1 = Jalur::where('kode_jalur', '01')->firstOrFail();
        $golRt = Golongan::where('kode_golongan', 'RT')->firstOrFail();
        $caterRole = Role::where('name', Role::CATER)->firstOrFail();

        Sanctum::actingAs($admin);

        // Pelanggan CRUD
        $custId = $this->postJson('/api/v1/admin/pelanggan', [
            'jalur_id' => $jalur1->id,
            'golongan_id' => $golRt->id,
            'nama_lengkap' => 'Budi Uji CRUD',
            'alamat' => 'Dusun Setia Tama Blok Z',
            'nomor_telepon' => '081200001111',
            'stan_awal' => 15,
        ])->assertCreated()->json('data.id');

        $this->putJson("/api/v1/admin/pelanggan/{$custId}", [
            'golongan_id' => $golRt->id,
            'nama_lengkap' => 'Budi Uji Revisi',
            'alamat' => 'Dusun Setia Tama Blok Z2',
            'nomor_telepon' => '081200002222',
            'stan_awal' => 20,
            'status' => 'aktif',
        ])->assertOk();
        $this->deleteJson("/api/v1/admin/pelanggan/{$custId}")->assertOk();

        // Jalur CRUD
        $jalurId = $this->postJson('/api/v1/admin/jalur', [
            'kode_jalur' => '09',
            'nama_jalur' => 'Jalur Uji 09',
        ])->assertCreated()->json('data.id');
        $this->putJson("/api/v1/admin/jalur/{$jalurId}", [
            'nama_jalur' => 'Jalur Uji 09 Revisi',
            'is_active' => true,
        ])->assertOk();
        $this->deleteJson("/api/v1/admin/jalur/{$jalurId}")->assertOk();

        // User Multi-Role CRUD
        $userId = $this->postJson('/api/v1/admin/users', [
            'name' => 'Petugas Uji Multi',
            'username' => 'uji_multi',
            'email' => 'uji_multi@tirtatama.local',
            'role_ids' => [$caterRole->id],
            'password' => 'Password123!',
        ])->assertCreated()->json('data.id');
        $this->postJson("/api/v1/admin/users/{$userId}/toggle")->assertOk();
        $this->deleteJson("/api/v1/admin/users/{$userId}")->assertOk();

        // Periode & Tarif delete
        $pId = $this->postJson('/api/v1/admin/periode', [
            'periode' => '2028-05',
            'set_aktif' => false,
        ])->assertCreated()->json('data.id');
        $this->deleteJson("/api/v1/admin/periode/{$pId}")->assertOk();

        \App\Models\AppSetting::setBool(\App\Models\AppSetting::REQUIRE_TARIF_APPROVAL, true);
        $tId = $this->postJson('/api/v1/admin/tarif/propose', [
            'golongan_id' => $golRt->id,
            'tarif_per_m3' => 3100,
            'biaya_abodemen' => 5000,
            'berlaku_mulai' => '2028-01-01',
        ])->assertCreated()->json('data.id');
        $this->deleteJson("/api/v1/admin/tarif/{$tId}")->assertOk();
    }

    public function test_pull_sync_returns_pendapatan_kotor_diterima_and_volume_air_per_periode(): void
    {
        $cater = User::where('username', 'cater1')->firstOrFail();
        $pelanggan = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();

        Sanctum::actingAs($cater);
        $this->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pelanggan->id,
            'periode' => '2026-12',
            'stan_kini' => $pelanggan->stan_awal + 8,
        ])->assertCreated();

        $pull = $this->getJson('/api/v1/cater/sync/pull?periode=2026-12')->assertOk();
        $this->assertGreaterThan(0, (int) $pull->json('data.periode_aktif.pendapatan_kotor'));
        $this->assertSame(8, (int) $pull->json('data.periode_aktif.total_pemakaian_m3'));
    }
}
