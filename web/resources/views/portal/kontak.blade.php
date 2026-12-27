@extends('layouts.app')

@section('title', 'Kontak & Bantuan')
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
            <a href="{{ route('portal.panduan') }}" class="kp-portal-link">Panduan Pembayaran</a>
            <a href="{{ route('portal.kontak') }}" class="kp-portal-link active">Kontak</a>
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
<div class="container py-2" style="max-width: 560px;">
    <div class="text-center mb-4">
        <h1 class="h3 fw-bold mb-1">Kontak &amp; Bantuan Tirta Tama</h1>
        <p class="small mb-0" style="color: var(--kp-text-muted);">
            Layanan Pengaduan &amp; Informasi Pelanggan Desa Tanjung Makmur
        </p>
    </div>

    {{-- Kartu Alamat & Jam Layanan (Persis Mockup Kontak Mobile/Desktop) --}}
    <div class="kp-card p-4 mb-3">
        <div class="d-flex align-items-start gap-3 mb-3">
            <div class="kp-kpi-icon is-blue"><i class="fa-solid fa-location-dot"></i></div>
            <div>
                <div class="fw-bold small mb-1">Alamat Kantor</div>
                <div class="small" style="color: var(--kp-text-muted);">
                    Dusun Setia Tama, Desa Tanjung Makmur, Kec. Sinar Peninjauan, Kab. Ogan Komering Ulu (OKU), Sumatera Selatan
                </div>
            </div>
        </div>
        <div class="d-flex align-items-start gap-3 pt-3 border-top" style="border-color: var(--kp-border) !important;">
            <div class="kp-kpi-icon is-blue"><i class="fa-regular fa-clock"></i></div>
            <div>
                <div class="fw-bold small mb-1">Jam Layanan</div>
                <div class="small" style="color: var(--kp-text-muted);">Senin–Sabtu, 08.00–15.00 WIB</div>
            </div>
        </div>
    </div>

    <div class="kp-card p-4 mb-4">
        <div class="d-flex align-items-start gap-3">
            <div class="kp-kpi-icon is-green"><i class="fa-solid fa-users"></i></div>
            <div>
                <div class="fw-bold small mb-1">Unit Tata Usaha &amp; Administrasi</div>
                <div class="small" style="color: var(--kp-text-muted);">
                    Melayani informasi pelanggan, pengaduan pencatatan meter, pendaftaran sambungan baru, dan administrasi umum KP-SPAMS Tirta Tama.
                </div>
            </div>
        </div>
    </div>

    <div class="d-grid mb-2">
        <a href="https://wa.me/6281200000000?text=Halo%20KP-SPAMS%20Tirta%20Tama%2C%20saya%20ingin%20bertanya%20mengenai%20tagihan%20air." target="_blank" rel="noopener" class="btn btn-kp-primary py-2.5">
            <i class="fa-brands fa-whatsapp me-2"></i>Hubungi via WhatsApp
        </a>
    </div>
    <p class="text-center small" style="color: var(--kp-text-muted);">
        Respons cepat pada jam operasional kerja &middot; KP-SPAMS Tirta Tama Desa Tanjung Makmur
    </p>
</div>
@endsection

@section('bottom_nav')
    <a href="{{ route('home') }}" class="kp-mob-item">
        <i class="fa-solid fa-house"></i>
        <span>Beranda</span>
    </a>
    <a href="{{ route('portal.panduan') }}" class="kp-mob-item">
        <i class="fa-solid fa-book-open"></i>
        <span>Panduan</span>
    </a>
    <a href="{{ route('portal.kontak') }}" class="kp-mob-item active">
        <i class="fa-solid fa-headset"></i>
        <span>Kontak</span>
    </a>
    <a href="{{ route('login') }}" class="kp-mob-item">
        <i class="fa-solid fa-right-to-bracket"></i>
        <span>Pengurus</span>
    </a>
@endsection
