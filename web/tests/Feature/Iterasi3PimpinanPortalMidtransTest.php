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

    public function test_pimpinan_rbac_dashboard_tarif_approval_and_empty_period_report(): void
    {
        $admin = User::where('username', 'admin1')->firstOrFail();
        $bendahara = User::where('username', 'bendahara')->firstOrFail();
        $pimpinan = User::where('username', 'pimpinan')->firstOrFail();
        $cater = User::where('username', 'cater1')->firstOrFail();

        // Tabel 3.3 Proposal: Admin, Bendahara, Cater ditolak 403 di fitur persetujuan Pimpinan
        $this->actingAs($admin)->get('/pimpinan')->assertForbidden();
        $this->actingAs($admin)->get('/pimpinan/tarif')->assertForbidden();
        $this->actingAs($bendahara)->get('/pimpinan/audit')->assertForbidden();
        $this->actingAs($cater)->get('/pimpinan/laporan')->assertForbidden();

        // Buat 1 tagihan historis sebelum perubahan tarif untuk memastikan snapshot lama tetap terjaga
        $pelanggan = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();
        [, $oldBill] = $this->createUnpaidBill($pelanggan, $cater, '2026-12', 10);
        $oldSnapshotTarif = $oldBill->tarif_per_m3_snapshot;

        // Admin mengajukan versi tarif baru
        $golongan = Golongan::findOrFail($pelanggan->golongan_id);
        $this->actingAs($admin)
            ->post('/admin/tarif/propose', [
                'golongan_id' => $golongan->id,
                'tarif_per_m3' => 3000,
                'biaya_abodemen' => 5000,
                'berlaku_mulai' => now()->addMonth()->toDateString(),
                'catatan_persetujuan' => 'Penyesuaian biaya operasional listrik pompa.',
            ])
            ->assertRedirect();

        $proposed = VersiTarif::where('golongan_id', $golongan->id)
            ->where('status', 'menunggu_persetujuan')
            ->latest('id')
            ->firstOrFail();

        // Pimpinan buka seluruh 4 menu + verifikasi grafik eksekutif & grafik pertumbuhan pelanggan
        $this->actingAs($pimpinan)
            ->get('/pimpinan')
            ->assertOk()
            ->assertDontSee('trendChannelChart')
            ->assertSee('channelMixChart')
            ->assertSee('jalurCollectionChart')
            ->assertSee('waterVolumeChart')
            ->assertSee('arrearsAgingChart')
            ->assertSee('customerGrowthChart');

        // Verifikasi filter tanggal_bergabung di Admin & Bendahara + API grafik penambahan pelanggan Pimpinan
        $pelanggan->update(['tanggal_bergabung' => '2025-05-15']);
        $this->actingAs($admin)
            ->get('/admin/pelanggan?bergabung_dari=2025-05-01&bergabung_sampai=2025-05-31')
            ->assertOk()
            ->assertSee($pelanggan->nomor_id_pelanggan)
            ->assertSee('15 May 2025');

        $this->actingAs($bendahara)
            ->get('/bendahara/pelanggan?bergabung_dari=2025-05-01&bergabung_sampai=2025-05-31')
            ->assertOk()
            ->assertSee($pelanggan->nomor_id_pelanggan);

        $this->actingAs($pimpinan)
            ->getJson('/pimpinan/api/customer-growth?tahun=2025&bulan=5')
            ->assertOk()
            ->assertJsonPath('data.mode', 'single_month')
            ->assertJsonPath('data.total_penambahan', 1);

        $this->actingAs($pimpinan)
            ->getJson('/pimpinan/api/customer-growth?tahun=2025&jalur_id=' . $pelanggan->jalur_id)
            ->assertOk()
            ->assertJsonPath('data.mode', 'yearly')
            ->assertJsonPath('data.total_penambahan', 1);

        // Portal Pelanggan publik tidak lagi menampilkan tombol Login Pengurus
        $this->get('/')->assertOk()->assertDontSee('Login Pengurus');
        $this->get('/cek-tagihan')->assertOk()->assertDontSee('Login Pengurus');
        $this->get('/panduan')->assertOk()->assertDontSee('Login Pengurus');
        $this->get('/kontak')->assertOk()->assertDontSee('Login Pengurus');
        $this->actingAs($pimpinan)->get('/pimpinan/tarif')->assertOk()->assertSee('3.000');
        $this->actingAs($pimpinan)->get('/pimpinan/audit')->assertOk();

        // Laporan Strategis periode berisi data menampilkan grafik campuran volume & realisasi
        $this->actingAs($pimpinan)
            ->get('/pimpinan/laporan?periode=2026-12')
            ->assertOk()
            ->assertSee('strategicJalurMixChart')
            ->assertSee('strategicRealizationChart');

        $this->actingAs($pimpinan)
            ->post('/pimpinan/tarif/' . $proposed->id . '/decide', [
                'aksi' => 'setujui',
                'catatan_persetujuan' => 'Disetujui dalam rapat pengurus KP-SPAMS.',
            ])
            ->assertRedirect()
            ->assertSessionHas('success');

        $this->assertSame('aktif', $proposed->fresh()->status);
        $this->assertSame(1, VersiTarif::where('golongan_id', $golongan->id)->where('status', 'aktif')->count());
        // Riwayat tagihan lama tetap menyimpan snapshot tarif lama!
        $this->assertSame($oldSnapshotTarif, $oldBill->fresh()->tarif_per_m3_snapshot);

        // Tabel 3.3 Proposal: Filter periode kosong di Laporan Strategis Pimpinan tetap 200 OK (tanpa div-by-zero)
        $this->actingAs($pimpinan)
            ->get('/pimpinan/laporan?periode=2024-01')
            ->assertOk()
            ->assertSee('Belum terdapat tagihan terbit');

        // Unduh Laporan Strategis PDF & Excel
        $this->actingAs($pimpinan)
            ->get('/pimpinan/laporan/export/pdf?periode=2026-12')
            ->assertOk()
            ->assertHeader('content-type', 'application/pdf');

        $this->actingAs($pimpinan)
            ->get('/pimpinan/laporan/export/excel?periode=2026-12')
            ->assertOk()
            ->assertHeader('content-type', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
    }

    public function test_pimpinan_can_approve_setoran_rollback_and_meter_correction(): void
    {
        $bendahara = User::where('username', 'bendahara')->firstOrFail();
        $pimpinan = User::where('username', 'pimpinan')->firstOrFail();
        $cater = User::where('username', 'cater1')->firstOrFail();
        $pelanggan = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();

        [$reading, $bill] = $this->createUnpaidBill($pelanggan, $cater, '2026-12', 10);

        // Simulasikan pembayaran tunai cater -> disetor ke bendahara -> bendahara lapor salah input
        $pay = Pembayaran::create([
            'client_submission_id' => (string) Str::uuid(),
            'nomor_bukti' => 'KW-202612-010001-TEST',
            'tagihan_id' => $bill->id,
            'kanal_bayar' => 'tunai_cater',
            'nominal_bayar' => $bill->total_tagihan,
            'tanggal_bayar' => now(),
            'diterima_oleh' => $cater->id,
            'status_dana' => 'diterima_petugas',
            'is_locked' => true,
        ]);
        $bill->update(['status' => 'menunggu_verifikasi_setoran']);

        $this->actingAs($bendahara)
            ->post('/bendahara/setoran/' . $cater->id . '/verify', [
                'nominal_fisik' => $bill->total_tagihan,
                'catatan' => 'Setoran uji rollback',
            ])
            ->assertRedirect();

        $setoran = SetoranCater::latest('id')->firstOrFail();
        $this->assertSame('lunas', $bill->fresh()->status);
        $this->assertSame('masuk_kas', $pay->fresh()->status_dana);

        // Bendahara mengajukan permohonan pembatalan setoran ke Pimpinan
        $this->actingAs($bendahara)
            ->post('/bendahara/setoran/' . $setoran->id . '/report-error', [
                'alasan_koreksi' => 'Salah hitung lembar uang fisik saat verifikasi.',
            ])
            ->assertRedirect()
            ->assertSessionHas('success');

        $koreksiSetoran = JejakKoreksi::where('entitas_tipe', 'setoran_cater')->latest('id')->firstOrFail();

        // Pimpinan menyetujui rollback setoran
        $this->actingAs($pimpinan)
            ->post('/pimpinan/koreksi/' . $koreksiSetoran->id . '/resolve', [
                'aksi' => 'setujui',
                'catatan_pimpinan' => 'Disetujui pembatalan untuk pencatatan ulang yang benar.',
            ])
            ->assertRedirect()
            ->assertSessionHas('success');

        $this->assertSame('dibatalkan', $setoran->fresh()->status);
        $this->assertSame('diterima_petugas', $pay->fresh()->status_dana);
        $this->assertSame('menunggu_verifikasi_setoran', $bill->fresh()->status);
        $this->assertSame('disetujui', $koreksiSetoran->fresh()->status);

        // Pimpinan juga dapat menyetujui koreksi baca meter secara langsung (Bab 3.5.3 Proposal v62)
        $koreksiMeter = JejakKoreksi::create([
            'entitas_tipe' => 'pembacaan_meter',
            'entitas_id' => $reading->id,
            'pemohon_id' => $cater->id,
            'alasan_koreksi' => 'Salah ketik angka akhir meter di lapangan.',
            'nilai_sebelum' => ['stan_kini' => 110],
            'nilai_sesudah' => ['stan_kini_usulan' => 115],
            'status' => 'menunggu',
        ]);

        $this->actingAs($pimpinan)
            ->post('/pimpinan/koreksi/' . $koreksiMeter->id . '/resolve', [
                'aksi' => 'setujui',
                'stan_kini_baru' => 115,
                'catatan_pimpinan' => 'Diverifikasi sesuai bukti foto meter.',
            ])
            ->assertRedirect()
            ->assertSessionHas('success');

        $this->assertSame(115, $reading->fresh()->stan_kini);
        $this->assertSame(15, $bill->fresh()->pemakaian_m3);
    }

    public function test_public_portal_privacy_midtrans_sha512_webhook_idempotency_and_expiry(): void
    {
        $cater = User::where('username', 'cater1')->firstOrFail();
        $bendahara = User::where('username', 'bendahara')->firstOrFail();
        $pelanggan = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();
        $pelanggan->update(['nomor_telepon' => '081234567890']);

        [, $bill1] = $this->createUnpaidBill($pelanggan, $cater, '2026-11', 8);
        [, $bill2] = $this->createUnpaidBill($pelanggan, $cater, '2026-12', 10);

        // 1. Nomor ID tidak ditemukan -> 404 pada API & pesan ramah di Web
        $this->getJson('/api/v1/public/bills/999999')->assertNotFound();
        $this->get('/cek-tagihan?id=999999')->assertOk()->assertSee('tidak ditemukan');

        // 2. Cek tagihan publik tanpa login -> Privacy-by-Design (tanpa nomor telepon, nama tersamarkan, ada photo_url)
        $billsRes = $this->getJson('/api/v1/public/bills/010001')->assertOk();
        $billsRes->assertJsonMissing(['nomor_telepon' => '081234567890']);
        $this->assertStringContainsString('*', (string) $billsRes->json('data.pelanggan.nama_tersamarkan'));
        $this->assertStringContainsString('/api/v1/media/meter-photos/', (string) $billsRes->json('data.tagihan_belum_bayar.0.photo_url'));
        $this->get('/cek-tagihan?id=010001')->assertOk()->assertDontSee('081234567890');

        // 3. Checkout Midtrans Sandbox untuk bill1
        $checkoutRes = $this->postJson('/api/v1/public/bills/010001/checkout', [
            'tagihan_id' => $bill1->id,
        ])->assertCreated();
        $orderId1 = (string) $checkoutRes->json('data.order_id');
        $grossStr1 = number_format((float) $bill1->total_tagihan, 2, '.', '');

        // 4. Webhook dengan signature SHA-512 PALSU -> ditolak 403!
        $this->postJson('/api/v1/webhooks/midtrans', [
            'order_id' => $orderId1,
            'status_code' => '200',
            'gross_amount' => $grossStr1,
            'transaction_status' => 'settlement',
            'payment_type' => 'qris',
            'signature_key' => 'signature_palsu_tidak_sah',
        ])->assertStatus(403);
        $this->assertSame('belum_bayar', $bill1->fresh()->status);

        // 5. Webhook dengan signature SHA-512 VALID -> tagihan otomatis LUNAS & pembayaran masuk_kas!
        /** @var MidtransService $midtrans */
        $midtrans = app(MidtransService::class);
        $validSig1 = $midtrans->computeSignature($orderId1, '200', $grossStr1);

        $this->postJson('/api/v1/webhooks/midtrans', [
            'order_id' => $orderId1,
            'status_code' => '200',
            'gross_amount' => $grossStr1,
            'transaction_status' => 'settlement',
            'fraud_status' => 'accept',
            'payment_type' => 'qris',
            'signature_key' => $validSig1,
        ])->assertOk()->assertJsonPath('idempotent_replay', false);

        $this->assertSame('lunas', $bill1->fresh()->status);
        $this->assertSame(1, Pembayaran::where('tagihan_id', $bill1->id)->where('kanal_bayar', 'midtrans')->count());
        $this->get('/cek-tagihan?id=010001')->assertOk()->assertSee('Dibayar ');

        // 6. Webhook GANDA (idempotency) -> tetap 200 OK tetapi TIDAK membuat pembayaran kedua!
        $this->postJson('/api/v1/webhooks/midtrans', [
            'order_id' => $orderId1,
            'status_code' => '200',
            'gross_amount' => $grossStr1,
            'transaction_status' => 'settlement',
            'fraud_status' => 'accept',
            'payment_type' => 'qris',
            'signature_key' => $validSig1,
        ])->assertOk()->assertJsonPath('idempotent_replay', true);

        $this->assertSame(1, Pembayaran::where('tagihan_id', $bill1->id)->count());

        // 7. Anti double-payment: checkout ulang tagihan yang sudah lunas -> 409 ALREADY_PAID
        $this->postJson('/api/v1/public/bills/010001/checkout', [
            'tagihan_id' => $bill1->id,
        ])->assertStatus(409)->assertJsonPath('code', 'ALREADY_PAID');

        // 8. Transaksi kedaluwarsa (expire) pada bill2 -> transaksi jadi expire, tagihan tetap belum_bayar
        $checkout2 = $this->postJson('/api/v1/public/bills/010001/checkout', [
            'tagihan_id' => $bill2->id,
        ])->assertCreated();
        $orderId2 = (string) $checkout2->json('data.order_id');
        $this->postJson('/api/v1/public/payments/' . $orderId2 . '/simulate-pay', [
            'status' => 'expire',
            'payment_type' => 'bank_transfer',
        ])->assertOk();
        $this->assertSame('expire', TransaksiPaymentGateway::where('order_id', $orderId2)->firstOrFail()->transaction_status);
        $this->assertSame('belum_bayar', $bill2->fresh()->status);

        // 9. Unduh Bukti PDF publik: cocok ID -> PDF, ID lain -> 403
        $this->get('/portal/tagihan/' . $bill1->id . '/bukti-pdf?id=010002')->assertForbidden();
        $this->get('/portal/tagihan/' . $bill1->id . '/bukti-pdf?id=010001')
            ->assertOk()
            ->assertHeader('content-type', 'application/pdf');

        // 10. Panel Rekonsiliasi Midtrans Bendahara menampilkan transaksi settlement & expire
        $this->actingAs($bendahara)
            ->get('/bendahara/midtrans')
            ->assertOk()
            ->assertSee($orderId1)
            ->assertSee('Signature Valid');
    }

    public function test_admin_system_health_and_backup_panel(): void
    {
        $admin = User::where('username', 'admin1')->firstOrFail();
        $bendahara = User::where('username', 'bendahara')->firstOrFail();

        $this->actingAs($bendahara)->get('/admin/sistem')->assertForbidden();
        $this->actingAs($admin)->get('/admin/sistem')->assertOk()->assertSee('Laravel');

        $this->actingAs($admin)
            ->post('/admin/sistem/backup')
            ->assertRedirect()
            ->assertSessionHas('success');

        // Temukan arsip backup terbaru di storage/app/backups lalu unduh & bersihkan
        $files = glob(storage_path('app/backups/*.*')) ?: [];
        $this->assertNotEmpty($files);
        $latest = basename(end($files));

        $this->actingAs($admin)
            ->get('/admin/sistem/backup/' . $latest . '/download')
            ->assertOk();

        $this->actingAs($admin)
            ->delete('/admin/sistem/backup/' . $latest)
            ->assertRedirect()
            ->assertSessionHas('success');
    }
}
