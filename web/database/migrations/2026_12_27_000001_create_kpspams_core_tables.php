<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        // 1. Roles (Peran Tunggal: admin, bendahara, pimpinan, cater)
        Schema::create('roles', function (Blueprint $table) {
            $table->id();
            $table->string('name', 32)->unique();
            $table->string('label', 64);
            $table->timestamps();
        });

        // 2. Extend Users dengan role_id tunggal (1 akun = 1 peran) & username
        Schema::table('users', function (Blueprint $table) {
            $table->foreignId('role_id')->nullable()->after('id')->constrained('roles')->restrictOnDelete();
            $table->string('username', 64)->nullable()->unique()->after('name');
            $table->boolean('is_active')->default(true)->after('password');
            $table->string('theme_mode', 16)->default('light')->after('is_active');
            $table->string('theme_color', 16)->nullable()->after('theme_mode');
        });

        // 3. Jalur Operasional (2 digit kode_jalur: 01, 02, 03)
        Schema::create('jalur', function (Blueprint $table) {
            $table->id();
            $table->char('kode_jalur', 2)->unique();
            $table->string('nama_jalur', 100);
            $table->text('deskripsi')->nullable();
            $table->boolean('is_active')->default(true);
            $table->timestamps();
        });

        // 4. Penugasan Cater Unit Teknis ke Jalur
        Schema::create('penugasan_cater', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->constrained('users')->cascadeOnDelete();
            $table->foreignId('jalur_id')->constrained('jalur')->cascadeOnDelete();
            $table->date('tanggal_mulai');
            $table->date('tanggal_selesai')->nullable();
            $table->boolean('is_active')->default(true);
            $table->timestamps();

            $table->index(['user_id', 'is_active']);
            $table->index(['jalur_id', 'is_active']);
        });

        // 5. Golongan Pelanggan
        Schema::create('golongan', function (Blueprint $table) {
            $table->id();
            $table->string('kode_golongan', 16)->unique();
            $table->string('nama_golongan', 100);
            $table->text('deskripsi')->nullable();
            $table->timestamps();
        });

        // 6. Versi Tarif (Menjaga histori tarif lama; default abodemen Rp 5.000)
        Schema::create('versi_tarif', function (Blueprint $table) {
            $table->id();
            $table->foreignId('golongan_id')->constrained('golongan')->restrictOnDelete();
            $table->unsignedInteger('nomor_versi')->default(1);
            $table->unsignedBigInteger('tarif_per_m3');
            $table->unsignedBigInteger('biaya_abodemen')->default(5000);
            $table->unsignedBigInteger('biaya_admin')->default(0);
            $table->unsignedBigInteger('denda_keterlambatan')->default(0);
            $table->unsignedBigInteger('subsidi')->default(0);
            $table->date('berlaku_mulai');
            $table->string('status', 32)->default('draft'); // draft|menunggu_persetujuan|aktif|arsip|ditolak
            $table->foreignId('diajukan_oleh')->nullable()->constrained('users')->nullOnDelete();
            $table->foreignId('disetujui_oleh')->nullable()->constrained('users')->nullOnDelete();
            $table->text('catatan_persetujuan')->nullable();
            $table->timestamps();

            $table->unique(['golongan_id', 'nomor_versi']);
            $table->index(['golongan_id', 'status']);
        });

        // 7. Pelanggan (457 pelanggan aktif; ID 6 digit = <2 digit jalur><4 digit urutan>)
        Schema::create('pelanggan', function (Blueprint $table) {
            $table->id();
            $table->char('nomor_id_pelanggan', 6)->unique();
            $table->foreignId('jalur_id')->constrained('jalur')->restrictOnDelete();
            $table->unsignedInteger('urutan_jalur');
            $table->foreignId('golongan_id')->constrained('golongan')->restrictOnDelete();
            $table->string('nama_lengkap', 150);
            $table->text('alamat');
            $table->string('nomor_telepon', 24)->nullable();
            $table->unsignedInteger('stan_awal')->default(0);
            $table->string('status', 20)->default('aktif'); // aktif|nonaktif
            $table->timestamps();

            $table->unique(['jalur_id', 'urutan_jalur']);
            $table->index(['jalur_id', 'status']);
            $table->index('nama_lengkap');
        });

        // 8. Pembacaan Meter (Idempotent via client_submission_id UUID)
        Schema::create('pembacaan_meter', function (Blueprint $table) {
            $table->id();
            $table->char('client_submission_id', 36)->unique();
            $table->foreignId('pelanggan_id')->constrained('pelanggan')->restrictOnDelete();
            $table->foreignId('cater_id')->constrained('users')->restrictOnDelete();
            $table->char('periode', 7); // YYYY-MM
            $table->timestamp('tanggal_baca');
            $table->unsignedInteger('stan_lalu');
            $table->unsignedInteger('stan_kini');
            $table->unsignedInteger('pemakaian_m3');
            $table->string('tipe_pembacaan', 32)->default('normal'); // normal|pergantian_meter|pengecualian
            $table->text('catatan_pengecualian')->nullable();
            $table->string('status_validasi', 32)->default('tervalidasi'); // tervalidasi|butuh_tinjauan|dikoreksi
            $table->timestamps();

            $table->unique(['pelanggan_id', 'periode']);
            $table->index(['cater_id', 'periode']);
        });

        // 9. Foto Meter (Terpisah dari data pembacaan sesuai Proposal Bab 2.8.6)
        Schema::create('foto_meter', function (Blueprint $table) {
            $table->id();
            $table->foreignId('pembacaan_meter_id')->constrained('pembacaan_meter')->cascadeOnDelete();
            $table->string('file_path', 255)->nullable();
            $table->unsignedInteger('file_size_kb')->default(0);
            $table->string('status_upload', 20)->default('pending'); // uploaded|pending|failed
            $table->timestamp('uploaded_at')->nullable();
            $table->timestamps();

            $table->index('pembacaan_meter_id');
        });

        // 10. Tagihan (Menyimpan snapshot aturan tarif saat tagihan dibentuk)
        Schema::create('tagihan', function (Blueprint $table) {
            $table->id();
            $table->string('nomor_tagihan', 40)->unique();
            $table->foreignId('pelanggan_id')->constrained('pelanggan')->restrictOnDelete();
            $table->foreignId('pembacaan_meter_id')->unique()->constrained('pembacaan_meter')->restrictOnDelete();
            $table->foreignId('versi_tarif_id')->constrained('versi_tarif')->restrictOnDelete();
            $table->char('periode', 7); // YYYY-MM
            $table->unsignedInteger('pemakaian_m3');
            $table->unsignedBigInteger('tarif_per_m3_snapshot');
            $table->unsignedBigInteger('biaya_pemakaian');
            $table->unsignedBigInteger('biaya_abodemen')->default(5000);
            $table->unsignedBigInteger('biaya_tambahan')->default(0);
            $table->unsignedBigInteger('subsidi')->default(0);
            $table->unsignedBigInteger('total_tagihan');
            $table->string('status', 32)->default('belum_bayar'); // belum_bayar|menunggu_verifikasi_setoran|lunas|dibatalkan
            $table->date('jatuh_tempo')->nullable();
            $table->timestamps();

            $table->unique(['pelanggan_id', 'periode']);
            $table->index(['periode', 'status']);
        });

        // 11. Setoran Cater Akhir Bulan (Diverifikasi Bendahara)
        Schema::create('setoran_cater', function (Blueprint $table) {
            $table->id();
            $table->string('kode_setoran', 40)->unique();
            $table->foreignId('cater_id')->constrained('users')->restrictOnDelete();
            $table->foreignId('bendahara_id')->nullable()->constrained('users')->nullOnDelete();
            $table->char('periode', 7); // YYYY-MM
            $table->unsignedInteger('jumlah_transaksi')->default(0);
            $table->unsignedBigInteger('total_nominal_sistem')->default(0);
            $table->unsignedBigInteger('total_nominal_fisik')->default(0);
            $table->bigInteger('selisih')->default(0);
            $table->timestamp('tanggal_serah_terima')->nullable();
            $table->string('status', 32)->default('draft'); // draft|menunggu_verifikasi|masuk_kas|selisih
            $table->text('catatan')->nullable();
            $table->timestamps();

            $table->index(['cater_id', 'periode']);
        });

        // 12. Pembayaran (Tunai Cater terkunci, Tunai Bendahara, & Nontunai Midtrans)
        Schema::create('pembayaran', function (Blueprint $table) {
            $table->id();
            $table->char('client_submission_id', 36)->nullable()->unique();
            $table->string('nomor_bukti', 40)->unique();
            $table->foreignId('tagihan_id')->constrained('tagihan')->restrictOnDelete();
            $table->string('kanal_bayar', 32); // tunai_cater|tunai_bendahara|midtrans
            $table->unsignedBigInteger('nominal_bayar');
            $table->timestamp('tanggal_bayar');
            $table->foreignId('diterima_oleh')->nullable()->constrained('users')->nullOnDelete();
            $table->string('status_dana', 32)->default('diterima_petugas'); // diterima_petugas|masuk_kas|dibatalkan
            $table->foreignId('setoran_cater_id')->nullable()->constrained('setoran_cater')->nullOnDelete();
            $table->boolean('is_locked')->default(true);
            $table->timestamps();

            $table->index(['kanal_bayar', 'status_dana']);
            $table->index('diterima_oleh');
        });

        // 13. Transaksi Payment Gateway (Midtrans Sandbox)
        Schema::create('transaksi_payment_gateway', function (Blueprint $table) {
            $table->id();
            $table->foreignId('tagihan_id')->constrained('tagihan')->restrictOnDelete();
            $table->foreignId('pembayaran_id')->nullable()->constrained('pembayaran')->nullOnDelete();
            $table->string('order_id', 64)->unique();
            $table->string('snap_token', 255)->nullable();
            $table->string('payment_type', 40)->nullable();
            $table->unsignedBigInteger('gross_amount');
            $table->string('transaction_status', 32)->default('pending'); // pending|settlement|capture|expire|cancel|deny|failure
            $table->string('idempotency_key', 64)->unique();
            $table->boolean('signature_verified')->default(false);
            $table->json('raw_webhook_payload')->nullable();
            $table->timestamp('expired_at')->nullable();
            $table->timestamp('settled_at')->nullable();
            $table->timestamps();

            $table->index(['tagihan_id', 'transaction_status']);
        });

        // 14. Jejak Koreksi (Persetujuan Pimpinan / Ketua berjejak audit)
        Schema::create('jejak_koreksi', function (Blueprint $table) {
            $table->id();
            $table->string('entitas_tipe', 40); // pembacaan_meter|tagihan|pembayaran|versi_tarif
            $table->unsignedBigInteger('entitas_id');
            $table->foreignId('pemohon_id')->constrained('users')->restrictOnDelete();
            $table->foreignId('penyetuju_id')->nullable()->constrained('users')->nullOnDelete();
            $table->text('alasan_koreksi');
            $table->json('nilai_sebelum');
            $table->json('nilai_sesudah');
            $table->string('status', 20)->default('menunggu'); // menunggu|disetujui|ditolak
            $table->text('catatan_pimpinan')->nullable();
            $table->timestamp('disetujui_pada')->nullable();
            $table->timestamps();

            $table->index(['entitas_tipe', 'entitas_id']);
            $table->index('status');
        });

        // 15. Audit Logs (Webpanel Security & Operational Audit)
        Schema::create('audit_logs', function (Blueprint $table) {
            $table->id();
            $table->foreignId('actor_id')->nullable()->constrained('users')->nullOnDelete();
            $table->string('action', 64);
            $table->string('entity_type', 64)->nullable();
            $table->unsignedBigInteger('entity_id')->nullable();
            $table->string('ip_address', 45)->nullable();
            $table->string('user_agent', 255)->nullable();
            $table->json('metadata')->nullable();
            $table->timestamps();

            $table->index(['action', 'created_at']);
        });

        // 16. Login Histories
        Schema::create('login_histories', function (Blueprint $table) {
            $table->id();
            $table->foreignId('user_id')->nullable()->constrained('users')->nullOnDelete();
            $table->string('username_attempt', 64);
            $table->string('platform', 24)->default('web'); // web|android
            $table->boolean('success')->default(false);
            $table->string('reason', 120)->nullable();
            $table->string('ip_address', 45)->nullable();
            $table->string('user_agent', 255)->nullable();
            $table->timestamps();

            $table->index(['user_id', 'created_at']);
        });

        // 17. Background Tasks (Webpanel M3 Background Task Hub)
        Schema::create('background_tasks', function (Blueprint $table) {
            $table->id();
            $table->string('public_id', 36)->unique();
            $table->foreignId('user_id')->constrained('users')->cascadeOnDelete();
            $table->string('type', 40);
            $table->string('title', 120);
            $table->string('status', 20)->default('running'); // running|completed|failed
            $table->unsignedTinyInteger('progress')->default(0);
            $table->text('message')->nullable();
            $table->string('action_url', 255)->nullable();
            $table->boolean('dismissed')->default(false);
            $table->timestamps();

            $table->index(['user_id', 'dismissed']);
        });

        // 18. Notifications (In-App Notifications Laravel)
        Schema::create('notifications', function (Blueprint $table) {
            $table->uuid('id')->primary();
            $table->string('type');
            $table->morphs('notifiable');
            $table->text('data');
            $table->timestamp('read_at')->nullable();
            $table->timestamps();
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('notifications');
        Schema::dropIfExists('background_tasks');
        Schema::dropIfExists('login_histories');
        Schema::dropIfExists('audit_logs');
        Schema::dropIfExists('jejak_koreksi');
        Schema::dropIfExists('transaksi_payment_gateway');
        Schema::dropIfExists('pembayaran');
        Schema::dropIfExists('setoran_cater');
        Schema::dropIfExists('tagihan');
        Schema::dropIfExists('foto_meter');
        Schema::dropIfExists('pembacaan_meter');
        Schema::dropIfExists('pelanggan');
        Schema::dropIfExists('versi_tarif');
        Schema::dropIfExists('golongan');
        Schema::dropIfExists('penugasan_cater');
        Schema::dropIfExists('jalur');

        Schema::table('users', function (Blueprint $table) {
            $table->dropConstrainedForeignId('role_id');
            $table->dropColumn(['username', 'is_active', 'theme_mode', 'theme_color']);
        });

        Schema::dropIfExists('roles');
    }
};
