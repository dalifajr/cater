<?php

namespace Tests\Feature;

use App\Models\Golongan;
use App\Models\Jalur;
use App\Models\Pelanggan;
use App\Models\Pembayaran;
use App\Models\PeriodePencatatan;
use App\Models\Tagihan;
use App\Models\TransaksiPaymentGateway;
use App\Models\User;
use App\Models\VersiTarif;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;
use Tests\TestCase;

/**
 * Suite Pengujian Black-Box Komprehensif Iterasi 4 (Proposal v62 Tabel 3.3 & Lampiran 4A):
 * - Akurasi penghitungan tagihan lintas golongan, pemakaian 0 m³, & snapshot versi tarif baru
 * - Midtrans Sandbox (anti double-pay tunai vs digital, status cancel/deny, SHA-512, idempotensi)
 * - Keamanan (HTTP Security Headers & Rate Limiting Portal Pelanggan)
 * - Kesiapan halaman pada kondisi data kosong (0 bacaan / 0 setoran) di seluruh peran
 */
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

        $token = $this->postJson('/api/v1/auth/login', [
            'username' => 'cater1',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        $jalur1 = Jalur::where('kode_jalur', '01')->firstOrFail();
        $golRt = Golongan::where('kode_golongan', 'RT')->firstOrFail();
        $golUsh = Golongan::where('kode_golongan', 'USH')->firstOrFail();
        $golSos = Golongan::where('kode_golongan', 'SOS')->firstOrFail();

        $pRtNormal = Pelanggan::where('jalur_id', $jalur1->id)->where('golongan_id', $golRt->id)->orderBy('id')->firstOrFail();
        $pRtZero = Pelanggan::where('jalur_id', $jalur1->id)->where('golongan_id', $golRt->id)->where('id', '!=', $pRtNormal->id)->orderBy('id')->firstOrFail();
        $pUsh = Pelanggan::where('jalur_id', $jalur1->id)->where('golongan_id', $golUsh->id)->orderBy('id')->firstOrFail();
        $pSos = Pelanggan::where('jalur_id', $jalur1->id)->where('golongan_id', $golSos->id)->orderBy('id')->firstOrFail();

        // 1. RT Normal (+10 m³): (10 × 2.500) + 5.000 = Rp 30.000
        $resRt = $this->withToken($token)->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pRtNormal->id,
            'periode' => '2026-12',
            'stan_kini' => $pRtNormal->stan_awal + 10,
            'tipe_pembacaan' => 'normal',
        ])->assertCreated();
        $resRt->assertJsonPath('data.bill.total_tagihan', 30000);
        $oldBillId = $resRt->json('data.bill.id');

        // 2. RT Pemakaian 0 m³: (0 × 2.500) + 5.000 = Rp 5.000 (abodemen tetap berlaku)
        $this->withToken($token)->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pRtZero->id,
            'periode' => '2026-12',
            'stan_kini' => $pRtZero->stan_awal,
            'tipe_pembacaan' => 'normal',
        ])->assertCreated()
            ->assertJsonPath('data.bill.pemakaian_m3', 0)
            ->assertJsonPath('data.bill.total_tagihan', 5000);

        // 3. Usaha / Niaga (+10 m³): (10 × 4.000) + 5.000 = Rp 45.000
        $this->withToken($token)->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pUsh->id,
            'periode' => '2026-12',
            'stan_kini' => $pUsh->stan_awal + 10,
            'tipe_pembacaan' => 'normal',
        ])->assertCreated()
            ->assertJsonPath('data.bill.total_tagihan', 45000);

        // 4. Sosial / Ibadah (+10 m³): (10 × 1.500) + 5.000 = Rp 20.000
        $this->withToken($token)->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pSos->id,
            'periode' => '2026-12',
            'stan_kini' => $pSos->stan_awal + 10,
            'tipe_pembacaan' => 'normal',
        ])->assertCreated()
            ->assertJsonPath('data.bill.total_tagihan', 20000);

        // 5. Perubahan Versi Tarif RT (v2 = Rp 3.000/m³) disetujui Pimpinan -> tagihan lama tetap snapshot Rp 2.500, tagihan periode baru Rp 3.000
        $this->actingAs($admin)->post('/admin/tarif/propose', [
            'golongan_id' => $golRt->id,
            'tarif_per_m3' => 3000,
            'biaya_abodemen' => 5000,
            'berlaku_mulai' => '2027-01-01',
            'catatan_persetujuan' => 'Penyesuaian tarif 2027',
        ])->assertRedirect();

        $tarifV2 = VersiTarif::where('golongan_id', $golRt->id)
            ->where('status', 'menunggu_persetujuan')
            ->latest('id')
            ->firstOrFail();

        $this->actingAs($pimpinan)->post('/pimpinan/tarif/' . $tarifV2->id . '/decide', [
            'aksi' => 'setujui',
            'catatan_persetujuan' => 'Disetujui rapat pengurus.',
        ])->assertRedirect();

        $this->actingAs($admin)->post('/admin/periode', [
            'periode' => '2027-01',
            'jatuh_tempo_hari' => 25,
            'status' => 'dibuka',
            'jadikan_aktif' => 1,
        ])->assertRedirect();

        $this->app['auth']->forgetGuards();

        // Bacaan baru periode 2027-01 (+10 m³) harus memakai tarif baru Rp 3.000 -> (10 × 3.000) + 5.000 = Rp 35.000
        $this->withToken($token)->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pRtNormal->id,
            'periode' => '2027-01',
            'stan_kini' => $pRtNormal->stan_awal + 20,
            'tipe_pembacaan' => 'normal',
        ])->assertCreated()
            ->assertJsonPath('data.bill.tarif_per_m3_snapshot', 3000)
            ->assertJsonPath('data.bill.total_tagihan', 35000);

        // Tagihan lama (2026-12) tidak berubah dan tetap Rp 30.000 (snapshot Rp 2.500)
        $oldBill = Tagihan::findOrFail($oldBillId);
        $this->assertSame(2500, (int) $oldBill->tarif_per_m3_snapshot);
        $this->assertSame(30000, (int) $oldBill->total_tagihan);
    }

    public function test_blackbox_midtrans_sandbox_anti_double_pay_and_cancel_status(): void
    {
        config(['services.midtrans.server_key' => 'SB-Mid-server-BlackBoxTestKey']);

        $token = $this->postJson('/api/v1/auth/login', [
            'username' => 'cater1',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        $p1 = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();
        $p2 = Pelanggan::where('nomor_id_pelanggan', '010002')->firstOrFail();

        $b1Id = $this->withToken($token)->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $p1->id,
            'periode' => '2026-12',
            'stan_kini' => $p1->stan_awal + 10,
            'tipe_pembacaan' => 'normal',
        ])->assertCreated()->json('data.bill.id');

        $b2Id = $this->withToken($token)->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $p2->id,
            'periode' => '2026-12',
            'stan_kini' => $p2->stan_awal + 8,
            'tipe_pembacaan' => 'normal',
        ])->assertCreated()->json('data.bill.id');

        // 1. Checkout Midtrans untuk p1 -> webhook cancel/deny harus menjaga status tagihan tetap belum_bayar
        $checkout = $this->postJson('/api/v1/public/bills/010001/checkout', [
            'tagihan_id' => $b1Id,
        ])->assertCreated();
        $orderId = $checkout->json('data.order_id');
        $gross = (string) ((int) $checkout->json('data.gross_amount')) . '.00';
        $sigCancel = hash('sha512', $orderId . '202' . $gross . 'SB-Mid-server-BlackBoxTestKey');

        $this->postJson('/api/v1/webhooks/midtrans', [
            'order_id' => $orderId,
            'status_code' => '202',
            'gross_amount' => $gross,
            'transaction_status' => 'cancel',
            'payment_type' => 'qris',
            'signature_key' => $sigCancel,
        ])->assertOk();

        $this->assertSame('belum_bayar', Tagihan::findOrFail($b1Id)->status);
        $this->assertSame('cancel', TransaksiPaymentGateway::where('order_id', $orderId)->firstOrFail()->transaction_status);

        // 2. Lunasi p2 secara tunai via Cater -> checkout Midtrans untuk p2 wajib ditolak (anti double-pay)
        $this->withToken($token)->postJson('/api/v1/cater/payments', [
            'client_submission_id' => (string) Str::uuid(),
            'tagihan_id' => $b2Id,
        ])->assertCreated();

        $this->postJson('/api/v1/public/bills/010002/checkout', [
            'tagihan_id' => $b2Id,
        ])->assertStatus(409);

        $this->assertSame(1, Pembayaran::where('tagihan_id', $b2Id)->count());

        // 3. Ping resmi "Test notification URL" Midtrans (payment_notif_test_*) dengan SHA-512 valid -> 200 OK
        $testOrderId = 'payment_notif_test_G123456789_001';
        $sigTest = hash('sha512', $testOrderId . '200' . '10000.00' . 'SB-Mid-server-BlackBoxTestKey');
        $this->postJson('/api/v1/webhooks/midtrans', [
            'order_id' => $testOrderId,
            'status_code' => '200',
            'gross_amount' => '10000.00',
            'transaction_status' => 'settlement',
            'payment_type' => 'credit_card',
            'signature_key' => $sigTest,
        ])->assertOk()->assertJsonPath('success', true);
    }

    public function test_midtrans_status_api_sync_with_secondary_server_key_and_finish_redirect(): void
    {
        config([
            'services.midtrans.server_key' => 'Mid-server-SecondaryCustomKey',
            'services.midtrans.client_key' => 'Mid-client-SandboxTestKey',
            'services.midtrans.webhook_server_key' => 'Mid-server-PrimaryMerchantKey',
            'services.midtrans.is_production' => false,
        ]);

        $token = $this->postJson('/api/v1/auth/login', [
            'username' => 'cater1',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        $p1 = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();
        $p2 = Pelanggan::where('nomor_id_pelanggan', '010002')->firstOrFail();

        $b1Id = $this->withToken($token)->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $p1->id,
            'periode' => '2026-12',
            'stan_kini' => $p1->stan_awal + 12,
            'tipe_pembacaan' => 'normal',
        ])->assertCreated()->json('data.bill.id');

        $b2Id = $this->withToken($token)->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $p2->id,
            'periode' => '2026-12',
            'stan_kini' => $p2->stan_awal + 10,
            'tipe_pembacaan' => 'normal',
        ])->assertCreated()->json('data.bill.id');

        $capturedSnapPayload = null;

        Http::fake([
            'https://app.sandbox.midtrans.com/snap/v1/transactions' => function ($request) use (&$capturedSnapPayload) {
                $capturedSnapPayload = $request->data();
                return Http::response([
                    'token' => 'live-snap-token-' . Str::random(8),
                    'redirect_url' => 'https://app.sandbox.midtrans.com/snap/v4/redirection/demo',
                ], 201);
            },
            'https://api.sandbox.midtrans.com/v2/*/status' => function ($request) {
                preg_match('#/v2/([^/]+)/status$#', $request->url(), $m);
                $oid = $m[1] ?? '';
                $tx = TransaksiPaymentGateway::where('order_id', $oid)->first();
                if (! $tx) {
                    return Http::response(['status_code' => '404', 'status_message' => "Transaction doesn't exist."], 200);
                }

                // Simulasikan skenario Multi-Server-Key Midtrans:
                // Status API menandatangani signature_key memakai kunci lain (Primary Merchant Key), bukan Secondary Key!
                $gross = number_format((float) $tx->gross_amount, 2, '.', '');
                $differentKeySig = hash('sha512', $oid . '200' . $gross . 'Mid-server-CompletelyDifferentPrimaryKey');

                return Http::response([
                    'status_code' => '200',
                    'order_id' => $oid,
                    'gross_amount' => $gross,
                    'transaction_status' => 'settlement',
                    'fraud_status' => 'accept',
                    'payment_type' => 'bank_transfer',
                    'signature_key' => $differentKeySig,
                ], 200);
            },
        ]);

        // 1. Checkout membuat Snap payload dengan callbacks.finish menuju portal /cek-tagihan (bukan example.com)
        $checkout1 = $this->postJson('/api/v1/public/bills/010001/checkout', [
            'tagihan_id' => $b1Id,
        ])->assertCreated();
        $orderId1 = (string) $checkout1->json('data.order_id');
        $this->assertStringContainsString('/cek-tagihan?id=010001', (string) ($capturedSnapPayload['callbacks']['finish'] ?? ''));

        // 2. Polling status portal harus otomatis sinkron via Midtrans Status API & melunasi tagihan tanpa error SHA-512
        $this->getJson('/api/v1/public/payments/' . $orderId1 . '/status?force=1')
            ->assertOk()
            ->assertJsonPath('data.is_paid', true)
            ->assertJsonPath('data.transaction_status', 'settlement');

        $this->assertSame('lunas', Tagihan::findOrFail($b1Id)->status);

        // 3. Finish redirect dari Midtrans (?order_id=...) langsung menampilkan banner sukses & data pelanggan
        $checkout2 = $this->postJson('/api/v1/public/bills/010002/checkout', [
            'tagihan_id' => $b2Id,
        ])->assertCreated();
        $orderId2 = (string) $checkout2->json('data.order_id');

        $this->get('/cek-tagihan?order_id=' . $orderId2 . '&status_code=200&transaction_status=settlement')
            ->assertOk()
            ->assertSee('berhasil diverifikasi')
            ->assertSee('010002');
        $this->assertSame('lunas', Tagihan::findOrFail($b2Id)->status);

        // 4. Webhook inbound tetap ketat verifikasi SHA-512 (tolak palsu 403, terima MIDTRANS_WEBHOOK_SERVER_KEY 200)
        $this->postJson('/api/v1/webhooks/midtrans', [
            'order_id' => 'payment_notif_test_bad',
            'status_code' => '200',
            'gross_amount' => '10000.00',
            'signature_key' => 'invalid_sig',
        ])->assertStatus(403);

        $sigPrimaryWebhook = hash('sha512', 'payment_notif_test_primary' . '200' . '10000.00' . 'Mid-server-PrimaryMerchantKey');
        $this->postJson('/api/v1/webhooks/midtrans', [
            'order_id' => 'payment_notif_test_primary',
            'status_code' => '200',
            'gross_amount' => '10000.00',
            'signature_key' => $sigPrimaryWebhook,
        ])->assertOk()->assertJsonPath('success', true);
    }

    public function test_midtrans_invalidates_stale_pending_order_after_meter_revision_and_regenerates_new_amount(): void
    {
        config([
            'services.midtrans.server_key' => 'Mid-server-TestKey',
            'services.midtrans.client_key' => 'Mid-client-TestKey',
            'services.midtrans.is_production' => false,
        ]);

        $pimpinan = User::where('username', 'pimpinan')->firstOrFail();
        $cater = User::where('username', 'cater1')->firstOrFail();
        $token = $this->postJson('/api/v1/auth/login', [
            'username' => 'cater1',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        $pelanggan = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();

        // 1. Cater salah input (+10 m³ -> Rp 30.000)
        $readingRes = $this->withToken($token)->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pelanggan->id,
            'periode' => '2026-12',
            'stan_kini' => $pelanggan->stan_awal + 10,
            'tipe_pembacaan' => 'normal',
        ])->assertCreated();
        $readingId = (int) $readingRes->json('data.reading.id');
        $billId = (int) $readingRes->json('data.bill.id');
        $this->assertSame(30000, (int) $readingRes->json('data.bill.total_tagihan'));

        $snapRequests = [];
        $expiredOrders = [];

        Http::fake([
            'https://app.sandbox.midtrans.com/snap/v1/transactions' => function ($request) use (&$snapRequests) {
                $snapRequests[] = $request->data();
                return Http::response([
                    'token' => 'snap-token-' . count($snapRequests),
                    'redirect_url' => 'https://app.sandbox.midtrans.com/snap/v4/redirection/' . count($snapRequests),
                ], 201);
            },
            'https://api.sandbox.midtrans.com/v2/*/expire' => function ($request) use (&$expiredOrders) {
                preg_match('#/v2/([^/]+)/expire$#', $request->url(), $m);
                $expiredOrders[] = $m[1] ?? '';
                return Http::response(['status_code' => '407', 'transaction_status' => 'expire'], 200);
            },
        ]);

        // 2. Pelanggan membuka checkout Midtrans -> terbentuk order lama sebesar Rp 30.000
        $firstCheckout = $this->postJson('/api/v1/public/bills/010001/checkout', [
            'tagihan_id' => $billId,
        ])->assertCreated();
        $oldOrderId = (string) $firstCheckout->json('data.order_id');
        $this->assertSame(30000, (int) $firstCheckout->json('data.gross_amount'));
        $this->assertSame(30000, (int) $snapRequests[0]['transaction_details']['gross_amount']);

        // 3. Cater mengajukan koreksi stan menjadi +1 m³ (Rp 7.500), lalu Pimpinan menyetujui
        $koreksi = \App\Models\JejakKoreksi::create([
            'entitas_tipe' => 'pembacaan_meter',
            'entitas_id' => $readingId,
            'pemohon_id' => $cater->id,
            'alasan_koreksi' => 'Salah input stan meter seharusnya +1 m3',
            'nilai_sebelum' => ['stan_kini' => $pelanggan->stan_awal + 10],
            'nilai_sesudah' => ['stan_kini_usulan' => $pelanggan->stan_awal + 1],
            'status' => 'menunggu',
        ]);

        $this->actingAs($pimpinan)->post('/pimpinan/koreksi/' . $koreksi->id . '/resolve', [
            'aksi' => 'setujui',
            'stan_kini_baru' => $pelanggan->stan_awal + 1,
            'catatan_pimpinan' => 'Disetujui revisi meter menjadi +1 m3.',
        ])->assertRedirect()->assertSessionHas('success');

        $this->assertSame(7500, (int) Tagihan::findOrFail($billId)->total_tagihan);
        $this->assertSame('cancel', TransaksiPaymentGateway::where('order_id', $oldOrderId)->firstOrFail()->transaction_status);
        $this->assertContains($oldOrderId, $expiredOrders);

        // 4. Pelanggan checkout ulang -> WAJIB dapat order_id & Snap token BARU sebesar Rp 7.500 (bukan Rp 30.000!)
        $secondCheckout = $this->postJson('/api/v1/public/bills/010001/checkout', [
            'tagihan_id' => $billId,
        ])->assertCreated();
        $newOrderId = (string) $secondCheckout->json('data.order_id');
        $this->assertNotSame($oldOrderId, $newOrderId);
        $this->assertSame(7500, (int) $secondCheckout->json('data.gross_amount'));
        $this->assertSame(7500, (int) $snapRequests[1]['transaction_details']['gross_amount']);

        // 5. Fallback guard: meski ada pending order basi di DB dengan nominal lama (misal revisi terjadi sebelum patch),
        // createSnapTransaction tetap mendeteksi beda nominal, membatalkannya, dan membuat Snap token baru sesuai nominal tagihan!
        TransaksiPaymentGateway::where('order_id', $newOrderId)->update(['gross_amount' => 30000]);
        $thirdCheckout = $this->postJson('/api/v1/public/bills/010001/checkout', [
            'tagihan_id' => $billId,
        ])->assertCreated();
        $this->assertNotSame($newOrderId, (string) $thirdCheckout->json('data.order_id'));
        $this->assertSame(7500, (int) $thirdCheckout->json('data.gross_amount'));
        $this->assertSame('cancel', TransaksiPaymentGateway::where('order_id', $newOrderId)->firstOrFail()->transaction_status);
    }

    public function test_cater_midtrans_qris_batch_settlement_fallback_snap_and_zero_cash_liability(): void
    {
        config([
            'services.midtrans.server_key' => 'Mid-server-CaterQrisTestKey',
            'services.midtrans.client_key' => 'Mid-client-CaterQrisTestKey',
            'services.midtrans.is_production' => false,
        ]);

        $admin = User::where('username', 'admin1')->firstOrFail();
        $this->actingAs($admin)->post('/admin/periode', [
            'periode' => '2027-01',
            'jatuh_tempo_hari' => 25,
            'status' => 'dibuka',
            'jadikan_aktif' => 0,
        ])->assertRedirect();
        $this->app['auth']->forgetGuards();

        $token = $this->postJson('/api/v1/auth/login', [
            'username' => 'cater1',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        $p1 = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();
        $p2 = Pelanggan::where('nomor_id_pelanggan', '010002')->firstOrFail();
        $pJalur2 = Pelanggan::where('nomor_id_pelanggan', '020001')->firstOrFail();

        // Buat 2 tagihan belum bayar untuk p1 (2026-12 = Rp 30.000, 2027-01 = Rp 20.000 -> total Rp 50.000)
        $b1 = (int) $this->withToken($token)->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $p1->id,
            'periode' => '2026-12',
            'stan_kini' => $p1->stan_awal + 10,
            'tipe_pembacaan' => 'normal',
        ])->assertCreated()->json('data.bill.id');

        $b2 = (int) $this->withToken($token)->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $p1->id,
            'periode' => '2027-01',
            'stan_kini' => $p1->stan_awal + 16,
            'tipe_pembacaan' => 'normal',
        ])->assertCreated()->json('data.bill.id');

        $bOther = (int) $this->withToken($token)->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $p2->id,
            'periode' => '2026-12',
            'stan_kini' => $p2->stan_awal + 8,
            'tipe_pembacaan' => 'normal',
        ])->assertCreated()->json('data.bill.id');

        // 1. Skenario Core API QRIS sukses (call ke-1 = 201 QRIS) & Fallback otomatis (call ke-2 = 403 -> Snap Redirect)
        Http::fake([
            'https://api.sandbox.midtrans.com/v2/charge' => Http::sequence()
                ->push([
                    'status_code' => '201',
                    'transaction_status' => 'pending',
                    'payment_type' => 'qris',
                    'qr_string' => '00020101021226620014ID.CO.GOPAY.WWW',
                    'actions' => [
                        [
                            'name' => 'generate-qr-code',
                            'method' => 'GET',
                            'url' => 'https://api.sandbox.midtrans.com/v2/qris/demo-uuid/qr-code',
                        ],
                    ],
                    'expiry_time' => now()->addMinutes(15)->format('Y-m-d H:i:s'),
                ], 201)
                ->push(['status_message' => 'Forbidden'], 403),
            'https://app.sandbox.midtrans.com/snap/v1/transactions' => Http::response([
                'token' => 'snap-fallback-token-001',
                'redirect_url' => 'https://app.sandbox.midtrans.com/snap/v4/redirection/snap-fallback-token-001',
            ], 201),
            'https://api.sandbox.midtrans.com/v2/*/status' => function ($request) {
                preg_match('#/v2/([^/]+)/status$#', $request->url(), $m);
                $oid = $m[1] ?? '';
                $tx = TransaksiPaymentGateway::where('order_id', $oid)->firstOrFail();
                // Order yang dibuat lewat Core API (memiliki qr_code_url) disimulasikan settlement;
                // order fallback Snap tetap pending agar dapat diuji pembatalannya.
                $status = $tx->qr_code_url ? 'settlement' : 'pending';
                return Http::response([
                    'status_code' => $status === 'settlement' ? '200' : '201',
                    'order_id' => $oid,
                    'gross_amount' => number_format((float) $tx->gross_amount, 2, '.', ''),
                    'transaction_status' => $status,
                    'fraud_status' => 'accept',
                    'payment_type' => 'qris',
                ], 200);
            },
            'https://api.sandbox.midtrans.com/v2/*/expire' => Http::response([
                'status_code' => '407',
                'transaction_status' => 'expire',
            ], 200),
        ]);

        $qrisRes = $this->withToken($token)->postJson('/api/v1/cater/payments/midtrans/qris', [
            'tagihan_ids' => [$b1, $b2],
        ])->assertCreated();

        $qrisRes->assertJsonPath('data.display_mode', 'core_qris')
            ->assertJsonPath('data.gross_amount', 50000)
            ->assertJsonPath('data.qr_code_url', 'https://api.sandbox.midtrans.com/v2/qris/demo-uuid/qr-code');

        $orderId = (string) $qrisRes->json('data.order_id');

        // Polling status -> kedua tagihan otomatis lunas & masuk_kas, kewajiban setor tunai Cater tetap Rp 0!
        $statusRes = $this->withToken($token)
            ->getJson('/api/v1/cater/payments/midtrans/' . $orderId . '/status?force=1')
            ->assertOk();

        $statusRes->assertJsonPath('data.is_paid', true)
            ->assertJsonPath('data.jumlah_tagihan', 2)
            ->assertJsonPath('data.total_nominal', 50000);

        $this->assertSame('lunas', Tagihan::findOrFail($b1)->status);
        $this->assertSame('lunas', Tagihan::findOrFail($b2)->status);
        $this->assertSame(2, Pembayaran::whereIn('tagihan_id', [$b1, $b2])->where('kanal_bayar', 'midtrans')->where('status_dana', 'masuk_kas')->count());

        $setoranRes = $this->withToken($token)->getJson('/api/v1/cater/setoran')->assertOk();
        $this->assertSame(0, (int) $setoranRes->json('data.summary.total_sisa_belum_disetor'));

        // 2. Skenario Fallback otomatis: call ke-2 ke /v2/charge 403 -> otomatis pakai Snap Redirect!
        $fallbackRes = $this->withToken($token)->postJson('/api/v1/cater/payments/midtrans/qris', [
            'tagihan_ids' => [$bOther],
        ])->assertCreated();

        $fallbackRes->assertJsonPath('data.display_mode', 'snap_redirect')
            ->assertJsonPath('data.snap_redirect_url', 'https://app.sandbox.midtrans.com/snap/v4/redirection/snap-fallback-token-001');

        // 3. Isolasi jalur: Cater Jalur 01 dilarang membuat QRIS untuk tagihan pelanggan Jalur 02 (403)
        $caterJalur2 = User::whereHas('penugasanCater', fn ($q) => $q->where('jalur_id', $pJalur2->jalur_id)->where('is_active', true))->firstOrFail();
        $this->app['auth']->forgetGuards();
        $tokenCater2 = $this->postJson('/api/v1/auth/login', [
            'username' => $caterJalur2->username,
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        $this->app['auth']->forgetGuards();
        $bJalur2 = (int) $this->withToken($tokenCater2)->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pJalur2->id,
            'periode' => '2026-12',
            'stan_kini' => $pJalur2->stan_awal + 5,
            'tipe_pembacaan' => 'normal',
        ])->assertCreated()->json('data.bill.id');

        $this->app['auth']->forgetGuards();
        $this->withToken($token)->postJson('/api/v1/cater/payments/midtrans/qris', [
            'tagihan_ids' => [$bJalur2],
        ])->assertStatus(403);

        // 4. Tombol Batal Cater:
        //    - Order yang masih pending -> dibatalkan di server + /expire (200 OK, tagihan tetap belum_bayar)
        //    - Order yang sudah lunas -> ditolak batal (409 already_paid)
        $fallbackOrderId = (string) $fallbackRes->json('data.order_id');
        $this->withToken($token)
            ->postJson('/api/v1/cater/payments/midtrans/' . $fallbackOrderId . '/cancel')
            ->assertOk()
            ->assertJsonPath('success', true)
            ->assertJsonPath('data.transaction_status', 'cancel');

        $this->assertSame('cancel', TransaksiPaymentGateway::where('order_id', $fallbackOrderId)->firstOrFail()->transaction_status);
        $this->assertSame('belum_bayar', Tagihan::findOrFail($bOther)->status);

        $this->withToken($token)
            ->postJson('/api/v1/cater/payments/midtrans/' . $orderId . '/cancel')
            ->assertStatus(409)
            ->assertJsonPath('already_paid', true);

        // 5. Ketika Cater melunasi tagihan via Cash (tunai) -> QRIS yang sudah ter-create otomatis
        //    dibatalkan di Midtrans dan dipertahankan (prinsip non-deletion Bab 3.7.3) dengan status cancel + superseded_by_cash=true,
        //    tersembunyi pada filter default Rekonsiliasi Bendahara namun tetap dapat diaudit via filter 'superseded'
        $this->withToken($token)->postJson('/api/v1/cater/payments/batch', [
            'client_batch_id' => (string) Str::uuid(),
            'tagihan_ids' => [$bOther],
        ])->assertCreated();

        $supersededTx = TransaksiPaymentGateway::where('order_id', $fallbackOrderId)->firstOrFail();
        $this->assertSame('cancel', $supersededTx->transaction_status);
        $this->assertTrue((bool) ($supersededTx->raw_webhook_payload['superseded_by_cash'] ?? false));

        // Tampilan default Rekonsiliasi Bendahara menyembunyikan transaksi beralih tunai, namun filter 'superseded' menampilkannya
        $bendahara = User::where('username', 'bendahara')->firstOrFail();
        $this->actingAs($bendahara)->get('/bendahara/midtrans')
            ->assertOk()
            ->assertDontSee($fallbackOrderId)
            ->assertSee($orderId);
        $this->actingAs($bendahara)->get('/bendahara/midtrans?status=superseded')
            ->assertOk()
            ->assertSee($fallbackOrderId);

        // Transaksi yang benar-benar sudah settlement (orderId) tetap utuh di log rekonsiliasi
        $this->assertTrue(TransaksiPaymentGateway::where('order_id', $orderId)->exists());
    }

    public function test_public_portal_can_pay_all_unpaid_bills_in_one_midtrans_checkout(): void
    {
        config([
            'services.midtrans.server_key' => 'Mid-server-PortalPayAllKey',
            'services.midtrans.client_key' => 'Mid-client-PortalPayAllKey',
            'services.midtrans.is_production' => false,
        ]);

        $admin = User::where('username', 'admin1')->firstOrFail();
        $this->actingAs($admin)->post('/admin/periode', [
            'periode' => '2027-01',
            'jatuh_tempo_hari' => 25,
            'status' => 'dibuka',
            'jadikan_aktif' => 0,
        ])->assertRedirect();
        $this->app['auth']->forgetGuards();

        $token = $this->postJson('/api/v1/auth/login', [
            'username' => 'cater1',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        $pel = Pelanggan::where('nomor_id_pelanggan', '010003')->firstOrFail();

        // Terbitkan 2 tagihan belum bayar (Rp 30.000 + Rp 20.000 = Rp 50.000)
        $b1 = (int) $this->withToken($token)->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pel->id,
            'periode' => '2026-12',
            'stan_kini' => $pel->stan_awal + 10,
            'tipe_pembacaan' => 'normal',
        ])->assertCreated()->json('data.bill.id');

        $b2 = (int) $this->withToken($token)->postJson('/api/v1/cater/readings', [
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pel->id,
            'periode' => '2027-01',
            'stan_kini' => $pel->stan_awal + 16,
            'tipe_pembacaan' => 'normal',
        ])->assertCreated()->json('data.bill.id');

        // Halaman portal menampilkan tombol "Lunasi Semua Tagihan (2 Bulan"
        $this->get('/cek-tagihan?id=010003')
            ->assertOk()
            ->assertSee('Lunasi Semua Tagihan (2 Bulan');

        $capturedSnap = null;
        Http::fake([
            'https://app.sandbox.midtrans.com/snap/v1/transactions' => function ($request) use (&$capturedSnap) {
                $capturedSnap = $request->data();
                return Http::response([
                    'token' => 'snap-pay-all-token-001',
                    'redirect_url' => 'https://app.sandbox.midtrans.com/snap/v4/redirection/pay-all-001',
                ], 201);
            },
            'https://api.sandbox.midtrans.com/v2/*/status' => function ($request) {
                preg_match('#/v2/([^/]+)/status$#', $request->url(), $m);
                $oid = $m[1] ?? '';
                return Http::response([
                    'status_code' => '200',
                    'order_id' => $oid,
                    'gross_amount' => '50000.00',
                    'transaction_status' => 'settlement',
                    'fraud_status' => 'accept',
                    'payment_type' => 'qris',
                ], 200);
            },
        ]);

        // Checkout dengan pay_all: true -> 1 transaksi Snap berisi 2 item_details total Rp 50.000
        $checkoutRes = $this->postJson('/api/v1/public/bills/010003/checkout', [
            'pay_all' => true,
        ])->assertCreated();

        $checkoutRes->assertJsonPath('data.gross_amount', 50000)
            ->assertJsonPath('data.jumlah_tagihan', 2);
        $this->assertCount(2, $capturedSnap['item_details'] ?? []);
        $orderId = (string) $checkoutRes->json('data.order_id');

        // Polling status -> melunasi KEDUA tagihan sekaligus menjadi lunas & masuk_kas!
        $this->getJson('/api/v1/public/payments/' . $orderId . '/status?force=1')
            ->assertOk()
            ->assertJsonPath('data.is_paid', true)
            ->assertJsonPath('data.jumlah_tagihan', 2)
            ->assertJsonCount(2, 'data.pembayaran');

        $this->assertSame('lunas', Tagihan::findOrFail($b1)->status);
        $this->assertSame('lunas', Tagihan::findOrFail($b2)->status);
        $this->assertSame(2, Pembayaran::whereIn('tagihan_id', [$b1, $b2])->where('kanal_bayar', 'midtrans')->where('status_dana', 'masuk_kas')->count());

        // Setelah lunas, tombol "Lunasi Semua Tagihan" tidak tampil lagi
        $this->get('/cek-tagihan?id=010003')
            ->assertOk()
            ->assertDontSee('Lunasi Semua Tagihan');
    }

    public function test_blackbox_security_headers_and_portal_rate_limiting(): void
    {
        $webRes = $this->get('/cek-tagihan?id=010001')->assertOk();
        $webRes->assertHeader('X-Content-Type-Options', 'nosniff')
            ->assertHeader('X-Frame-Options', 'SAMEORIGIN')
            ->assertHeader('Referrer-Policy', 'strict-origin-when-cross-origin')
            ->assertHeader('Permissions-Policy', 'camera=(), microphone=(), geolocation=()')
            ->assertHeader('X-RateLimit-Limit', '30');

        $apiRes = $this->getJson('/api/v1/health')->assertOk();
        $apiRes->assertHeader('X-Content-Type-Options', 'nosniff')
            ->assertHeader('X-Frame-Options', 'SAMEORIGIN');
    }

    public function test_blackbox_empty_state_pages_render_without_errors_across_all_roles(): void
    {
        $admin = User::where('username', 'admin1')->firstOrFail();
        $bendahara = User::where('username', 'bendahara')->firstOrFail();
        $pimpinan = User::where('username', 'pimpinan')->firstOrFail();

        // Pastikan seluruh halaman utama & analitik tetap 200 OK saat belum ada 1 pun bacaan/transaksi
        $this->actingAs($admin)->get('/admin')->assertOk();
        $this->actingAs($admin)->get('/admin/pelanggan')->assertOk();
        $this->actingAs($admin)->get('/admin/periode')->assertOk();
        $this->actingAs($admin)->get('/admin/tarif')->assertOk();
        $this->actingAs($admin)->get('/admin/jalur')->assertOk();
        $this->actingAs($admin)->get('/admin/users')->assertOk();
        $this->actingAs($admin)->get('/admin/koreksi')->assertOk();
        $this->actingAs($admin)->get('/admin/sistem')->assertOk();

        $this->actingAs($bendahara)->get('/bendahara')->assertOk();
        $this->actingAs($bendahara)->get('/bendahara/pelanggan')->assertOk();
        $this->actingAs($bendahara)->get('/bendahara/setoran')->assertOk();
        $this->actingAs($bendahara)->get('/bendahara/tunggakan')->assertOk();
        $this->actingAs($bendahara)->get('/bendahara/rekap')->assertOk();
        $this->actingAs($bendahara)->get('/bendahara/midtrans')->assertOk();

        $this->actingAs($pimpinan)->get('/pimpinan')->assertOk();
        $this->actingAs($pimpinan)->get('/pimpinan/tarif')->assertOk();
        $this->actingAs($pimpinan)->get('/pimpinan/audit')->assertOk();
        $this->actingAs($pimpinan)->get('/pimpinan/laporan')->assertOk();

        $this->get('/')->assertOk();
        $this->get('/cek-tagihan')->assertOk();
        $this->get('/panduan')->assertOk();
        $this->get('/kontak')->assertOk();
    }
}
