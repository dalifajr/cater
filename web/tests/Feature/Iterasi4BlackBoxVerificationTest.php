<?php

namespace Tests\Feature;

use App\Models\Golongan;
use App\Models\Jalur;
use App\Models\JejakKoreksi;
use App\Models\Pelanggan;
use App\Models\Pembayaran;
use App\Models\Tagihan;
use App\Models\TransaksiPaymentGateway;
use App\Models\User;
use App\Models\VersiTarif;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class Iterasi4BlackBoxVerificationTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(DatabaseSeeder::class);
    }

    public function test_blackbox_billing_accuracy_across_all_golongan_zero_usage_and_tarif_versioning(): void
    {
        $admin = User::where('username', 'admin1')->firstOrFail();
        $pimpinan = User::where('username', 'pimpinan')->firstOrFail();
        $cater = User::where('username', 'cater1')->firstOrFail();

        $jalur1 = Jalur::where('kode_jalur', '01')->firstOrFail();
        $golRt = Golongan::where('kode_golongan', 'RT')->firstOrFail();
        $golUsh = Golongan::where('kode_golongan', 'USH')->firstOrFail();
        $golSos = Golongan::where('kode_golongan', 'SOS')->firstOrFail();

        $pRtNormal = Pelanggan::where('jalur_id', $jalur1->id)->where('golongan_id', $golRt->id)->orderBy('id')->firstOrFail();
        $pRtZero = Pelanggan::where('jalur_id', $jalur1->id)->where('golongan_id', $golRt->id)->where('id', '!=', $pRtNormal->id)->orderBy('id')->firstOrFail();
        $pUsh = Pelanggan::where('jalur_id', $jalur1->id)->where('golongan_id', $golUsh->id)->orderBy('id')->firstOrFail();
        $pSos = Pelanggan::where('jalur_id', $jalur1->id)->where('golongan_id', $golSos->id)->orderBy('id')->firstOrFail();

        $periodeAktif = \App\Models\PeriodePencatatan::active()->periode;
        $nextPeriode = now()->addMonth()->format('Y-m');
        Sanctum::actingAs($cater);

        // RT Normal (+10 m³) = 30.000
        $oldBillId = $this->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pRtNormal->id,
            'periode' => $periodeAktif,
            'stan_kini' => $pRtNormal->stan_awal + 10,
        ])->assertCreated()->assertJsonPath('data.bill.total_tagihan', 30000)->json('data.bill.id');

        // RT 0 m³ = 5.000 (abodemen tetap)
        $this->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pRtZero->id,
            'periode' => $periodeAktif,
            'stan_kini' => $pRtZero->stan_awal,
        ])->assertCreated()->assertJsonPath('data.bill.total_tagihan', 5000);

        // Usaha (+10 m³) = 45.000
        $this->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pUsh->id,
            'periode' => $periodeAktif,
            'stan_kini' => $pUsh->stan_awal + 10,
        ])->assertCreated()->assertJsonPath('data.bill.total_tagihan', 45000);

        // Sosial (+10 m³) = 20.000
        $this->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pSos->id,
            'periode' => $periodeAktif,
            'stan_kini' => $pSos->stan_awal + 10,
        ])->assertCreated()->assertJsonPath('data.bill.total_tagihan', 20000);

        // Tarif baru RT v2 = 3.000/m³ -> disetujui Pimpinan -> periode baru bulan depan
        Sanctum::actingAs($admin);
        \App\Models\AppSetting::setBool(\App\Models\AppSetting::REQUIRE_TARIF_APPROVAL, true);
        $tarifV2Id = $this->postJson('/api/v1/admin/tarif/propose', [
            'golongan_id' => $golRt->id,
            'tarif_per_m3' => 3000,
            'biaya_abodemen' => 5000,
            'berlaku_mulai' => now()->addMonth()->startOfMonth()->toDateString(),
        ])->assertCreated()->json('data.id');

        Sanctum::actingAs($pimpinan);
        $this->postJson("/api/v1/pimpinan/tarif/{$tarifV2Id}/decide", [
            'aksi' => 'setujui',
            'catatan_persetujuan' => 'Disetujui rapat pengurus.',
        ])->assertOk();

        Sanctum::actingAs($admin);
        $this->postJson('/api/v1/admin/periode', [
            'periode' => $nextPeriode,
            'set_aktif' => true,
        ])->assertCreated();

        Sanctum::actingAs($cater);
        $this->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pRtNormal->id,
            'periode' => $nextPeriode,
            'stan_kini' => $pRtNormal->stan_awal + 20, // +10 m³ baru -> 10*3000+5000 = 35000
        ])->assertCreated()->assertJsonPath('data.bill.total_tagihan', 35000);

        // Tagihan lama tetap Rp 30.000
        $this->assertSame(30000, (int) Tagihan::findOrFail($oldBillId)->total_tagihan);
    }

    public function test_midtrans_invalidates_stale_pending_order_after_meter_revision(): void
    {
        $cater = User::where('username', 'cater1')->firstOrFail();
        $pimpinan = User::where('username', 'pimpinan')->firstOrFail();
        $pelanggan = Pelanggan::whereHas('jalur', fn ($q) => $q->where('kode_jalur', '01'))->orderBy('id')->firstOrFail();
        $nomorId = $pelanggan->nomor_id_pelanggan;

        Http::fake([
            '*' => Http::response(['status_code' => '200', 'transaction_status' => 'expire'], 200),
        ]);

        $periodeAktif = \App\Models\PeriodePencatatan::active()->periode;
        Sanctum::actingAs($cater);
        $res = $this->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pelanggan->id,
            'periode' => $periodeAktif,
            'stan_kini' => $pelanggan->stan_awal + 10,
        ])->assertCreated();

        $readingId = $res->json('data.reading.id');
        $billId = $res->json('data.bill.id');

        // Pelanggan checkout Rp 30.000 (pending)
        $checkout = $this->postJson("/api/v1/public/bills/{$nomorId}/checkout", [
            'tagihan_id' => $billId,
        ])->assertCreated();
        $oldOrderId = $checkout->json('data.order_id');

        // Cater lapor salah catat -> Pimpinan revisi menjadi +1 m³ (Rp 7.500)
        $this->postJson("/api/v1/cater/readings/{$readingId}/report-error", [
            'alasan_koreksi' => 'Salah angka meter.',
            'stan_usulan' => $pelanggan->stan_awal + 1,
        ])->assertCreated();

        $koreksi = JejakKoreksi::where('entitas_tipe', 'pembacaan_meter')->latest('id')->firstOrFail();
        Sanctum::actingAs($pimpinan);
        $this->postJson("/api/v1/pimpinan/koreksi/{$koreksi->id}/resolve", [
            'aksi' => 'setujui',
            'stan_kini_baru' => $pelanggan->stan_awal + 1,
            'catatan_pimpinan' => 'Disetujui revisi meter menjadi +1 m3.',
        ])->assertOk();

        $this->assertSame(7500, (int) Tagihan::findOrFail($billId)->total_tagihan);
        $this->assertSame('cancel', TransaksiPaymentGateway::where('order_id', $oldOrderId)->firstOrFail()->transaction_status);
    }

    public function test_public_portal_can_pay_all_unpaid_bills_and_security_headers_present(): void
    {
        $admin = User::where('username', 'admin1')->firstOrFail();
        $cater = User::where('username', 'cater1')->firstOrFail();
        $pel = Pelanggan::whereHas('jalur', fn ($q) => $q->where('kode_jalur', '01'))->orderBy('id')->skip(2)->firstOrFail();
        $nomorId = $pel->nomor_id_pelanggan;

        $periodeAktif = \App\Models\PeriodePencatatan::active()->periode;
        $nextPeriode = now()->addMonth()->format('Y-m');

        Sanctum::actingAs($admin);
        $this->postJson('/api/v1/admin/periode', [
            'periode' => $nextPeriode,
            'set_aktif' => true,
        ])->assertCreated();

        Sanctum::actingAs($cater);
        $this->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pel->id,
            'periode' => $periodeAktif,
            'stan_kini' => $pel->stan_awal + 6,
        ])->assertCreated();
        $this->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pel->id,
            'periode' => $nextPeriode,
            'stan_kini' => $pel->stan_awal + 16,
        ])->assertCreated();

        $this->get('/cek-tagihan?id=' . $nomorId)
            ->assertOk()
            ->assertSee('Lunasi Semua Tagihan')
            ->assertHeader('X-Frame-Options', 'SAMEORIGIN')
            ->assertHeader('X-Content-Type-Options', 'nosniff');

        $this->postJson("/api/v1/public/bills/{$nomorId}/checkout", [
            'pay_all' => true,
        ])->assertCreated();
    }

    public function test_blackbox_empty_state_endpoints_return_ok_across_all_roles(): void
    {
        $admin = User::where('username', 'admin1')->firstOrFail();
        $bendahara = User::where('username', 'bendahara')->firstOrFail();
        $pimpinan = User::where('username', 'pimpinan')->firstOrFail();
        $cater = User::where('username', 'cater1')->firstOrFail();

        Sanctum::actingAs($admin);
        $this->getJson('/api/v1/hub/summary')->assertOk();
        $this->getJson('/api/v1/admin/pelanggan')->assertOk();
        $this->getJson('/api/v1/admin/periode')->assertOk();
        $this->getJson('/api/v1/admin/tarif')->assertOk();
        $this->getJson('/api/v1/admin/jalur')->assertOk();
        $this->getJson('/api/v1/admin/users')->assertOk();
        $this->getJson('/api/v1/admin/koreksi')->assertOk();
        $this->getJson('/api/v1/admin/sistem')->assertOk();

        Sanctum::actingAs($bendahara);
        $this->getJson('/api/v1/hub/summary')->assertOk();
        $this->getJson('/api/v1/bendahara/setoran')->assertOk();
        $this->getJson('/api/v1/bendahara/pelanggan')->assertOk();
        $this->getJson('/api/v1/bendahara/tunggakan')->assertOk();
        $this->getJson('/api/v1/bendahara/midtrans')->assertOk();
        $this->getJson('/api/v1/bendahara/rekap')->assertOk();

        Sanctum::actingAs($pimpinan);
        $this->getJson('/api/v1/hub/summary')->assertOk();
        $this->getJson('/api/v1/pimpinan/dashboard')->assertOk();
        $this->getJson('/api/v1/pimpinan/tarif')->assertOk();
        $this->getJson('/api/v1/pimpinan/audit')->assertOk();
        $this->getJson('/api/v1/pimpinan/laporan')->assertOk();

        Sanctum::actingAs($cater);
        $this->getJson('/api/v1/cater/dashboard')->assertOk();
        $this->getJson('/api/v1/cater/arrears')->assertOk();
        $this->getJson('/api/v1/cater/setoran')->assertOk();
    }
}
