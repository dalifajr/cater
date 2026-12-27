@extends('layouts.app')

@section('title', 'Portal Pelanggan')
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
            <a href="{{ route('home') }}" class="kp-portal-link {{ request()->routeIs('home') ? 'active' : '' }}">Beranda</a>
            <a href="{{ route('home') }}#cek-tagihan" class="kp-portal-link">Cek Tagihan</a>
            <a href="{{ route('portal.panduan') }}" class="kp-portal-link {{ request()->routeIs('portal.panduan') ? 'active' : '' }}">Panduan Pembayaran</a>
            <a href="{{ route('portal.kontak') }}" class="kp-portal-link {{ request()->routeIs('portal.kontak') ? 'active' : '' }}">Kontak</a>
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
<div class="container py-2" style="max-width: 880px;" id="cek-tagihan">
    <div class="text-center mb-4">
        <span class="kp-pill kp-pill-primary mb-2">
            <i class="fa-solid fa-droplet"></i> Portal Pelanggan Tanpa Login
        </span>
        <h1 class="h3 fw-bold mb-2">Portal Cek Tagihan &amp; Pembayaran Air Bersih</h1>
        <p class="small mb-0 mx-auto" style="max-width: 580px; color: var(--kp-text-muted);">
            Masukkan <strong>6 digit Nomor ID Pelanggan</strong> (contoh <span class="font-mono-tabular fw-semibold" style="color: var(--kp-primary);">010001</span>) untuk melihat rincian pemakaian, bukti foto meter, dan bayar via Midtrans.
        </p>
    </div>

    {{-- Card Pencarian 2 Langkah (Persis Desain Mockup) --}}
    <div class="kp-card p-4 p-md-5 mb-4">
        <form action="#" method="GET" onsubmit="event.preventDefault(); alert('Pencarian tagihan live & pembayaran Midtrans Sandbox diaktifkan penuh pada Iterasi 3.');">
            <label for="nomor_id" class="form-label small fw-semibold mb-2">Nomor ID Pelanggan (6 Digit)</label>
            <div class="row g-2">
                <div class="col-12 col-md-8">
                    <input
                        id="nomor_id"
                        type="text"
                        inputmode="numeric"
                        maxlength="6"
                        class="form-control kp-input font-mono-tabular py-2.5"
                        placeholder="Masukkan 6 digit ID (contoh: 010001)"
                    >
                </div>
                <div class="col-12 col-md-4 d-grid">
                    <button type="submit" class="btn btn-kp-primary py-2.5">
                        <i class="fa-solid fa-magnifying-glass me-2"></i>Cek Tagihan
                    </button>
                </div>
            </div>
            <div class="small mt-2" style="color: var(--kp-text-muted);">
                <i class="fa-solid fa-shield-halved me-1" style="color: var(--kp-primary);"></i>
                Privasi terjaga: nama &amp; alamat ditampilkan tersamarkan tanpa menampilkan nomor telepon.
            </div>
        </form>
    </div>

    {{-- 3 Kartu Ringkasan Layanan --}}
    <div class="row g-3">
        <div class="col-12 col-md-4">
            <div class="kp-kpi-card">
                <div class="kp-kpi-icon is-blue mb-3"><i class="fa-solid fa-camera"></i></div>
                <h2 class="h6 fw-bold mb-1">Bukti Foto Meter Transparan</h2>
                <p class="small mb-0" style="color: var(--kp-text-muted);">
                    Setiap tagihan bulanan dilengkapi bukti foto angka meter air yang diambil langsung oleh petugas Cater Unit Teknis.
                </p>
            </div>
        </div>
        <div class="col-12 col-md-4">
            <div class="kp-kpi-card">
                <div class="kp-kpi-icon is-green mb-3"><i class="fa-solid fa-qrcode"></i></div>
                <h2 class="h6 fw-bold mb-1">Bayar QRIS &amp; Virtual Account</h2>
                <p class="small mb-0" style="color: var(--kp-text-muted);">
                    Pembayaran nontunai melalui Midtrans (QRIS, VA Bank, E-Wallet) dengan verifikasi lunas otomatis tanpa perlu login.
                </p>
            </div>
        </div>
        <div class="col-12 col-md-4">
            <div class="kp-kpi-card">
                <div class="kp-kpi-icon is-amber mb-3"><i class="fa-solid fa-circle-question"></i></div>
                <h2 class="h6 fw-bold mb-1">Butuh Bantuan?</h2>
                <p class="small mb-2" style="color: var(--kp-text-muted);">
                    Baca panduan 4 langkah pembayaran atau hubungi Unit Tata Usaha KP-SPAMS Tirta Tama.
                </p>
                <div class="d-flex gap-2">
                    <a href="{{ route('portal.panduan') }}" class="btn btn-kp-outline btn-sm">Panduan</a>
                    <a href="{{ route('portal.kontak') }}" class="btn btn-kp-outline btn-sm">Kontak</a>
                </div>
            </div>
        </div>
    </div>
</div>
@endsection

@section('bottom_nav')
    <a href="{{ route('home') }}" class="kp-mob-item {{ request()->routeIs('home') ? 'active' : '' }}">
        <i class="fa-solid fa-house"></i>
        <span>Beranda</span>
    </a>
    <a href="{{ route('portal.panduan') }}" class="kp-mob-item {{ request()->routeIs('portal.panduan') ? 'active' : '' }}">
        <i class="fa-solid fa-book-open"></i>
        <span>Panduan</span>
    </a>
    <a href="{{ route('portal.kontak') }}" class="kp-mob-item {{ request()->routeIs('portal.kontak') ? 'active' : '' }}">
        <i class="fa-solid fa-headset"></i>
        <span>Kontak</span>
    </a>
    <a href="{{ route('login') }}" class="kp-mob-item">
        <i class="fa-solid fa-right-to-bracket"></i>
        <span>Pengurus</span>
    </a>
@endsection
