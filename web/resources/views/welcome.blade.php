@extends('layouts.app')

@section('title', 'Cek Tagihan Air')
@section('no_sidebar', true)

@section('portal_header')
    @include('portal.partials.header')
@endsection

@section('content')
<div class="container py-2 py-md-3" style="max-width: 560px;" id="cek-tagihan">
    {{-- Header Ringkas Mobile-First --}}
    <div class="text-center mb-3 mb-md-4">
        <img src="{{ asset('images/logo-tirta-tama.png') }}" alt="Logo KP-SPAMS Tirta Tama" width="56" height="56" class="mb-2" style="border-radius: 50%; object-fit: cover;">
        <h1 class="h4 fw-bold mb-1" style="letter-spacing: -0.02em;">Cek Tagihan Air Bersih</h1>
        <p class="small mb-0" style="color: var(--kp-text-muted);">
            KP-SPAMS Tirta Tama &middot; Desa Tanjung Makmur
        </p>
    </div>

    {{-- Kartu Input 6 Digit ID Pelanggan (Single-Column Fokus Smartphone) --}}
    <div class="kp-card p-3 p-sm-4 mb-3">
        <form action="{{ route('portal.check') }}" method="GET">
            <label for="nomor_id" class="form-label small fw-semibold mb-2">Nomor ID Pelanggan (6 Digit)</label>
            <input
                id="nomor_id"
                name="id"
                type="text"
                inputmode="numeric"
                pattern="[0-9]{6}"
                maxlength="6"
                required
                autocomplete="off"
                class="form-control kp-input font-mono-tabular text-center fw-bold mb-3"
                style="font-size: 1.25rem; letter-spacing: 0.14em; height: 50px;"
                placeholder="010001"
            >
            <div class="d-grid">
                <button type="submit" class="btn btn-kp-primary fw-semibold" style="height: 46px;">
                    <i class="fa-solid fa-magnifying-glass me-2"></i>Cek Tagihan Sekarang
                </button>
            </div>
            <div class="small text-center mt-3" style="color: var(--kp-text-muted); font-size: 0.78rem;">
                <i class="fa-solid fa-shield-halved me-1" style="color: var(--kp-primary);"></i>
                Tanpa login &middot; Nama &amp; alamat tersamarkan otomatis
            </div>
        </form>
    </div>

    {{-- Info Ringkas 2 Kolom Rapi untuk Smartphone --}}
    <div class="row g-2 mb-3">
        <div class="col-6">
            <div class="kp-card p-3 h-100">
                <div class="kp-kpi-icon is-blue mb-2" style="width: 34px; height: 34px; font-size: 0.9rem;">
                    <i class="fa-solid fa-camera"></i>
                </div>
                <div class="fw-bold small mb-0.5">Bukti Foto Meter</div>
                <div style="font-size: 0.75rem; color: var(--kp-text-muted);">Foto meter air tampil transparan tiap bulan.</div>
            </div>
        </div>
        <div class="col-6">
            <div class="kp-card p-3 h-100">
                <div class="kp-kpi-icon is-green mb-2" style="width: 34px; height: 34px; font-size: 0.9rem;">
                    <i class="fa-solid fa-qrcode"></i>
                </div>
                <div class="fw-bold small mb-0.5">QRIS &amp; Virtual Account</div>
                <div style="font-size: 0.75rem; color: var(--kp-text-muted);">Bayar online, status langsung lunas otomatis.</div>
            </div>
        </div>
    </div>

    {{-- Pintasan Bantuan Minimalis --}}
    <div class="kp-card px-3 py-2.5 d-flex align-items-center justify-content-between gap-2">
        <div class="small" style="color: var(--kp-text-muted);">Lupa ID atau butuh bantuan?</div>
        <div class="d-flex gap-2 flex-shrink-0">
            <a href="{{ route('portal.panduan') }}" class="btn btn-kp-outline btn-sm py-1 px-2.5">Panduan</a>
            <a href="{{ route('portal.kontak') }}" class="btn btn-kp-outline btn-sm py-1 px-2.5">Kontak</a>
        </div>
    </div>
</div>
@endsection

@section('bottom_nav')
    @include('portal.partials.bottom-nav')
@endsection
