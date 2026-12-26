@extends('layouts.app')

@section('title', 'Portal Layanan Air Bersih')

@section('topbar_actions')
    <a href="{{ route('login') }}" class="btn btn-m3-primary btn-sm d-inline-flex align-items-center gap-2">
        <i class="fa-solid fa-right-to-bracket"></i>
        <span>Login Pengurus</span>
    </a>
    <a href="{{ route('api.v1.health') }}" class="btn btn-m3-tonal btn-sm d-none d-sm-inline-flex align-items-center gap-2">
        <i class="fa-solid fa-heart-pulse"></i>
        <span>API Health</span>
    </a>
@endsection

@section('content')
<div class="container" style="max-width: 860px;">
    {{-- Hero Card Flat Material You M3 --}}
    <div class="m3-hero-card p-4 p-lg-5 mb-4">
        <div class="d-flex flex-wrap align-items-center justify-content-between gap-3 mb-3">
            <span class="m3-badge" style="background: var(--surface-container-lowest); color: var(--primary);">
                <i class="fa-solid fa-circle-check"></i> Sistem Aktif — Iterasi 0
            </span>
            <span class="font-mono-tabular small opacity-75">457 Pelanggan Aktif • Desa Tanjung Makmur</span>
        </div>
        <h1 class="fw-bold mb-2" style="font-size: clamp(1.5rem, 3vw, 2.1rem);">
            Portal Cek Tagihan &amp; Pembayaran Air Bersih
        </h1>
        <p class="mb-4 opacity-90" style="max-width: 620px;">
            Masukkan <strong>6 digit Nomor ID Pelanggan</strong> (format 2 digit jalur + 4 digit nomor pelanggan, contoh <span class="font-mono-tabular fw-semibold">010001</span>) untuk melihat rincian tagihan, bukti foto meter, dan melakukan pembayaran nontunai.
        </p>

        <form action="#" method="GET" onsubmit="event.preventDefault(); alert('Pencarian tagihan live akan aktif penuh pada Iterasi 1–3.');">
            <div class="row g-2 align-items-center">
                <div class="col-12 col-md-8">
                    <input
                        type="text"
                        inputmode="numeric"
                        maxlength="6"
                        class="form-control m3-input m3-pill-search font-mono-tabular"
                        placeholder="Masukkan Nomor ID Pelanggan (contoh: 010001)"
                        aria-label="Nomor ID Pelanggan"
                    >
                </div>
                <div class="col-12 col-md-4 d-grid">
                    <button type="submit" class="btn btn-m3-primary py-3">
                        <i class="fa-solid fa-magnifying-glass me-2"></i>Cek Tagihan
                    </button>
                </div>
            </div>
        </form>
    </div>

    {{-- Ringkasan Arsitektur & Platform --}}
    <div class="row g-3">
        <div class="col-12 col-md-4">
            <div class="m3-card p-3 h-100">
                <div class="m3-brand-badge mb-3"><i class="fa-solid fa-mobile-screen-button"></i></div>
                <h2 class="h6 fw-semibold mb-1">Android Cater (3 Unit Teknis)</h2>
                <p class="small mb-0" style="color: var(--on-surface-variant);">
                    Catat angka &amp; foto meter, penyimpanan sementara SQLite offline, tagihan otomatis, bayar tunai terkunci, &amp; cetak thermal Bluetooth.
                </p>
            </div>
        </div>
        <div class="col-12 col-md-4">
            <div class="m3-card p-3 h-100">
                <div class="m3-brand-badge mb-3"><i class="fa-solid fa-shield-halved"></i></div>
                <h2 class="h6 fw-semibold mb-1">Web Internal Peran Tunggal</h2>
                <p class="small mb-0" style="color: var(--on-surface-variant);">
                    Ruang kerja terpisah Admin (Tata Usaha), Bendahara (verifikasi setoran &amp; rekonsiliasi), serta Pimpinan (persetujuan tarif &amp; jejak audit).
                </p>
            </div>
        </div>
        <div class="col-12 col-md-4">
            <div class="m3-card p-3 h-100">
                <div class="m3-brand-badge mb-3"><i class="fa-solid fa-qrcode"></i></div>
                <h2 class="h6 fw-semibold mb-1">Midtrans Payment Gateway</h2>
                <p class="small mb-0" style="color: var(--on-surface-variant);">
                    Pembayaran mandiri tanpa login via QRIS, Virtual Account, &amp; E-Wallet dengan verifikasi signature webhook &amp; status lunas otomatis.
                </p>
            </div>
        </div>
    </div>
</div>
@endsection

@section('bottom_nav')
    <a href="{{ url('/') }}" class="m3-bottom-item active">
        <span class="m3-bottom-pill"><i class="fa-solid fa-house"></i></span>
        <span>Beranda</span>
    </a>
    <a href="{{ route('api.v1.health') }}" class="m3-bottom-item">
        <span class="m3-bottom-pill"><i class="fa-solid fa-heart-pulse"></i></span>
        <span>Status API</span>
    </a>
@endsection
