@extends('layouts.app')

@section('title', 'Dashboard Bendahara')
@section('brand_subtitle', 'Pencatatan & Penagihan')
@section('breadcrumb', 'Dashboard')
@section('page_heading', 'Dashboard Bendahara')
@section('role_badge', 'Bendahara')

@section('sidebar')
    <a href="{{ route('bendahara.dashboard') }}" class="kp-nav-link active">
        <i class="fa-solid fa-house"></i><span>Dashboard</span>
    </a>
    <a href="#" class="kp-nav-link opacity-75" onclick="return false;">
        <i class="fa-regular fa-circle-check"></i><span>Verifikasi Setoran</span>
    </a>
    <a href="#" class="kp-nav-link opacity-75" onclick="return false;">
        <i class="fa-solid fa-arrows-left-right"></i><span>Rekonsiliasi Midtrans</span>
    </a>
    <a href="#" class="kp-nav-link opacity-75" onclick="return false;">
        <i class="fa-solid fa-triangle-exclamation"></i><span>Tunggakan</span>
    </a>
    <a href="#" class="kp-nav-link opacity-75" onclick="return false;">
        <i class="fa-regular fa-calendar"></i><span>Rekap Bulanan</span>
    </a>
@endsection

@section('content')
<div class="kp-card p-4 p-md-5">
    <span class="kp-pill kp-pill-success mb-3">Peran Tunggal: Bendahara</span>
    <h2 class="h4 fw-bold mb-2">Selamat Datang, {{ auth()->user()->name }}</h2>
    <p class="small mb-0" style="color: var(--kp-text-muted); max-width: 680px;">
        Autentikasi &amp; isolasi peran tunggal Bendahara aktif. Seluruh 4 menu keuangan sesuai mockup (Verifikasi Setoran 2 kolom + hitung selisih Rp 0, Tunggakan + Catat Bayar Tunai, Rekap Bulanan PDF/Excel, serta Rekonsiliasi Midtrans) akan dibangun penuh pada <strong>Iterasi 2 (Prototipe v0.2)</strong>.
    </p>
</div>
@endsection
