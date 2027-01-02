<?php

namespace Tests\Feature;

use App\Models\FotoMeter;
use App\Models\Golongan;
use App\Models\JejakKoreksi;
use App\Models\Pelanggan;
use App\Models\PembacaanMeter;
use App\Models\Pembayaran;
use App\Models\SetoranCater;
use App\Models\Tagihan;
use App\Models\TransaksiPaymentGateway;
use App\Models\User;
use App\Models\VersiTarif;
use App\Services\MidtransService;
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Str;
use Laravel\Sanctum\Sanctum;
use Tests\TestCase;

class Iterasi3PimpinanPortalMidtransTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(DatabaseSeeder::class);
    }

    private function createUnpaidBill(Pelanggan $pelanggan, User $cater, string $periode = '2026-12', int $usage = 10): array
    {
        $tarif = VersiTarif::where('golongan_id', $pelanggan->golongan_id)->where('status', 'aktif')->firstOrFail();

        $reading = PembacaanMeter::create([
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pelanggan->id,
            'cater_id' => $cater->id,
            'periode' => $periode,
            'tanggal_baca' => now(),
            'stan_lalu' => 100,
            'stan_kini' => 100 + $usage,
            'pemakaian_m3' => $usage,
            'tipe_pembacaan' => 'normal',
            'status_validasi' => 'tervalidasi',
        ]);

        $foto = FotoMeter::create([
            'pembacaan_meter_id' => $reading->id,
            'file_path' => 'meter-photos/' . $periode . '/sample.jpg',
            'file_size_kb' => 80,
            'status_upload' => 'uploaded',
            'uploaded_at' => now(),
        ]);

        $biayaPemakaian = $usage * (int) $tarif->tarif_per_m3;
        $total = $biayaPemakaian + (int) $tarif->biaya_abodemen;

        $tagihan = Tagihan::create([
            'nomor_tagihan' => 'INV-' . str_replace('-', '', $periode) . '-' . $pelanggan->nomor_id_pelanggan,
            'pelanggan_id' => $pelanggan->id,
            'pembacaan_meter_id' => $reading->id,
            'versi_tarif_id' => $tarif->id,
            'periode' => $periode,
            'pemakaian_m3' => $usage,
            'tarif_per_m3_snapshot' => (int) $tarif->tarif_per_m3,
            'biaya_pemakaian' => $biayaPemakaian,
            'biaya_abodemen' => (int) $tarif->biaya_abodemen,
            'biaya_tambahan' => 0,
            'subsidi' => 0,
            'total_tagihan' => $total,
            'status' => 'belum_bayar',
            'jatuh_tempo' => now()->addDays(10)->toDateString(),
        ]);

        return [$reading, $tagihan, $foto];
    }

    public function test_pimpinan_api_rbac_dashboard_tarif_approval_and_empty_period_report(): void
    {
        $admin = User::where('username', 'admin1')->firstOrFail();
        $bendahara = User::where('username', 'bendahara')->firstOrFail();
        $pimpinan = User::where('username', 'pimpinan')->firstOrFail();
        $cater = User::where('username', 'cater1')->firstOrFail();

        Sanctum::actingAs($admin);
        $this->getJson('/api/v1/pimpinan/dashboard')->assertForbidden();
        $this->getJson('/api/v1/pimpinan/tarif')->assertForbidden();

        Sanctum::actingAs($bendahara);
        $this->getJson('/api/v1/pimpinan/audit')->assertForbidden();

        Sanctum::actingAs($cater);
        $this->getJson('/api/v1/pimpinan/laporan')->assertForbidden();

        $pelanggan = Pelanggan::whereHas('jalur', fn ($q) => $q->where('kode_jalur', '01'))->orderBy('id')->firstOrFail();
        [, $oldBill] = $this->createUnpaidBill($pelanggan, $cater, '2026-12', 10);
        $oldSnapshotTarif = $oldBill->tarif_per_m3_snapshot;

        Sanctum::actingAs($admin);
        \App\Models\AppSetting::setBool(\App\Models\AppSetting::REQUIRE_TARIF_APPROVAL, true);
        $golongan = Golongan::findOrFail($pelanggan->golongan_id);
        $tarifId = $this->postJson('/api/v1/admin/tarif/propose', [
            'golongan_id' => $golongan->id,
            'tarif_per_m3' => 3000,
            'biaya_abodemen' => 5000,
            'berlaku_mulai' => now()->addMonth()->toDateString(),
            'catatan_persetujuan' => 'Penyesuaian listrik pompa.',
        ])->assertCreated()->json('data.id');

        Sanctum::actingAs($pimpinan);
        $this->getJson('/api/v1/pimpinan/dashboard')->assertOk();
        $this->getJson('/api/v1/pimpinan/customer-growth?tahun=' . now()->format('Y'))->assertOk();
        $this->postJson("/api/v1/pimpinan/tarif/{$tarifId}/decide", [
            'aksi' => 'setujui',
            'catatan_persetujuan' => 'Disetujui rapat desa 2026.',
        ])->assertOk();

        // Snapshot tarif tagihan lama tetap terjaga
        $this->assertSame($oldSnapshotTarif, $oldBill->fresh()->tarif_per_m3_snapshot);
        // Laporan periode kosong tidak error
        $this->getJson('/api/v1/pimpinan/laporan?periode=2025-01')
            ->assertOk()
            ->assertJsonPath('data.is_empty_period', true);
    }

    public function test_pimpinan_api_can_approve_setoran_rollback_and_meter_correction(): void
    {
        $cater = User::where('username', 'cater1')->firstOrFail();
        $bendahara = User::where('username', 'bendahara')->firstOrFail();
        $pimpinan = User::where('username', 'pimpinan')->firstOrFail();

        $pelanggan = Pelanggan::whereHas('jalur', fn ($q) => $q->where('kode_jalur', '01'))->orderBy('id')->firstOrFail();
        [$reading, $bill] = $this->createUnpaidBill($pelanggan, $cater, '2026-12', 10);

        // 1. Cater lapor salah catat -> Pimpinan setujui koreksi stan meter
        Sanctum::actingAs($cater);
        $this->postJson("/api/v1/cater/readings/{$reading->id}/report-error", [
            'alasan_koreksi' => 'Angka meter buram, sebenarnya 105.',
            'stan_usulan' => 105,
        ])->assertCreated();

        $koreksiMeter = JejakKoreksi::where('entitas_tipe', 'pembacaan_meter')->latest('id')->firstOrFail();
        Sanctum::actingAs($pimpinan);
        $this->postJson("/api/v1/pimpinan/koreksi/{$koreksiMeter->id}/resolve", [
            'aksi' => 'setujui',
            'stan_kini_baru' => 105,
            'catatan_pimpinan' => 'Disetujui sesuai foto meter.',
        ])->assertOk();

        $this->assertSame(5, $reading->fresh()->pemakaian_m3);

        // 2. Cater bayar -> Bendahara setor -> Bendahara lapor salah setor -> Pimpinan rollback
        Sanctum::actingAs($cater);
        $this->postJson('/api/v1/cater/payments', [
            'client_submission_id' => (string) Str::uuid(),
            'tagihan_id' => $bill->id,
        ])->assertCreated();

        Sanctum::actingAs($bendahara);
        $setoranId = $this->postJson("/api/v1/bendahara/setoran/{$cater->id}/verify", [
            'nominal_fisik' => (int) $bill->fresh()->total_tagihan,
            'catatan' => 'Setor penuh',
        ])->assertOk()->json('data.id');

        $this->postJson("/api/v1/bendahara/setoran/{$setoranId}/report-error", [
            'alasan_koreksi' => 'Salah ketik nominal setoran.',
        ])->assertOk();

        $koreksiSetoran = JejakKoreksi::where('entitas_tipe', 'setoran_cater')->latest('id')->firstOrFail();
        Sanctum::actingAs($pimpinan);
        $this->postJson("/api/v1/pimpinan/koreksi/{$koreksiSetoran->id}/resolve", [
            'aksi' => 'setujui',
            'catatan_pimpinan' => 'Disetujui rollback setoran.',
        ])->assertOk();

        $this->assertSame('dibatalkan', SetoranCater::findOrFail($setoranId)->status);
    }

    public function test_public_portal_privacy_midtrans_sha512_webhook_idempotency(): void
    {
        $cater = User::where('username', 'cater1')->firstOrFail();
        $pelanggan = Pelanggan::whereHas('jalur', fn ($q) => $q->where('kode_jalur', '01'))->orderBy('id')->firstOrFail();
        $nomorId = $pelanggan->nomor_id_pelanggan;
        [, $bill] = $this->createUnpaidBill($pelanggan, $cater, '2026-12', 10);

        // Privacy-by-design di portal publik tanpa login
        $this->get('/cek-tagihan?id=' . $nomorId)
            ->assertOk()
            ->assertDontSee($pelanggan->nama_lengkap);

        // Checkout publik menghasilkan QRIS Dinamis + kode unik 3 digit
        $checkout = $this->postJson("/api/v1/public/bills/{$nomorId}/checkout", [
            'tagihan_id' => $bill->id,
        ])->assertCreated();

        $orderId = $checkout->json('data.order_id');
        $exactAmount = (int) $checkout->json('data.gross_amount');
        $uniqueCode = (int) $checkout->json('data.unique_code');
        $this->assertGreaterThan(0, $uniqueCode);
        $this->assertSame((int) $bill->total_tagihan + $uniqueCode, $exactAmount);
        $this->assertStringContainsString('000201010212', (string) $checkout->json('data.qr_string'));

        $secret = \App\Models\AppSetting::ensureListenerSecret();

        // Secret salah -> 401
        $this->withHeader('X-Listener-Secret', 'wrong-secret')
            ->postJson('/api/v1/webhooks/android-listener', [
                'title' => 'QRIS Masuk',
                'text' => 'Dana masuk Rp ' . number_format($exactAmount, 0, ',', '.'),
            ])->assertUnauthorized();

        // Secret valid -> lunas & masuk_kas + idempoten jika dikirim ulang
        $payload = [
            'package_name' => 'id.dana',
            'title' => 'Dana Masuk QRIS',
            'text' => 'Anda menerima pembayaran QRIS sebesar Rp ' . number_format($exactAmount, 0, ',', '.'),
        ];
        $this->withHeader('X-Listener-Secret', $secret)
            ->postJson('/api/v1/webhooks/android-listener', $payload)
            ->assertOk()
            ->assertJsonPath('matched', true)
            ->assertJsonPath('order_id', $orderId);

        // Pengiriman ulang idempoten -> tidak ada pembayaran ganda
        $this->withHeader('X-Listener-Secret', $secret)
            ->postJson('/api/v1/webhooks/android-listener', $payload)
            ->assertOk()
            ->assertJsonPath('matched', false);

        $this->assertSame('lunas', $bill->fresh()->status);
        $this->assertSame(1, Pembayaran::where('tagihan_id', $bill->id)->count());
        $this->assertSame('masuk_kas', Pembayaran::where('tagihan_id', $bill->id)->firstOrFail()->status_dana);
        $this->assertSame((int) $bill->total_tagihan, (int) Pembayaran::where('tagihan_id', $bill->id)->firstOrFail()->nominal_bayar);
    }

    public function test_admin_api_system_health_and_backup_panel(): void
    {
        $admin = User::where('username', 'admin1')->firstOrFail();
        Sanctum::actingAs($admin);

        $this->getJson('/api/v1/admin/sistem')
            ->assertOk()
            ->assertJsonPath('data.stats.db_status', 'ok');

        $backup = $this->postJson('/api/v1/admin/sistem/backup')->assertOk();
        $filename = $backup->json('data.filename');

        $this->get("/api/v1/admin/sistem/backup/{$filename}/download")->assertOk();
        $this->deleteJson("/api/v1/admin/sistem/backup/{$filename}")->assertOk();
        $this->postJson('/api/v1/admin/sistem/clear-cache')->assertOk();
    }

    public function test_public_portal_supports_whatsapp_lookup_with_privacy_and_multi_meter_picker(): void
    {
        $customers = Pelanggan::whereHas('jalur', fn ($q) => $q->where('kode_jalur', '01'))
            ->orderBy('id')
            ->take(2)
            ->get();
        $first = $customers[0];
        $second = $customers[1];

        // 1. Single match via formatted +62 8... -> langsung buka tagihan tersamarkan tanpa bocorkan nomor WA
        $first->update(['nomor_telepon' => '081234567890']);
        $this->get('/cek-tagihan?id=' . urlencode('+62 812-3456-7890'))
            ->assertOk()
            ->assertSee($first->nomor_id_pelanggan)
            ->assertDontSee($first->nama_lengkap)
            ->assertDontSee('081234567890');

        // 2. Unregistered WA -> tampil pesan & link ke /isi-wa
        $this->get('/cek-tagihan?id=089988776655')
            ->assertOk()
            ->assertSee('belum terdaftar')
            ->assertSee('/isi-wa');

        // 3. Multi-meter sharing same WA -> tampil picker tersamarkan (tidak bocorkan nomor WA di daftar)
        $second->update(['nomor_telepon' => '081234567890']);
        $multiRes = $this->get('/cek-tagihan?id=081234567890')
            ->assertOk()
            ->assertSee('Ditemukan 2 Sambungan Meter')
            ->assertSee($first->nomor_id_pelanggan)
            ->assertSee($second->nomor_id_pelanggan)
            ->assertDontSee($first->nama_lengkap)
            ->assertDontSee($second->nama_lengkap);

        $withoutInputEcho = str_replace('value="081234567890"', '', $multiRes->getContent());
        $this->assertStringNotContainsString('081234567890', $withoutInputEcho);
    }

    public function test_billing_settings_biaya_lain_and_strategic_report_fields(): void
    {
        $admin = User::where('username', 'admin1')->firstOrFail();
        $pimpinan = User::where('username', 'pimpinan')->firstOrFail();

        Sanctum::actingAs($admin);
        // 1. Save jatuh tempo (tgl 10 bulan berikutnya), satuan liter, foto opsional
        $this->putJson('/api/v1/admin/settings', [
            'due_date_day' => 10,
            'due_date_month_offset' => 1,
            'meter_unit' => 'liter',
            'require_meter_photo' => false,
        ])->assertOk()
            ->assertJsonPath('data.due_date_day', 10)
            ->assertJsonPath('data.due_date_month_offset', 1)
            ->assertJsonPath('data.meter_unit', 'liter')
            ->assertJsonPath('data.require_meter_photo', false);

        $this->assertSame('2027-01-10', \App\Models\AppSetting::resolveDueDateForPeriod('2026-12'));

        // 2. Biaya Lain CRUD + efek ke BillingService
        $abodemenId = $this->postJson('/api/v1/admin/biaya-lain', [
            'kode' => 'ABODEMEN_TEST',
            'nama' => 'Biaya Abodemen Global',
            'kategori' => 'abodemen',
            'nominal' => 7500,
            'berlaku_untuk' => 'semua',
            'is_active' => true,
        ])->assertCreated()->json('data.id');

        $this->postJson('/api/v1/admin/biaya-lain', [
            'kode' => 'BIAYA_PEMELIHARAAN',
            'nama' => 'Pemeliharaan Jaringan',
            'kategori' => 'lainnya',
            'nominal' => 2000,
            'berlaku_untuk' => 'semua',
            'is_active' => true,
        ])->assertCreated();

        $gol = \App\Models\Golongan::with('activeTarif')->firstOrFail();
        $calc = app(\App\Services\BillingService::class)->calculateComponents(10, $gol->activeTarif);
        $this->assertSame(7500, $calc['biaya_abodemen']);
        $this->assertSame(2000, $calc['biaya_tambahan']);

        // Nonaktifkan abodemen -> 0
        $this->putJson("/api/v1/admin/biaya-lain/{$abodemenId}", ['is_active' => false])->assertOk();
        $calcOff = app(\App\Services\BillingService::class)->calculateComponents(10, $gol->activeTarif);
        $this->assertSame(0, $calcOff['biaya_abodemen']);

        // 3. Laporan strategis memuat pengampu_label, saldo_mengendap & total_saldo_mengendap
        Sanctum::actingAs($pimpinan);
        $lap = $this->getJson('/api/v1/pimpinan/laporan?periode=2026-12')->assertOk();
        $lap->assertJsonStructure([
            'data' => [
                'rows' => [['pengampu_label', 'saldo_mengendap', 'kolektibilitas_pct']],
                'totals' => ['total_saldo_mengendap'],
            ],
        ]);
    }

    public function test_biaya_lain_multi_golongan_org_profile_dynamic_kop_and_wilayah_proxy(): void
    {
        $admin = User::where('username', 'admin1')->firstOrFail();
        $pimpinan = User::where('username', 'pimpinan')->firstOrFail();
        Sanctum::actingAs($admin);

        // 1. Multi-golongan checkbox pada Biaya Lain
        $golongans = \App\Models\Golongan::with('activeTarif')->orderBy('id')->take(3)->get();
        $this->assertGreaterThanOrEqual(2, $golongans->count());
        $g1 = $golongans[0];
        $g2 = $golongans[1];

        $created = $this->postJson('/api/v1/admin/biaya-lain', [
            'kode' => 'ABODEMEN_MULTI',
            'nama' => 'Abodemen Pilihan',
            'kategori' => 'abodemen',
            'nominal' => 6500,
            'berlaku_untuk' => 'semua',
            'golongan_ids' => [$g1->id],
            'is_active' => true,
        ])->assertCreated();

        $this->assertSame([$g1->id], $created->json('data.golongan_ids'));
        $this->assertFalse($created->json('data.apply_all_golongan'));

        $billing = app(\App\Services\BillingService::class);
        $this->assertSame(6500, $billing->calculateComponents(5, $g1->activeTarif)['biaya_abodemen']);
        // g2 tidak dicentang -> tetap memakai fallback tarif dasar g2
        $this->assertSame((int) $g2->activeTarif->biaya_abodemen, $billing->calculateComponents(5, $g2->activeTarif)['biaya_abodemen']);

        // 2. Org Profile & dynamic kop PDF + logo endpoint
        $this->putJson('/api/v1/admin/org-profile', [
            'org_name' => 'KP-SPAMS Tirta Nusantara',
            'org_address' => 'Jl. Merdeka No. 99',
            'org_province' => 'Jawa Barat',
            'org_province_id' => '32',
            'org_regency' => 'Kabupaten Bandung',
            'org_regency_id' => '3204',
            'org_district' => 'Soreang',
            'org_district_id' => '320401',
            'org_village' => 'Sadu',
            'org_village_id' => '3204010001',
            'org_postal_code' => '40913',
            'org_logo_mode' => 'preset',
            'org_logo_preset' => 'drop-circle.png',
        ])->assertOk()
            ->assertJsonPath('data.org_name', 'KP-SPAMS Tirta Nusantara')
            ->assertJsonPath('data.org_logo_preset', 'drop-circle.png');

        $this->get('/api/v1/media/org-logo')->assertOk();

        // Verifikasi Blade kop-dokumen memuat profil baru
        $kopHtml = view('pdf.partials.kop-dokumen', [
            'docTitle' => 'TES KOP',
            'docSubtitle' => 'Subjudul',
        ])->render();
        $this->assertStringContainsString('KP-SPAMS Tirta Nusantara', $kopHtml);
        $this->assertStringContainsString('Desa Sadu Kecamatan Soreang', $kopHtml);
        $this->assertStringContainsString('40913', $kopHtml);

        // Verifikasi ekspor Excel Pimpinan sukses dengan kop dinamis & logo
        Sanctum::actingAs($pimpinan);
        $this->get('/api/v1/pimpinan/laporan/export/excel?periode=2026-12')->assertOk();

        // 3. Wilayah proxy dengan format emsifa v2 {"data": [...]}, ID bertitik & postal_code
        Sanctum::actingAs($admin);
        \Illuminate\Support\Facades\Storage::disk('local')->delete('wilayah/v2_provinces.json');
        \Illuminate\Support\Facades\Storage::disk('local')->delete('wilayah/v2_regencies/16.json');
        \Illuminate\Support\Facades\Storage::disk('local')->delete('wilayah/v2_villages/16.01.29.json');
        \Illuminate\Support\Facades\Http::fake([
            'www.emsifa.com/api-wilayah-indonesia/v2/provinces.json' => \Illuminate\Support\Facades\Http::response([
                'data' => [
                    ['id' => '16', 'name' => 'Sumatera Selatan'],
                    ['id' => '32', 'name' => 'Jawa Barat'],
                ],
            ], 200),
            'www.emsifa.com/api-wilayah-indonesia/v2/regencies/16.json' => \Illuminate\Support\Facades\Http::response([
                'data' => [
                    ['id' => '16.01', 'name' => 'Kabupaten Ogan Komering Ulu'],
                ],
            ], 200),
            'www.emsifa.com/api-wilayah-indonesia/v2/villages/16.01.29.json' => \Illuminate\Support\Facades\Http::response([
                'data' => [
                    ['id' => '16.01.29.2005', 'name' => 'Tanjung Makmur', 'postal_code' => '32191'],
                ],
            ], 200),
        ]);

        $this->getJson('/api/v1/admin/wilayah/provinces')
            ->assertOk()
            ->assertJsonPath('source', 'remote')
            ->assertJsonCount(2, 'data');

        // Panggilan ke-2 langsung dari cache lokal
        $this->getJson('/api/v1/admin/wilayah/provinces')
            ->assertOk()
            ->assertJsonPath('source', 'cache');

        // ID bertitik & postal_code terjaga
        $this->getJson('/api/v1/admin/wilayah/regencies/16')
            ->assertOk()
            ->assertJsonPath('data.0.id', '16.01');

        $this->getJson('/api/v1/admin/wilayah/villages/16.01.29')
            ->assertOk()
            ->assertJsonPath('data.0.postal_code', '32191');
    }
}
