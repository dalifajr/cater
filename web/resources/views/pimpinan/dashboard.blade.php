@extends('layouts.app')

@section('title', 'Dashboard Eksekutif Pimpinan')
@section('brand_subtitle', 'Desa Tanjung Makmur')
@section('breadcrumb', 'Dashboard Eksekutif')
@section('page_heading', 'Dashboard Eksekutif')
@section('role_badge', 'Pimpinan (Ketua)')

@section('sidebar')
    <a href="{{ route('pimpinan.dashboard') }}" class="kp-nav-link active">
        <i class="fa-solid fa-house"></i><span>Dashboard Eksekutif</span>
    </a>
    <a href="#" class="kp-nav-link opacity-75" onclick="return false;">
        <i class="fa-regular fa-circle-check"></i><span>Persetujuan Tarif</span>
    </a>
    <a href="#" class="kp-nav-link opacity-75" onclick="return false;">
        <i class="fa-regular fa-file-lines"></i><span>Koreksi &amp; Audit</span>
    </a>
    <a href="#" class="kp-nav-link opacity-75" onclick="return false;">
        <i class="fa-solid fa-chart-column"></i><span>Laporan Strategis</span>
    </a>
@endsection

@section('content')
<div class="kp-card p-4 p-md-5">
    <span class="kp-pill kp-pill-primary mb-3">Peran Tunggal: Pimpinan (Ketua)</span>
    <h2 class="h4 fw-bold mb-2">Selamat Datang, {{ auth()->user()->name }}</h2>
    <p class="small mb-0" style="color: var(--kp-text-muted); max-width: 680px;">
        Autentikasi &amp; isolasi peran tunggal Pimpinan aktif. Dashboard Eksekutif Chart.js, Persetujuan Perubahan Tarif (perbandingan tarif lama vs baru), Persetujuan Koreksi &amp; Jejak Audit (dengan foto meter), serta Laporan Strategis PDF/Excel akan dibangun penuh pada <strong>Iterasi 3 (Prototipe v0.3)</strong>.
    </p>
</div>
@endsection
