@extends('layouts.app')

@section('title', 'Dashboard Pimpinan')

@section('topbar_actions')
    <span class="m3-badge m3-badge-primary">{{ auth()->user()->name }} (Pimpinan)</span>
    <form method="POST" action="{{ route('logout') }}" class="d-inline">@csrf
        <button type="submit" class="btn-m3-icon" title="Keluar"><i class="fa-solid fa-right-from-bracket"></i></button>
    </form>
@endsection

@section('content')
<div class="container" style="max-width: 820px;">
    <div class="m3-card-lg p-4 p-lg-5">
        <span class="m3-badge m3-badge-primary mb-3">Peran Tunggal: Pimpinan (Ketua)</span>
        <h1 class="h4 fw-bold mb-2">Ruang Kerja Eksekutif Pimpinan KP-SPAMS Tirta Tama</h1>
        <p class="mb-0" style="color: var(--on-surface-variant);">
            Autentikasi &amp; isolasi peran tunggal Pimpinan aktif. Modul lengkap dashboard eksekutif Chart.js, antrean persetujuan perubahan versi tarif &amp; koreksi berjejak audit, serta laporan strategis akan hadir pada <strong>Iterasi 3 (Prototipe v0.3)</strong>.
        </p>
    </div>
</div>
@endsection
