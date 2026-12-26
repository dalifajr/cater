@extends('layouts.app')

@section('title', 'Portal Layanan Air Bersih')
@section('no_sidebar', true)

@section('topbar_actions')
    <a href="{{ route('api.v1.health') }}" class="btn btn-sm btn-tonal rounded-pill px-3 d-none d-sm-inline-flex align-items-center gap-1.5">
        <i class="fa-solid fa-heart-pulse"></i>
        <span>API Health</span>
    </a>
@endsection

@section('content')
<div class="container" style="max-width: 980px;">
    {{-- Hero Banner (Persis gaya hero-admin-banner bot_tele_jualan) --}}
    <div class="position-relative mb-4">
        <div class="hero-admin-banner p-4 p-md-5 overflow-hidden position-relative">
            <div class="hero-pattern"></div>
            <div class="position-relative z-1">
                <div class="d-flex flex-wrap align-items-center justify-content-between gap-2 mb-3">
                    <span class="badge bg-body text-primary border rounded-pill px-3 py-1.5 fw-bold" style="font-size: 0.74rem;">
                        <i class="fa-solid fa-droplet me-1"></i> PORTAL PELANGGAN TANPA LOGIN
                    </span>
                    <span class="font-mono-tabular small fw-semibold opacity-85">457 Pelanggan Aktif &middot; Desa Tanjung Makmur</span>
                </div>
                <h1 class="fw-bold mb-2 fs-2 fs-md-1" style="color: var(--on-primary-container);">
                    Portal Cek Tagihan &amp; Pembayaran Air Bersih
                </h1>
                <p class="mb-4 opacity-90" style="max-width: 660px; color: var(--on-primary-container);">
                    Masukkan <strong>6 digit Nomor ID Pelanggan</strong> (format 2 digit jalur + 4 digit nomor urutan, contoh <span class="font-mono-tabular fw-bold">010001</span>) untuk melihat rincian tagihan, bukti foto meter, dan pembayaran nontunai.
                </p>

                <form action="#" method="GET" onsubmit="event.preventDefault(); alert('Pencarian tagihan live & Midtrans Sandbox akan diaktifkan penuh pada Iterasi 3.');">
                    <div class="row g-2 align-items-center">
                        <div class="col-12 col-md-8">
                            <input
                                type="text"
                                inputmode="numeric"
                                maxlength="6"
                                class="form-control m3-pill-search font-mono-tabular py-2.5 bg-body text-body border"
                                placeholder="Masukkan Nomor ID Pelanggan (contoh: 010001)"
                                aria-label="Nomor ID Pelanggan"
                            >
                        </div>
                        <div class="col-12 col-md-4 d-grid">
                            <button type="submit" class="btn btn-primary rounded-pill py-2.5 fw-semibold">
                                <i class="fa-solid fa-magnifying-glass me-2"></i>Cek Tagihan
                            </button>
                        </div>
                    </div>
                </form>
            </div>
        </div>

        {{-- Floating Feature Cards --}}
        <div class="container-fluid px-0 px-md-3 floating-stats-container">
            <div class="row g-3">
                <div class="col-12 col-md-4">
                    <div class="card border h-100 lift-hover">
                        <div class="card-body p-4">
                            <div class="m3-brand-badge mb-3"><i class="fa-solid fa-mobile-screen-button"></i></div>
                            <h2 class="h6 fw-bold mb-1">Android Cater (3 Unit Teknis)</h2>
                            <p class="small mb-0 text-muted">
                                Catat angka &amp; foto meter, penyimpanan sementara offline, tagihan otomatis, bayar tunai terkunci, &amp; cetak thermal Bluetooth.
                            </p>
                        </div>
                    </div>
                </div>
                <div class="col-12 col-md-4">
                    <div class="card border h-100 lift-hover">
                        <div class="card-body p-4">
                            <div class="m3-brand-badge mb-3"><i class="fa-solid fa-shield-halved"></i></div>
                            <h2 class="h6 fw-bold mb-1">Web Internal Peran Tunggal</h2>
                            <p class="small mb-0 text-muted">
                                Ruang kerja terpisah Admin (Tata Usaha), Bendahara (verifikasi setoran &amp; rekonsiliasi), serta Pimpinan (persetujuan tarif &amp; jejak audit).
                            </p>
                        </div>
                    </div>
                </div>
                <div class="col-12 col-md-4">
                    <div class="card border h-100 lift-hover">
                        <div class="card-body p-4">
                            <div class="m3-brand-badge mb-3"><i class="fa-solid fa-qrcode"></i></div>
                            <h2 class="h6 fw-bold mb-1">Midtrans Payment Gateway</h2>
                            <p class="small mb-0 text-muted">
                                Pembayaran mandiri tanpa login via QRIS, Virtual Account, &amp; E-Wallet dengan verifikasi signature webhook &amp; status lunas otomatis.
                            </p>
                        </div>
                    </div>
                </div>
            </div>
        </div>
    </div>
</div>
@endsection

@section('bottom_nav')
    <a href="{{ url('/') }}" class="mobile-nav-item active">
        <i class="fa-solid fa-house"></i>
        <span>Beranda</span>
    </a>
    <a href="{{ route('login') }}" class="mobile-nav-item">
        <i class="fa-solid fa-right-to-bracket"></i>
        <span>Login</span>
    </a>
    <a href="{{ route('api.v1.health') }}" class="mobile-nav-item">
        <i class="fa-solid fa-heart-pulse"></i>
        <span>API Health</span>
    </a>
@endsection
