@extends('layouts.app')

@section('title', 'Aplikasi Android Pengurus')
@section('no_sidebar', true)

@section('portal_header')
    @include('portal.partials.header')
@endsection

@section('content')
<div class="kp-portal-container py-2 py-md-3">
    <div class="kp-card kp-water-hero-wrap p-4 text-center" style="border-top: 3px solid var(--kp-water);">
        <div class="d-inline-flex p-2 rounded-circle mb-3" style="background: var(--kp-primary-soft); border: 1px solid var(--kp-primary-border);">
            <img src="{{ asset('images/logo-tirta-tama.png') }}" alt="Logo KP-SPAMS Tirta Tama" width="60" height="60" style="border-radius: 50%; object-fit: cover;">
        </div>

        <h1 class="h4 fw-bold mb-2">Akses Pengurus Tersedia di Aplikasi Android SiTirta</h1>
        <p class="small mb-3 mx-auto" style="max-width: 440px; color: var(--kp-text-muted); line-height: 1.6;">
            Seluruh menu <strong>Admin Tata Usaha</strong>, <strong>Bendahara</strong>, <strong>Pimpinan (Ketua)</strong>, dan <strong>Pencatat Meter (Cater)</strong> kini terintegrasi penuh dalam aplikasi Android <strong>SiTirta (Sistem Informasi Tirta Tama)</strong>. Website ini difokuskan khusus untuk <strong>Portal Cek Tagihan Pelanggan</strong>.
        </p>

        <div class="d-grid gap-2 mx-auto" style="max-width: 340px;">
            <a href="{{ route('public.download.apk') }}" class="btn btn-kp-primary fw-semibold py-2.5">
                <i class="fa-brands fa-android me-2"></i>Unduh Aplikasi SiTirta (.apk)
            </a>
            <a href="https://github.com/dalifajr/cater/releases/latest" target="_blank" rel="noopener" class="btn btn-kp-outline fw-semibold py-2">
                <i class="fa-solid fa-cloud-arrow-down me-2"></i>Rilis Terbaru di GitHub
            </a>
            <a href="{{ route('home') }}" class="btn btn-link btn-sm text-decoration-none mt-1">
                &larr; Kembali ke Portal Cek Tagihan Pelanggan
            </a>
        </div>
    </div>
</div>
@endsection

@section('bottom_nav')
    @include('portal.partials.bottom-nav')
@endsection
