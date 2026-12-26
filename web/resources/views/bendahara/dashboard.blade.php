@extends('layouts.app')

@section('title', 'Dashboard Bendahara')

@section('topbar_actions')
    <span class="m3-badge m3-badge-primary">{{ auth()->user()->name }} (Bendahara)</span>
    <form method="POST" action="{{ route('logout') }}" class="d-inline">@csrf
        <button type="submit" class="btn-m3-icon" title="Keluar"><i class="fa-solid fa-right-from-bracket"></i></button>
    </form>
@endsection

@section('content')
<div class="container" style="max-width: 820px;">
    <div class="m3-card-lg p-4 p-lg-5">
        <span class="m3-badge m3-badge-success mb-3">Peran Tunggal: Bendahara</span>
        <h1 class="h4 fw-bold mb-2">Ruang Kerja Bendahara KP-SPAMS Tirta Tama</h1>
        <p class="mb-0" style="color: var(--on-surface-variant);">
            Autentikasi &amp; isolasi peran tunggal Bendahara aktif. Modul lengkap akumulasi kas 3 Cater, verifikasi setoran akhir bulan, pembayaran langsung, tunggakan, rekonsiliasi Midtrans, serta ekspor PDF/Excel akan hadir pada <strong>Iterasi 2 (Prototipe v0.2)</strong>.
        </p>
    </div>
</div>
@endsection
