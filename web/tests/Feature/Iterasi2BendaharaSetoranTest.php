<?php

namespace Tests\Feature;

use App\Models\FotoMeter;
use App\Models\Pelanggan;
use App\Models\PeriodePencatatan;
use App\Models\User;
use App\Services\CaterCashLedgerService;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class Iterasi2BendaharaSetoranTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(DatabaseSeeder::class);
    }

    public function test_fifo_cross_period_deposit_matches_exact_numerical_scenario(): void
    {
        $cater1 = User::where('username', 'cater1')->firstOrFail();
        $bendahara = User::where('username', 'bendahara')->firstOrFail();

        PeriodePencatatan::firstOrCreate(
            ['periode' => '2026-11'],
            ['status' => 'dibuka', 'is_aktif' => false, 'jatuh_tempo_hari' => 25]
        );

        $pNov = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();
        $pDes = Pelanggan::where('nomor_id_pelanggan', '010002')->firstOrFail();

        Sanctum::actingAs($cater1);
        $tNovId = $this->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pNov->id,
            'periode' => '2026-11',
            'stan_kini' => $pNov->stan_awal + 10, // Rp 30.000
        ])->assertCreated()->json('data.bill.id');

        $tDesId = $this->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pDes->id,
            'periode' => '2026-12',
            'stan_kini' => $pDes->stan_awal + 20, // Rp 55.000
        ])->assertCreated()->json('data.bill.id');

        // Cater terima tunai keduanya (Nov = 30.000, Des = 55.000 -> total 85.000)
        $this->postJson('/api/v1/cater/payments', [
            'client_submission_id' => (string) Str::uuid(),
            'tagihan_id' => $tNovId,
        ])->assertCreated();
        $this->postJson('/api/v1/cater/payments', [
            'client_submission_id' => (string) Str::uuid(),
            'tagihan_id' => $tDesId,
        ])->assertCreated();

        // Bendahara verifikasi setoran parsial Rp 40.000 -> FIFO melunasi 2026-11 (30.000) & sebagian 2026-12 (10.000)
        Sanctum::actingAs($bendahara);
        $this->postJson("/api/v1/bendahara/setoran/{$cater1->id}/verify", [
            'nominal_fisik' => 40000,
            'catatan' => 'Setoran tahap 1 FIFO',
        ])->assertOk()
            ->assertJsonPath('data.sisa_sesudah', 45000);

        $ledger = app(CaterCashLedgerService::class)->getCaterSummary($cater1->id, '2026-12');
        $this->assertSame(45000, (int) $ledger['total_sisa_belum_disetor']);
        $this->assertSame(0, (int) $ledger['sisa_periode_sebelumnya']);
    }

    public function test_smallest_first_setoran_settlement_marks_covered_partial_and_unpaid(): void
    {
        $cater1 = User::where('username', 'cater1')->firstOrFail();
        $bendahara = User::where('username', 'bendahara')->firstOrFail();

        $p1 = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();
        $p2 = Pelanggan::where('nomor_id_pelanggan', '010002')->firstOrFail();

        Sanctum::actingAs($cater1);
        $t1Id = $this->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $p1->id,
            'periode' => '2026-12',
            'stan_kini' => $p1->stan_awal + 4, // Rp 15.000
        ])->assertCreated()->json('data.bill.id');

        $t2Id = $this->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $p2->id,
            'periode' => '2026-12',
            'stan_kini' => $p2->stan_awal + 10, // Rp 30.000
        ])->assertCreated()->json('data.bill.id');

        $this->postJson('/api/v1/cater/payments', [
            'client_submission_id' => (string) Str::uuid(),
            'tagihan_id' => $t1Id,
        ])->assertCreated();
        $this->postJson('/api/v1/cater/payments', [
            'client_submission_id' => (string) Str::uuid(),
            'tagihan_id' => $t2Id,
        ])->assertCreated();

        // Setor Rp 25.000 -> t1 (15.000) tercukupi penuh, t2 (30.000) sebagian (10.000 tercukupi, 20.000 sisa)
        Sanctum::actingAs($bendahara);
        $this->postJson("/api/v1/bendahara/setoran/{$cater1->id}/verify", [
            'nominal_fisik' => 25000,
            'catatan' => 'Uji smallest-first',
        ])->assertOk();

        Sanctum::actingAs($cater1);
        $overview = $this->getJson('/api/v1/cater/setoran?periode=2026-12')->assertOk();
        $items = collect($overview->json('data.belum_disetor'));
        $small = $items->firstWhere('tagihan_id', $t1Id);
        $big = $items->firstWhere('tagihan_id', $t2Id);
        $this->assertSame('tercukupi', $small['coverage_status']);
        $this->assertSame('sebagian', $big['coverage_status']);
        $this->assertSame(10000, $big['nominal_tercukupi']);
        $this->assertSame(20000, $big['sisa_belum_tercukupi']);
    }

    public function test_bendahara_api_direct_payment_exports_and_meter_photo_cors(): void
    {
        Storage::fake('public');
        Storage::disk('public')->put('meter-photos/2026-12/test.jpg', 'fake-image-bytes');

        $cater1 = User::where('username', 'cater1')->firstOrFail();
        $bendahara = User::where('username', 'bendahara')->firstOrFail();
        $pelanggan = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();

        Sanctum::actingAs($cater1);
        $created = $this->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pelanggan->id,
            'periode' => '2026-12',
            'stan_kini' => $pelanggan->stan_awal + 6,
        ])->assertCreated();
        $readingId = $created->json('data.reading.id');
        $tagihanId = $created->json('data.bill.id');

        $foto = FotoMeter::create([
            'pembacaan_meter_id' => $readingId,
            'file_path' => 'meter-photos/2026-12/test.jpg',
            'file_size_kb' => 12,
            'status_upload' => 'uploaded',
            'uploaded_at' => now(),
        ]);

        // Endpoint foto meter mengembalikan header CORS
        $this->get("/api/v1/media/meter-photos/{$foto->id}")
            ->assertOk()
            ->assertHeader('Access-Control-Allow-Origin', '*');

        Sanctum::actingAs($bendahara);
        $this->getJson('/api/v1/bendahara/pelanggan')->assertOk();
        $this->getJson("/api/v1/bendahara/pelanggan/{$pelanggan->id}")->assertOk();
        $this->postJson("/api/v1/bendahara/tunggakan/{$tagihanId}/pay")
            ->assertOk()
            ->assertJsonPath('data.status_dana', 'masuk_kas');
        $this->get("/api/v1/bendahara/tagihan/{$tagihanId}/bukti-pdf")->assertOk();
        $this->get('/api/v1/bendahara/rekap/export/pdf?periode=2026-12')->assertOk();
        $this->get('/api/v1/bendahara/rekap/export/excel?periode=2026-12')->assertOk();
    }

    public function test_cater_arrears_filters_batch_payment_and_pdf_export(): void
    {
        $cater1 = User::where('username', 'cater1')->firstOrFail();
        $pelanggan = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();

        Sanctum::actingAs($cater1);
        $res = $this->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pelanggan->id,
            'periode' => '2026-12',
            'stan_kini' => $pelanggan->stan_awal + 5,
        ])->assertCreated();
        $billId = $res->json('data.bill.id');

        $this->getJson('/api/v1/cater/arrears?q=010001')->assertOk();
        $this->get('/api/v1/cater/arrears/export-pdf')->assertOk();

        $this->postJson('/api/v1/cater/payments/batch', [
            'client_batch_id' => (string) Str::uuid(),
            'tagihan_ids' => [$billId],
        ])->assertCreated();

        // Anti double-pay
        $this->postJson('/api/v1/cater/payments', [
            'client_submission_id' => (string) Str::uuid(),
            'tagihan_id' => $billId,
        ])->assertStatus(409);
    }
}
