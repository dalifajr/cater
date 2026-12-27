@extends('layouts.app')

@section('title', 'Panduan Pembayaran')
@section('no_sidebar', true)

@section('portal_header')
<header class="kp-portal-nav d-flex align-items-center">
    <div class="container d-flex align-items-center justify-content-between gap-3">
        <a href="{{ route('home') }}" class="d-flex align-items-center gap-2 text-decoration-none">
            <span class="kp-droplet-icon">
                <svg width="26" height="26" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
                    <path d="M12 2.69l5.66 5.66a8 8 0 1 1-11.31 0z"/>
                </svg>
            </span>
            <div>
                <div class="kp-brand-title">KP-SPAMS Tirta Tama</div>
                <div class="kp-brand-sub">Portal Pelanggan</div>
            </div>
        </a>

        <nav class="d-none d-md-flex align-items-center gap-2">
            <a href="{{ route('home') }}" class="kp-portal-link">Beranda</a>
            <a href="{{ route('home') }}#cek-tagihan" class="kp-portal-link">Cek Tagihan</a>
            <a href="{{ route('portal.panduan') }}" class="kp-portal-link active">Panduan Pembayaran</a>
            <a href="{{ route('portal.kontak') }}" class="kp-portal-link">Kontak</a>
        </nav>

        <div class="d-flex align-items-center gap-2">
            <button type="button" class="kp-icon-btn" id="kpThemeToggle" title="Ganti Tema">
                <i class="fa-regular fa-moon" id="kpThemeIcon"></i>
            </button>
            <a href="{{ route('login') }}" class="btn btn-kp-outline btn-sm d-none d-sm-inline-flex align-items-center gap-1.5">
                <i class="fa-solid fa-right-to-bracket"></i>
                <span>Login Pengurus</span>
            </a>
        </div>
    </div>
</header>
@endsection

@section('content')
<div class="container py-2" style="max-width: 820px;">
    <div class="text-center mb-4">
        <h1 class="h3 fw-bold mb-1">Panduan Cek &amp; Bayar Tagihan</h1>
        <p class="small mb-0" style="color: var(--kp-text-muted);">
            Ikuti 4 langkah mudah tanpa perlu membuat akun atau login
        </p>
    </div>

    {{-- 4 Kartu Langkah Bernomor (100% Persis Mockup Panduan) --}}
    <div class="row g-3 mb-4">
        <div class="col-12 col-md-6">
            <div class="kp-card p-4 h-100">
                <span class="kp-pill kp-pill-primary font-mono-tabular mb-3">01</span>
                <h2 class="h6 fw-bold mb-1">1. Siapkan Nomor ID Pelanggan</h2>
                <p class="small mb-0" style="color: var(--kp-text-muted);">
                    Tertera pada kartu pelanggan atau struk pembayaran sebelumnya (6 digit: 2 digit jalur + 4 digit nomor urutan, contoh <span class="font-mono-tabular">010001</span>).
                </p>
            </div>
        </div>
        <div class="col-12 col-md-6">
            <div class="kp-card p-4 h-100">
                <span class="kp-pill kp-pill-primary font-mono-tabular mb-3">02</span>
                <h2 class="h6 fw-bold mb-1">2. Cek Tagihan &amp; Foto Meter</h2>
                <p class="small mb-0" style="color: var(--kp-text-muted);">
                    Masukkan ID di beranda untuk melihat rincian pemakaian air, biaya tetap abodemen (Rp 5.000), dan bukti foto meter air Anda.
                </p>
            </div>
        </div>
        <div class="col-12 col-md-6">
            <div class="kp-card p-4 h-100">
                <span class="kp-pill kp-pill-primary font-mono-tabular mb-3">03</span>
                <h2 class="h6 fw-bold mb-1">3. Pilih Kanal Midtrans</h2>
                <p class="small mb-0" style="color: var(--kp-text-muted);">
                    Bayar secara aman via QRIS (GoPay, OVO, DANA, mobile banking) atau Virtual Account bank yang tersedia.
                </p>
            </div>
        </div>
        <div class="col-12 col-md-6">
            <div class="kp-card p-4 h-100">
                <span class="kp-pill kp-pill-primary font-mono-tabular mb-3">04</span>
                <h2 class="h6 fw-bold mb-1">4. Status Lunas Otomatis</h2>
                <p class="small mb-0" style="color: var(--kp-text-muted);">
                    Tagihan langsung terverifikasi dan tercatat lunas secara otomatis setelah pembayaran berhasil beserta bukti bayar digital.
                </p>
            </div>
        </div>
    </div>

    {{-- FAQ Accordion (Persis Mockup) --}}
    <div class="kp-card p-4">
        <h2 class="h6 fw-bold mb-3">Pertanyaan Sering Diajukan (FAQ)</h2>
        <div class="accordion accordion-flush" id="faqAccordion">
            <div class="accordion-item bg-transparent border-bottom" style="border-color: var(--kp-border) !important;">
                <h3 class="accordion-header">
                    <button class="accordion-button collapsed bg-transparent px-0 fw-semibold small" style="color: var(--kp-text);" type="button" data-bs-toggle="collapse" data-bs-target="#faq1">
                        Bagaimana jika saya lupa Nomor ID Pelanggan?
                    </button>
                </h3>
                <div id="faq1" class="accordion-collapse collapse" data-bs-parent="#faqAccordion">
                    <div class="accordion-body px-0 pt-0 small" style="color: var(--kp-text-muted);">
                        Anda dapat melihat Nomor ID 6 digit pada struk cetak dari petugas Cater bulan sebelumnya, atau menghubungi Unit Tata Usaha KP-SPAMS Tirta Tama pada halaman <a href="{{ route('portal.kontak') }}">Kontak &amp; Bantuan</a>.
                    </div>
                </div>
            </div>
            <div class="accordion-item bg-transparent border-bottom" style="border-color: var(--kp-border) !important;">
                <h3 class="accordion-header">
                    <button class="accordion-button collapsed bg-transparent px-0 fw-semibold small" style="color: var(--kp-text);" type="button" data-bs-toggle="collapse" data-bs-target="#faq2">
                        Berapa lama status pembayaran berubah menjadi lunas?
                    </button>
                </h3>
                <div id="faq2" class="accordion-collapse collapse" data-bs-parent="#faqAccordion">
                    <div class="accordion-body px-0 pt-0 small" style="color: var(--kp-text-muted);">
                        Untuk pembayaran melalui Midtrans (QRIS / Virtual Account), status berubah otomatis dalam hitungan detik setelah transaksi berhasil. Untuk pembayaran tunai di lapangan ke petugas Cater, status langsung tercatat <em>Diterima Petugas</em> dan disahkan masuk kas saat verifikasi setoran Bendahara.
                    </div>
                </div>
            </div>
            <div class="accordion-item bg-transparent">
                <h3 class="accordion-header">
                    <button class="accordion-button collapsed bg-transparent px-0 fw-semibold small" style="color: var(--kp-text);" type="button" data-bs-toggle="collapse" data-bs-target="#faq3">
                        Apakah ada biaya tambahan untuk pembayaran online?
                    </button>
                </h3>
                <div id="faq3" class="accordion-collapse collapse" data-bs-parent="#faqAccordion">
                    <div class="accordion-body px-0 pt-0 small" style="color: var(--kp-text-muted);">
                        Rincian tagihan KP-SPAMS Tirta Tama terdiri dari biaya pemakaian air (m³ &times; tarif golongan) ditambah biaya tetap (abodemen) Rp 5.000. Seluruh komponen ditampilkan transparan sebelum Anda membayar.
                    </div>
                </div>
            </div>
        </div>
    </div>
</div>
@endsection

@section('bottom_nav')
    <a href="{{ route('home') }}" class="kp-mob-item">
        <i class="fa-solid fa-house"></i>
        <span>Beranda</span>
    </a>
    <a href="{{ route('portal.panduan') }}" class="kp-mob-item active">
        <i class="fa-solid fa-book-open"></i>
        <span>Panduan</span>
    </a>
    <a href="{{ route('portal.kontak') }}" class="kp-mob-item">
        <i class="fa-solid fa-headset"></i>
        <span>Kontak</span>
    </a>
    <a href="{{ route('login') }}" class="kp-mob-item">
        <i class="fa-solid fa-right-to-bracket"></i>
        <span>Pengurus</span>
    </a>
@endsection
