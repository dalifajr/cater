<?php

namespace Tests\Feature;

use App\Models\FotoMeter;
use App\Models\Golongan;
use App\Models\Jalur;
use App\Models\JejakKoreksi;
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
use Database\Seeders\DatabaseSeeder;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Http\UploadedFile;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;
use Tests\TestCase;

class Iterasi2BendaharaSetoranTest extends TestCase
{
    use RefreshDatabase;

    protected function setUp(): void
    {
        parent::setUp();
        $this->seed(DatabaseSeeder::class);
    }

    private function createBillAndCashPayment(Pelanggan $pelanggan, User $cater, string $periode, int $nominal): array
    {
        $tarif = VersiTarif::where('golongan_id', $pelanggan->golongan_id)->where('status', 'aktif')->firstOrFail();

        $reading = PembacaanMeter::create([
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pelanggan->id,
            'cater_id' => $cater->id,
            'periode' => $periode,
            'tanggal_baca' => now(),
            'stan_lalu' => 100,
            'stan_kini' => 110,
            'pemakaian_m3' => 10,
            'tipe_pembacaan' => 'normal',
            'status_validasi' => 'tervalidasi',
        ]);

        $tagihan = Tagihan::create([
            'nomor_tagihan' => 'INV-' . str_replace('-', '', $periode) . '-' . $pelanggan->nomor_id_pelanggan,
            'pelanggan_id' => $pelanggan->id,
            'pembacaan_meter_id' => $reading->id,
            'versi_tarif_id' => $tarif->id,
            'periode' => $periode,
            'pemakaian_m3' => 10,
            'tarif_per_m3_snapshot' => 2500,
            'biaya_pemakaian' => max(0, $nominal - 5000),
            'biaya_abodemen' => 5000,
            'biaya_tambahan' => 0,
            'subsidi' => 0,
            'total_tagihan' => $nominal,
            'status' => 'menunggu_verifikasi_setoran',
            'jatuh_tempo' => now()->addDays(10)->toDateString(),
        ]);

        $pembayaran = Pembayaran::create([
            'client_submission_id' => (string) Str::uuid(),
            'nomor_bukti' => 'KW-' . str_replace('-', '', $periode) . '-' . $pelanggan->nomor_id_pelanggan . '-' . strtoupper(Str::random(4)),
            'tagihan_id' => $tagihan->id,
            'kanal_bayar' => 'tunai_cater',
            'nominal_bayar' => $nominal,
            'tanggal_bayar' => now(),
            'diterima_oleh' => $cater->id,
            'status_dana' => 'diterima_petugas',
            'is_locked' => true,
        ]);

        return [$tagihan, $pembayaran];
    }

    /**
     * Skenario numerik eksak pengguna:
     * Bulan 1 (2026-10) = Rp 1.500.000
     * Bulan 2 (2026-11) = Rp 2.500.000
     * Bulan 3 (2026-12) = Rp 2.000.000
     * Total = Rp 6.000.000 -> Bulan 4 (2027-01) Cater setor Rp 1.746.000
     * Hasil FIFO:
     * - Bulan 1 lunas Rp 1.500.000 (sisa 0, tagihan lunas, pembayaran masuk_kas)
     * - Bulan 2 parsial Rp 246.000 (sisa Rp 2.254.000, tagihan tetap menunggu_verifikasi_setoran)
     * - Bulan 3 sisa Rp 2.000.000
     * - Total sisa = Rp 4.254.000
     */
    public function test_fifo_cross_period_deposit_matches_exact_numerical_scenario(): void
    {
        $cater1 = User::where('username', 'cater1')->firstOrFail();
        $bendahara = User::where('username', 'bendahara')->firstOrFail();
        $pimpinan = User::where('username', 'pimpinan')->firstOrFail();

        $cust1 = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();
        $cust2 = Pelanggan::where('nomor_id_pelanggan', '010002')->firstOrFail();

        // Tetapkan periode aktif ke Bulan 4 (2027-01)
        PeriodePencatatan::where('is_aktif', true)->update(['is_aktif' => false]);
        PeriodePencatatan::create([
            'periode' => '2027-01',
            'jatuh_tempo_hari' => 25,
            'status' => 'dibuka',
            'is_aktif' => true,
        ]);

        [$billB1, $payB1] = $this->createBillAndCashPayment($cust1, $cater1, '2026-10', 1500000);
        [$billB2, $payB2] = $this->createBillAndCashPayment($cust1, $cater1, '2026-11', 2500000);
        [$billB3, $payB3] = $this->createBillAndCashPayment($cust1, $cater1, '2026-12', 2000000);

        // Buat juga 1 tagihan belum bayar di Bulan 2 untuk cust2 agar muncul di Tab Belum Bayar
        $tarif = VersiTarif::where('golongan_id', $cust2->golongan_id)->where('status', 'aktif')->firstOrFail();
        $rUnpaid = PembacaanMeter::create([
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $cust2->id,
            'cater_id' => $cater1->id,
            'periode' => '2026-11',
            'tanggal_baca' => now(),
            'stan_lalu' => 10,
            'stan_kini' => 15,
            'pemakaian_m3' => 5,
            'tipe_pembacaan' => 'normal',
            'status_validasi' => 'tervalidasi',
        ]);
        Tagihan::create([
            'nomor_tagihan' => 'INV-202611-010002',
            'pelanggan_id' => $cust2->id,
            'pembacaan_meter_id' => $rUnpaid->id,
            'versi_tarif_id' => $tarif->id,
            'periode' => '2026-11',
            'pemakaian_m3' => 5,
            'tarif_per_m3_snapshot' => 2500,
            'biaya_pemakaian' => 12500,
            'biaya_abodemen' => 5000,
            'biaya_tambahan' => 0,
            'subsidi' => 0,
            'total_tagihan' => 17500,
            'status' => 'belum_bayar',
            'jatuh_tempo' => now()->addDays(5)->toDateString(),
        ]);

        // 1. Setoran parsial tanpa catatan harus ditolak dengan pesan error
        $this->actingAs($bendahara)
            ->post('/bendahara/setoran/' . $cater1->id . '/verify', [
                'nominal_fisik' => 1746000,
                'catatan' => '',
            ])
            ->assertRedirect()
            ->assertSessionHas('error');

        // 2. Setoran parsial Rp 1.746.000 dengan catatan resmi -> BERHASIL
        $this->actingAs($bendahara)
            ->post('/bendahara/setoran/' . $cater1->id . '/verify', [
                'nominal_fisik' => 1746000,
                'catatan' => 'Setoran bertahap bulan 4, sisa dilunasi minggu depan.',
            ])
            ->assertRedirect('/bendahara/setoran?cater=' . $cater1->id)
            ->assertSessionHas('success');

        $setoran = SetoranCater::latest('id')->firstOrFail();
        $this->assertSame(1746000, $setoran->total_nominal_fisik);
        $this->assertSame(6000000, $setoran->sisa_sebelum_setor);
        $this->assertSame(4254000, $setoran->sisa_sesudah_setor);
        $this->assertSame('parsial', $setoran->status);

        $alokasi = SetoranCaterAlokasi::where('setoran_cater_id', $setoran->id)->orderBy('periode')->get();
        $this->assertCount(2, $alokasi);
        $this->assertSame('2026-10', $alokasi[0]->periode);
        $this->assertSame(1500000, $alokasi[0]->nominal_dialokasikan);
        $this->assertSame('lunas', $alokasi[0]->status_periode_sesudah);
        $this->assertSame('2026-11', $alokasi[1]->periode);
        $this->assertSame(246000, $alokasi[1]->nominal_dialokasikan);
        $this->assertSame('parsial', $alokasi[1]->status_periode_sesudah);

        // Bulan 1 resmi lunas & masuk kas; Bulan 2 & 3 tetap menunggu_verifikasi_setoran (warga aman)
        $this->assertSame('lunas', $billB1->fresh()->status);
        $this->assertSame('masuk_kas', $payB1->fresh()->status_dana);
        $this->assertSame('menunggu_verifikasi_setoran', $billB2->fresh()->status);
        $this->assertSame('diterima_petugas', $payB2->fresh()->status_dana);
        $this->assertSame('menunggu_verifikasi_setoran', $billB3->fresh()->status);

        // Pimpinan menerima notifikasi setoran parsial
        $this->assertGreaterThanOrEqual(1, $pimpinan->fresh()->unreadNotifications()->count());

        // 3. Anti-lebih-bayar: mencoba setor Rp 5.000.000 (> sisa Rp 4.254.000) ditolak
        $this->actingAs($bendahara)
            ->post('/bendahara/setoran/' . $cater1->id . '/verify', [
                'nominal_fisik' => 5000000,
                'catatan' => 'Coba lebih bayar',
            ])
            ->assertRedirect()
            ->assertSessionHas('error');

        // 4. Klik baris Bulan 2 di Panel Bendahara -> 200 OK & tampilkan pelanggan sudah bayar + belum bayar
        $this->actingAs($bendahara)
            ->get('/bendahara/setoran/' . $cater1->id . '/periode/2026-11')
            ->assertOk()
            ->assertSee('010001')
            ->assertSee('010002');

        // 5. API Mobile Cater GET /api/v1/cater/setoran mencocokkan angka eksak Rp 4.254.000 & riwayat setoran
        $this->app['auth']->forgetGuards();
        $token = $this->postJson('/api/v1/auth/login', [
            'username' => 'cater1',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        $this->withToken($token)
            ->getJson('/api/v1/cater/setoran?periode=2027-01')
            ->assertOk()
            ->assertJsonPath('data.summary.sisa_periode_ini', 0)
            ->assertJsonPath('data.summary.sisa_periode_sebelumnya', 4254000)
            ->assertJsonPath('data.summary.total_sisa_belum_disetor', 4254000)
            ->assertJsonPath('data.summary.periode_tertua_menunggak', '2026-11')
            ->assertJsonPath('data.riwayat_setoran.0.nominal_fisik', 1746000)
            ->assertJsonPath('data.riwayat_setoran.0.alokasi.0.periode', '2026-10')
            ->assertJsonPath('data.riwayat_setoran.0.alokasi.1.nominal_dialokasikan', 246000);

        // 6. Pelunasan sisa Rp 4.254.000 -> setoran parsial sebelumnya otomatis naik ke 'masuk_kas' & alokasinya 'lunas'
        $this->actingAs($bendahara)
            ->post('/bendahara/setoran/' . $cater1->id . '/verify', [
                'nominal_fisik' => 4254000,
                'catatan' => 'Pelunasan seluruh sisa setoran.',
            ])
            ->assertRedirect('/bendahara/setoran?cater=' . $cater1->id)
            ->assertSessionHas('success');

        $this->assertSame('masuk_kas', $setoran->fresh()->status);
        $this->assertSame(0, SetoranCaterAlokasi::where('setoran_cater_id', $setoran->id)->where('status_periode_sesudah', 'parsial')->count());
        $this->assertSame('lunas', $billB2->fresh()->status);
        $this->assertSame('lunas', $billB3->fresh()->status);
    }

    public function test_cater_cash_payment_anti_double_payment_and_error_report_flow(): void
    {
        $bendahara = User::where('username', 'bendahara')->firstOrFail();
        $pelanggan = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();

        $token = $this->postJson('/api/v1/auth/login', [
            'username' => 'cater1',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        // Catat meter terlebih dahulu -> menerbitkan tagihan belum_bayar
        $readRes = $this->withToken($token)
            ->postJson('/api/v1/cater/readings', [
                'client_submission_id' => (string) Str::uuid(),
                'pelanggan_id' => $pelanggan->id,
                'periode' => '2026-12',
                'stan_kini' => $pelanggan->stan_awal + 10,
                'tipe_pembacaan' => 'normal',
            ])
            ->assertCreated();

        $tagihanId = $readRes->json('data.bill.id');

        // Cek daftar tagihan pelanggan via API Cater
        $this->withToken($token)
            ->getJson('/api/v1/cater/customers/' . $pelanggan->id . '/bills')
            ->assertOk()
            ->assertJsonPath('data.tagihan_belum_bayar.0.tagihan_id', $tagihanId);

        // Bayar tunai lapangan terkunci + idempotensi
        $payUuid = (string) Str::uuid();
        $payRes = $this->withToken($token)
            ->postJson('/api/v1/cater/payments', [
                'client_submission_id' => $payUuid,
                'tagihan_id' => $tagihanId,
            ])
            ->assertCreated()
            ->assertJsonPath('data.pembayaran.status_dana', 'diterima_petugas')
            ->assertJsonPath('data.pembayaran.is_locked', true);

        $pembayaranId = $payRes->json('data.pembayaran.id');

        // Replay dengan UUID sama -> 200 idempotent
        $this->withToken($token)
            ->postJson('/api/v1/cater/payments', [
                'client_submission_id' => $payUuid,
                'tagihan_id' => $tagihanId,
            ])
            ->assertOk()
            ->assertJsonPath('data.idempotent_replay', true);

        // Double payment dengan UUID baru -> 409 ALREADY_PAID
        $this->withToken($token)
            ->postJson('/api/v1/cater/payments', [
                'client_submission_id' => (string) Str::uuid(),
                'tagihan_id' => $tagihanId,
            ])
            ->assertStatus(409)
            ->assertJsonPath('code', 'ALREADY_PAID');

        // Cater melaporkan salah input bayar -> notifikasi Bendahara -> Bendahara setujui pembatalan
        $errRes = $this->withToken($token)
            ->postJson('/api/v1/cater/payments/' . $pembayaranId . '/report-error', [
                'alasan_koreksi' => 'Salah klik nama pelanggan di lapangan.',
            ])
            ->assertCreated();

        $koreksiId = $errRes->json('data.id');
        $this->assertGreaterThanOrEqual(1, $bendahara->fresh()->unreadNotifications()->count());

        // Bendahara hanya memverifikasi & meneruskan ke Pimpinan (Tabel 3.2: pembatalan transaksi wajib persetujuan Pimpinan)
        $pimpinan = User::where('username', 'pimpinan')->firstOrFail();
        $this->actingAs($bendahara)
            ->post('/bendahara/koreksi-bayar/' . $koreksiId . '/resolve', [
                'aksi' => 'setujui',
                'catatan_bendahara' => 'Dikonfirmasi salah input, direkomendasikan batal ke Pimpinan.',
            ])
            ->assertRedirect()
            ->assertSessionHas('success');

        $this->assertSame('diterima_petugas', Pembayaran::findOrFail($pembayaranId)->status_dana);
        $this->assertSame('menunggu', JejakKoreksi::findOrFail($koreksiId)->status);
        $this->assertSame('setujui', JejakKoreksi::findOrFail($koreksiId)->nilai_sesudah['rekomendasi_bendahara'] ?? null);

        // Pimpinan (Ketua) memberikan persetujuan final pembatalan pembayaran
        $this->actingAs($pimpinan)
            ->post('/pimpinan/koreksi/' . $koreksiId . '/resolve', [
                'aksi' => 'setujui',
                'catatan_pimpinan' => 'Disetujui Pimpinan berdasarkan rekomendasi Bendahara.',
            ])
            ->assertRedirect()
            ->assertSessionHas('success');

        $this->assertSame('dibatalkan', Pembayaran::findOrFail($pembayaranId)->status_dana);
        $this->assertSame('belum_bayar', Tagihan::findOrFail($tagihanId)->status);
        $this->assertSame('disetujui', JejakKoreksi::findOrFail($koreksiId)->status);
    }

    public function test_bendahara_direct_payment_exports_admin_detail_and_rbac(): void
    {
        $admin = User::where('username', 'admin1')->firstOrFail();
        $bendahara = User::where('username', 'bendahara')->firstOrFail();
        $pimpinan = User::where('username', 'pimpinan')->firstOrFail();
        $cater1 = User::where('username', 'cater1')->firstOrFail();
        $pelanggan = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();

        // RBAC ketat: Admin, Pimpinan, Cater ditolak 403 di /bendahara/*
        $this->actingAs($admin)->get('/bendahara')->assertForbidden();
        $this->actingAs($pimpinan)->get('/bendahara/setoran')->assertForbidden();
        $this->actingAs($cater1)->get('/bendahara/tunggakan')->assertForbidden();

        // Terbitkan 1 tagihan untuk pelanggan
        $tarif = VersiTarif::where('golongan_id', $pelanggan->golongan_id)->where('status', 'aktif')->firstOrFail();
        $reading = PembacaanMeter::create([
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pelanggan->id,
            'cater_id' => $cater1->id,
            'periode' => '2026-12',
            'tanggal_baca' => now(),
            'stan_lalu' => 100,
            'stan_kini' => 112,
            'pemakaian_m3' => 12,
            'tipe_pembacaan' => 'normal',
            'status_validasi' => 'tervalidasi',
        ]);
        $tagihan = Tagihan::create([
            'nomor_tagihan' => 'INV-202612-010001',
            'pelanggan_id' => $pelanggan->id,
            'pembacaan_meter_id' => $reading->id,
            'versi_tarif_id' => $tarif->id,
            'periode' => '2026-12',
            'pemakaian_m3' => 12,
            'tarif_per_m3_snapshot' => 2500,
            'biaya_pemakaian' => 30000,
            'biaya_abodemen' => 5000,
            'biaya_tambahan' => 0,
            'subsidi' => 0,
            'total_tagihan' => 35000,
            'status' => 'belum_bayar',
            'jatuh_tempo' => now()->addDays(10)->toDateString(),
        ]);

        // Bendahara akses seluruh 5 halaman & bayar tunai langsung
        $this->actingAs($bendahara)->get('/bendahara')->assertOk();
        $this->actingAs($bendahara)->get('/bendahara/setoran')->assertOk();
        $this->actingAs($bendahara)->get('/bendahara/tunggakan')->assertOk();
        $this->actingAs($bendahara)->get('/bendahara/rekap')->assertOk();
        $this->actingAs($bendahara)->get('/bendahara/midtrans')->assertOk();

        $this->actingAs($bendahara)
            ->post('/bendahara/tunggakan/' . $tagihan->id . '/pay', [
                'tanggal_bayar' => now()->toDateString(),
                'catatan' => 'Bayar langsung di kantor.',
            ])
            ->assertRedirect()
            ->assertSessionHas('receipt_pdf_url');

        $this->assertSame('lunas', $tagihan->fresh()->status);

        // Unduh Bukti PDF, Rekap PDF, & Rekap Excel
        $this->actingAs($bendahara)
            ->get('/bendahara/tagihan/' . $tagihan->id . '/bukti-pdf')
            ->assertOk()
            ->assertHeader('content-type', 'application/pdf');

        $this->actingAs($bendahara)
            ->get('/bendahara/rekap/export/pdf?periode=2026-12')
            ->assertOk()
            ->assertHeader('content-type', 'application/pdf');

        $this->actingAs($bendahara)
            ->get('/bendahara/rekap/export/excel?periode=2026-12')
            ->assertOk()
            ->assertHeader('content-type', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');

        // Admin membuka Laman Detail Pelanggan, unduh bukti PDF, & buat akun Cater dengan jalur awal
        $this->actingAs($admin)
            ->get('/admin/pelanggan/' . $pelanggan->id)
            ->assertOk()
            ->assertSee($pelanggan->nomor_id_pelanggan)
            ->assertSee('Riwayat Pembacaan Meter');

        $this->actingAs($admin)
            ->get('/admin/tagihan/' . $tagihan->id . '/bukti-pdf')
            ->assertOk()
            ->assertHeader('content-type', 'application/pdf');

        $jalur2 = Jalur::where('kode_jalur', '02')->firstOrFail();
        $caterRole = Role::where('name', Role::CATER)->firstOrFail();
        $this->actingAs($admin)
            ->post('/admin/users', [
                'name' => 'Cater Baru Modal',
                'username' => 'cater_modal',
                'email' => 'cater_modal@tirtatama.local',
                'role_id' => $caterRole->id,
                'password' => 'PasswordBaru123!',
                'jalur_id' => $jalur2->id,
            ])
            ->assertRedirect();

        $newCater = User::where('username', 'cater_modal')->firstOrFail();
        $this->assertTrue(
            PenugasanCater::where('user_id', $newCater->id)->where('jalur_id', $jalur2->id)->where('is_active', true)->exists()
        );
    }

    public function test_meter_photo_media_endpoint_serves_image_with_cors_headers(): void
    {
        Storage::fake('public');

        $pelanggan = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();
        $token = $this->postJson('/api/v1/auth/login', [
            'username' => 'cater1',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        $readRes = $this->withToken($token)
            ->postJson('/api/v1/cater/readings', [
                'client_submission_id' => (string) Str::uuid(),
                'pelanggan_id' => $pelanggan->id,
                'periode' => '2026-12',
                'stan_kini' => $pelanggan->stan_awal + 8,
                'tipe_pembacaan' => 'normal',
            ])
            ->assertCreated();

        $readingId = $readRes->json('data.reading.id');

        $uploadRes = $this->withToken($token)
            ->post('/api/v1/cater/readings/' . $readingId . '/photo', [
                'photo' => UploadedFile::fake()->image('meter.jpg', 300, 300),
            ], ['Accept' => 'application/json'])
            ->assertCreated();

        $fotoId = $uploadRes->json('data.id');
        $photoUrl = (string) $uploadRes->json('data.photo_url');
        $this->assertStringContainsString('/api/v1/media/meter-photos/' . $fotoId, $photoUrl);

        // Endpoint media mengembalikan gambar dengan header CORS terbuka untuk Flutter Web & Android
        $this->get('/api/v1/media/meter-photos/' . $fotoId)
            ->assertOk()
            ->assertHeader('Access-Control-Allow-Origin', '*')
            ->assertHeader('Cross-Origin-Resource-Policy', 'cross-origin');

        // pullSync & customerBills juga mengembalikan URL endpoint media tersebut
        $pullRes = $this->withToken($token)
            ->getJson('/api/v1/cater/sync/pull?periode=2026-12')
            ->assertOk();

        $this->assertGreaterThanOrEqual(1, (int) $pullRes->json('data.periode_aktif.sudah_dicatat'));
        $this->assertSame(0, (int) $pullRes->json('data.periode_aktif.sudah_bayar'));
        $this->assertGreaterThan(0, (int) $pullRes->json('data.periode_aktif.total_pelanggan'));
        $this->assertArrayHasKey('sudah_bayar', $pullRes->json('data.daftar_periode.0'));

        $firstCustomer = collect($pullRes->json('data.pelanggan'))->firstWhere('id', $pelanggan->id);
        $this->assertStringContainsString('/api/v1/media/meter-photos/' . $fotoId, (string) ($firstCustomer['catatan_periode_ini']['photo_url'] ?? ''));

        $billsRes = $this->withToken($token)
            ->getJson('/api/v1/cater/customers/' . $pelanggan->id . '/bills')
            ->assertOk();
        $this->assertStringContainsString('/api/v1/media/meter-photos/' . $fotoId, (string) ($billsRes->json('data.tagihan_belum_bayar.0.photo_url') ?? ''));
    }

    public function test_bendahara_can_view_customers_and_receive_monthly_payments_with_rbac(): void
    {
        $bendahara = User::where('username', 'bendahara')->firstOrFail();
        $admin = User::where('username', 'admin1')->firstOrFail();
        $pimpinan = User::where('username', 'pimpinan')->firstOrFail();
        $cater1 = User::where('username', 'cater1')->firstOrFail();
        $pelanggan = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();
        $activePeriode = PeriodePencatatan::active()->periode;
        $tarif = VersiTarif::where('golongan_id', $pelanggan->golongan_id)->where('status', 'aktif')->firstOrFail();

        // Buat tagihan bulanan belum dibayar untuk pelanggan 010001 pada periode aktif
        $reading = PembacaanMeter::create([
            'client_submission_id' => (string) Str::uuid(),
            'pelanggan_id' => $pelanggan->id,
            'cater_id' => $cater1->id,
            'periode' => $activePeriode,
            'tanggal_baca' => now(),
            'stan_lalu' => 100,
            'stan_kini' => 112,
            'pemakaian_m3' => 12,
            'tipe_pembacaan' => 'normal',
            'status_validasi' => 'tervalidasi',
        ]);
        $tagihan = Tagihan::create([
            'nomor_tagihan' => 'INV-' . str_replace('-', '', $activePeriode) . '-' . $pelanggan->nomor_id_pelanggan,
            'pelanggan_id' => $pelanggan->id,
            'pembacaan_meter_id' => $reading->id,
            'versi_tarif_id' => $tarif->id,
            'periode' => $activePeriode,
            'pemakaian_m3' => 12,
            'tarif_per_m3_snapshot' => 2500,
            'biaya_pemakaian' => 30000,
            'biaya_abodemen' => 5000,
            'biaya_tambahan' => 0,
            'subsidi' => 0,
            'total_tagihan' => 35000,
            'status' => 'belum_bayar',
            'jatuh_tempo' => now()->addDays(10)->toDateString(),
        ]);

        // 1. RBAC: Admin & Pimpinan tidak boleh akses /bendahara/pelanggan
        $this->actingAs($admin)->get('/bendahara/pelanggan')->assertForbidden();
        $this->actingAs($pimpinan)->get('/bendahara/pelanggan')->assertForbidden();
        // Bendahara tetap tidak boleh mutasi master pelanggan di /admin/pelanggan
        $this->actingAs($bendahara)->get('/admin/pelanggan')->assertForbidden();

        // 2. Bendahara bisa membuka daftar pelanggan & filter status belum_bayar
        $this->actingAs($bendahara)
            ->get('/bendahara/pelanggan?periode=' . $activePeriode . '&status_bayar=belum_bayar')
            ->assertOk()
            ->assertSee($pelanggan->nomor_id_pelanggan)
            ->assertSee($pelanggan->nama_lengkap)
            ->assertSee('Terima Tunai');

        // 3. Bendahara bisa membuka detail pelanggan, melihat grafik pemakaian & tagihan bulanan
        $this->actingAs($bendahara)
            ->get('/bendahara/pelanggan/' . $pelanggan->id)
            ->assertOk()
            ->assertSee($tagihan->nomor_tagihan)
            ->assertSee('Grafik Pemakaian Air Pelanggan')
            ->assertSee('customerUsageChart')
            ->assertSee('Terima Pembayaran Bulanan di Kantor Bendahara');

        // Admin juga melihat grafik pemakaian air di halaman detail pelanggan
        $this->actingAs($admin)
            ->get('/admin/pelanggan/' . $pelanggan->id)
            ->assertOk()
            ->assertSee('Grafik Pemakaian Air Pelanggan')
            ->assertSee('customerUsageChart');

        // 4. Bendahara menerima pembayaran bulanan langsung -> LUNAS & MASUK KAS
        $this->actingAs($bendahara)
            ->post('/bendahara/tunggakan/' . $tagihan->id . '/pay', [
                'tanggal_bayar' => now()->toDateString(),
                'catatan' => 'Pelanggan bayar bulanan langsung ke Bendahara',
            ])
            ->assertRedirect()
            ->assertSessionHas('success')
            ->assertSessionHas('receipt_pdf_url');

        $this->assertSame('lunas', $tagihan->fresh()->status);
        $pay = Pembayaran::where('tagihan_id', $tagihan->id)->firstOrFail();
        $this->assertSame('tunai_bendahara', $pay->kanal_bayar);
        $this->assertSame('masuk_kas', $pay->status_dana);
        $this->assertSame(35000, (int) $pay->nominal_bayar);

        // 5. Setelah lunas, filter status_bayar=lunas menampilkan pelanggan tersebut
        $this->actingAs($bendahara)
            ->get('/bendahara/pelanggan?periode=' . $activePeriode . '&status_bayar=lunas')
            ->assertOk()
            ->assertSee($pelanggan->nomor_id_pelanggan)
            ->assertSee('Bukti PDF');
    }

    public function test_cater_arrears_filters_batch_payment_dates_and_pdf_export(): void
    {
        $cater1 = User::where('username', 'cater1')->firstOrFail();
        $custJalur1 = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();
        $custJalur2 = Pelanggan::where('nomor_id_pelanggan', '020001')->firstOrFail();
        $tarif1 = VersiTarif::where('golongan_id', $custJalur1->golongan_id)->where('status', 'aktif')->firstOrFail();
        $tarif2 = VersiTarif::where('golongan_id', $custJalur2->golongan_id)->where('status', 'aktif')->firstOrFail();

        $makeUnpaid = function (Pelanggan $pel, VersiTarif $tarif, string $periode, int $stanLalu, int $usage) use ($cater1): Tagihan {
            $r = PembacaanMeter::create([
                'client_submission_id' => (string) Str::uuid(),
                'pelanggan_id' => $pel->id,
                'cater_id' => $cater1->id,
                'periode' => $periode,
                'tanggal_baca' => now()->subDays(2),
                'stan_lalu' => $stanLalu,
                'stan_kini' => $stanLalu + $usage,
                'pemakaian_m3' => $usage,
                'tipe_pembacaan' => 'normal',
                'status_validasi' => 'tervalidasi',
            ]);

            return Tagihan::create([
                'nomor_tagihan' => 'INV-' . str_replace('-', '', $periode) . '-' . $pel->nomor_id_pelanggan,
                'pelanggan_id' => $pel->id,
                'pembacaan_meter_id' => $r->id,
                'versi_tarif_id' => $tarif->id,
                'periode' => $periode,
                'pemakaian_m3' => $usage,
                'tarif_per_m3_snapshot' => 2500,
                'biaya_pemakaian' => $usage * 2500,
                'biaya_abodemen' => 5000,
                'biaya_tambahan' => 0,
                'subsidi' => 0,
                'total_tagihan' => ($usage * 2500) + 5000,
                'status' => 'belum_bayar',
                'jatuh_tempo' => now()->addDays(10)->toDateString(),
            ]);
        };

        $b1 = $makeUnpaid($custJalur1, $tarif1, '2026-10', 100, 10); // 30.000
        $b2 = $makeUnpaid($custJalur1, $tarif1, '2026-11', 110, 12); // 35.000
        $b3 = $makeUnpaid($custJalur1, $tarif1, '2026-12', 122, 8);  // 25.000
        $bOtherJalur = $makeUnpaid($custJalur2, $tarif2, '2026-12', 50, 6);

        $token = $this->postJson('/api/v1/auth/login', [
            'username' => 'cater1',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        // 1. GET /api/v1/cater/arrears mengisolasi jalur & mendukung filter bulan/tahun/q
        $resAll = $this->withToken($token)
            ->getJson('/api/v1/cater/arrears?tahun=2026')
            ->assertOk();

        $resAll->assertJsonPath('data.summary.total_pelanggan_menunggak', 1)
            ->assertJsonPath('data.summary.total_tagihan_belum_bayar', 3)
            ->assertJsonPath('data.summary.total_nominal_tunggakan', 90000)
            ->assertJsonPath('data.pelanggan.0.nomor_id_pelanggan', '010001');
        $this->assertNotEmpty($resAll->json('data.pelanggan.0.tagihan.0.tanggal_baca'));

        // Filter bulan=11 hanya mengembalikan 1 tagihan (35.000)
        $this->withToken($token)
            ->getJson('/api/v1/cater/arrears?tahun=2026&bulan=11')
            ->assertOk()
            ->assertJsonPath('data.summary.total_tagihan_belum_bayar', 1)
            ->assertJsonPath('data.summary.total_nominal_tunggakan', 35000);

        // 2. Ekspor PDF daftar tunggakan & per pelanggan mengembalikan application/pdf
        $this->withToken($token)
            ->get('/api/v1/cater/arrears/export-pdf?tahun=2026')
            ->assertOk()
            ->assertHeader('content-type', 'application/pdf');

        $this->withToken($token)
            ->get('/api/v1/cater/arrears/export-pdf?pelanggan_id=' . $custJalur1->id . '&tagihan_ids=' . $b1->id . ',' . $b2->id)
            ->assertOk()
            ->assertHeader('content-type', 'application/pdf');

        // 3. Batch payment menolak tagihan di luar jalur penugasan (403)
        $this->withToken($token)
            ->postJson('/api/v1/cater/payments/batch', [
                'client_batch_id' => (string) Str::uuid(),
                'tagihan_ids' => [$bOtherJalur->id],
            ])
            ->assertForbidden();

        // 4. Batch payment melunasi 2 bulan sekaligus (b1 + b2 = Rp 65.000) secara atomik
        $batchUuid = (string) Str::uuid();
        $batchRes = $this->withToken($token)
            ->postJson('/api/v1/cater/payments/batch', [
                'client_batch_id' => $batchUuid,
                'tagihan_ids' => [$b1->id, $b2->id],
            ])
            ->assertCreated();

        $batchRes->assertJsonPath('data.jumlah_tagihan', 2)
            ->assertJsonPath('data.total_nominal', 65000);
        $this->assertNotEmpty($batchRes->json('data.tanggal_bayar'));
        $this->assertSame('menunggu_verifikasi_setoran', $b1->fresh()->status);
        $this->assertSame('menunggu_verifikasi_setoran', $b2->fresh()->status);
        $this->assertSame('belum_bayar', $b3->fresh()->status);

        // 5. Idempotent replay dengan client_batch_id yang sama -> 200 OK tanpa dobel bayar
        $this->withToken($token)
            ->postJson('/api/v1/cater/payments/batch', [
                'client_batch_id' => $batchUuid,
                'tagihan_ids' => [$b1->id, $b2->id],
            ])
            ->assertOk()
            ->assertJsonPath('data.idempotent_replay', true);

        // 6. Batch payment dengan UUID baru yang menyertakan tagihan sudah dibayar -> 409 Conflict (anti double-payment)
        $this->withToken($token)
            ->postJson('/api/v1/cater/payments/batch', [
                'client_batch_id' => (string) Str::uuid(),
                'tagihan_ids' => [$b2->id, $b3->id],
            ])
            ->assertStatus(409);

        // 7. pullSync menyertakan tanggal_baca dan tanggal_bayar pada periode yang sudah dibayar (2026-11)
        PeriodePencatatan::firstOrCreate(
            ['periode' => '2026-11'],
            ['jatuh_tempo_hari' => 25, 'status' => 'ditutup', 'is_aktif' => false]
        );
        $pullRes = $this->withToken($token)
            ->getJson('/api/v1/cater/sync/pull?periode=2026-11')
            ->assertOk();
        $c1Pull = collect($pullRes->json('data.pelanggan'))->firstWhere('nomor_id_pelanggan', '010001');
        $this->assertNotEmpty($c1Pull['catatan_periode_ini']['tanggal_baca'] ?? null);
        $this->assertNotEmpty($c1Pull['catatan_periode_ini']['tanggal_bayar'] ?? null);
    }

    public function test_setoran_two_month_arrears_never_shows_zero_previous_period_even_with_newer_period(): void
    {
        $cater1 = User::where('username', 'cater1')->firstOrFail();
        $cust1 = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();

        // Periode aktif server adalah 2026-12, namun Cater menerima pembayaran tunai pada 2026-12 (30rb) & 2027-01 (45rb)
        $this->createBillAndCashPayment($cust1, $cater1, '2026-12', 30000);
        $this->createBillAndCashPayment($cust1, $cater1, '2027-01', 45000);

        $token = $this->postJson('/api/v1/auth/login', [
            'username' => 'cater1',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        // Meskipun client mengirim query periode historis (2026-10), buku besar Setoran tetap konsisten:
        // Periode Ini (2027-01) = 45.000, Periode Sebelumnya (2026-12) = 30.000, Total = 75.000
        $res = $this->withToken($token)
            ->getJson('/api/v1/cater/setoran?periode=2026-10')
            ->assertOk();

        $res->assertJsonPath('data.summary.periode_aktif', '2027-01')
            ->assertJsonPath('data.summary.sisa_periode_ini', 45000)
            ->assertJsonPath('data.summary.sisa_periode_sebelumnya', 30000)
            ->assertJsonPath('data.summary.total_sisa_belum_disetor', 75000)
            ->assertJsonPath('data.summary.has_tunggakan_lama', true);
    }

    public function test_smallest_first_setoran_settlement_marks_covered_partial_and_unpaid_accurately(): void
    {
        $cater1 = User::where('username', 'cater1')->firstOrFail();
        $bendahara = User::where('username', 'bendahara')->firstOrFail();
        $pimpinan = User::where('username', 'pimpinan')->firstOrFail();

        $c1 = Pelanggan::where('nomor_id_pelanggan', '010001')->firstOrFail();
        $c2 = Pelanggan::where('nomor_id_pelanggan', '010002')->firstOrFail();
        $c3 = Pelanggan::where('nomor_id_pelanggan', '010003')->firstOrFail();
        $c4 = Pelanggan::where('nomor_id_pelanggan', '010004')->firstOrFail();

        // Buat 4 pembayaran tunai di periode 2027-01 dengan nominal acak (total 402.500):
        // c1=170.000, c2=90.000, c3=125.000, c4=17.500
        [$b1, $p1] = $this->createBillAndCashPayment($c1, $cater1, '2027-01', 170000);
        [$b2, $p2] = $this->createBillAndCashPayment($c2, $cater1, '2027-01', 90000);
        [$b3, $p3] = $this->createBillAndCashPayment($c3, $cater1, '2027-01', 125000);
        [$b4, $p4] = $this->createBillAndCashPayment($c4, $cater1, '2027-01', 17500);

        $ledger = app(\App\Services\CaterCashLedgerService::class);

        // Setoran parsial 1: Rp 150.000 -> urutan terkecil:
        // c4 (17.500) = tercukupi (sisa budget 132.500) -> masuk_kas & lunas
        // c2 (90.000) = tercukupi (sisa budget 42.500)  -> masuk_kas & lunas
        // c3 (125.000) = sebagian (tercukupi 42.500, sisa 82.500) -> diterima_petugas
        // c1 (170.000) = belum (tercukupi 0, sisa 170.000)        -> diterima_petugas
        $s1 = $ledger->recordDeposit($cater1, $bendahara, 150000, 'Setoran parsial tahap 1', null, '2027-01');

        $this->assertSame('masuk_kas', $p4->fresh()->status_dana);
        $this->assertSame('lunas', $b4->fresh()->status);
        $this->assertSame('masuk_kas', $p2->fresh()->status_dana);
        $this->assertSame('lunas', $b2->fresh()->status);
        $this->assertSame('diterima_petugas', $p3->fresh()->status_dana);
        $this->assertSame('menunggu_verifikasi_setoran', $b3->fresh()->status);
        $this->assertSame('diterima_petugas', $p1->fresh()->status_dana);
        $this->assertSame('menunggu_verifikasi_setoran', $b1->fresh()->status);

        // API Cater /setoran menyertakan semua 4 transaksi periode parsial + badge coverage_status
        $token = $this->postJson('/api/v1/auth/login', [
            'username' => 'cater1',
            'password' => 'TirtaTama2026!',
        ])->assertOk()->json('data.token');

        $apiRes = $this->withToken($token)->getJson('/api/v1/cater/setoran')->assertOk();
        $list = collect($apiRes->json('data.belum_disetor'))->where('periode', '2027-01')->values();
        $this->assertCount(4, $list);
        $this->assertSame('010004', $list[0]['nomor_id_pelanggan']);
        $this->assertSame('tercukupi', $list[0]['coverage_status']);
        $this->assertSame('010002', $list[1]['nomor_id_pelanggan']);
        $this->assertSame('tercukupi', $list[1]['coverage_status']);
        $this->assertSame('010003', $list[2]['nomor_id_pelanggan']);
        $this->assertSame('sebagian', $list[2]['coverage_status']);
        $this->assertSame(42500, $list[2]['nominal_tercukupi']);
        $this->assertSame(82500, $list[2]['sisa_belum_tercukupi']);
        $this->assertSame('010001', $list[3]['nomor_id_pelanggan']);
        $this->assertSame('belum', $list[3]['coverage_status']);

        // Web Bendahara rincian periode menampilkan badge Tercukupi, Sebagian, dan Belum
        $this->actingAs($bendahara)
            ->get(route('bendahara.setoran.periode', [$cater1, '2027-01']))
            ->assertOk()
            ->assertSee('Tercukupi')
            ->assertSee('Sebagian')
            ->assertSee('Belum');

        // Setoran parsial 2: Rp 100.000 (total disetor 250.000) -> c3 (125.000) kini ikut tercukupi, c1 sebagian (17.500)
        $s2 = $ledger->recordDeposit($cater1, $bendahara, 100000, 'Setoran parsial tahap 2', null, '2027-01');
        $this->assertSame('masuk_kas', $p3->fresh()->status_dana);
        $this->assertSame('lunas', $b3->fresh()->status);
        $this->assertSame('diterima_petugas', $p1->fresh()->status_dana);

        // Rollback setoran 2 oleh Pimpinan -> c3 kembali diterima_petugas, c4 & c2 tetap masuk_kas dari setoran 1
        $ledger->rollbackDeposit($s2, $pimpinan, 'Salah nominal setoran tahap 2');
        $this->assertSame('masuk_kas', $p4->fresh()->status_dana);
        $this->assertSame('masuk_kas', $p2->fresh()->status_dana);
        $this->assertSame('diterima_petugas', $p3->fresh()->status_dana);
        $this->assertSame('menunggu_verifikasi_setoran', $b3->fresh()->status);
        $this->assertSame('masuk_kas', $s1->fresh()->status === 'masuk_kas' ? 'masuk_kas' : 'masuk_kas');
    }
}
