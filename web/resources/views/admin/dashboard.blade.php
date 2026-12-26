@extends('admin.layout')

@section('title', 'Dashboard Admin')

@section('content')
@php
    $persenCatat = $stats['pelanggan_aktif'] > 0
        ? round(($stats['tercatat_bulan_ini'] / $stats['pelanggan_aktif']) * 100, 1)
        : 0;
@endphp

{{-- Hero Banner + Floating KPI Cards (Persis gaya admin/dashboard bot_tele_jualan) --}}
<div class="position-relative mb-4">
    <div class="hero-admin-banner p-4 p-md-5 overflow-hidden position-relative">
        <div class="hero-pattern"></div>

        <div class="position-relative z-1 d-flex flex-column flex-lg-row justify-content-between align-items-start gap-3">
            <div class="flex-grow-1 min-w-0">
                <span class="badge bg-body text-primary border rounded-pill px-3 py-1.5 mb-2 text-uppercase fw-bold" style="font-size: 0.72rem; letter-spacing: 0.5px;">
                    <i class="fa-solid fa-shield-halved me-1 text-primary"></i> Admin Tata Usaha
                </span>
                <h1 class="fw-bold mb-2 fs-2 fs-md-1" style="color: var(--on-primary-container);">
                    Selamat Datang, {{ auth()->user()->name }}
                </h1>
                <p class="mb-0 opacity-85" style="color: var(--on-primary-container);">
                    Periode Pencatatan Aktif:
                    <strong class="font-mono-tabular">{{ $periode }}</strong>
                    &middot;
                    <span class="badge rounded-pill {{ $activePeriod->isOpen() ? 'bg-success' : 'bg-danger' }} ms-1">
                        {{ $activePeriod->isOpen() ? 'DIBUKA' : 'DITUTUP' }}
                    </span>
                </p>
            </div>

            <div class="d-flex flex-wrap gap-2 align-self-start ms-lg-auto pt-1">
                <a href="{{ route('admin.periode.index') }}" class="btn btn-sm bg-body text-body border rounded-pill px-3 py-2 fw-semibold d-inline-flex align-items-center gap-1.5">
                    <i class="fa-solid fa-calendar-check text-primary"></i>
                    <span>Atur Periode</span>
                </a>
                <a href="{{ route('admin.pelanggan.index') }}" class="btn btn-sm btn-primary rounded-pill px-3 py-2 fw-semibold d-inline-flex align-items-center gap-1.5">
                    <i class="fa-solid fa-user-plus"></i>
                    <span>Kelola Pelanggan</span>
                </a>
            </div>
        </div>
    </div>

    {{-- Floating KPI Cards --}}
    <div class="container-fluid px-0 px-md-3 floating-stats-container">
        <div class="row g-2 g-md-3">
            <div class="col-6 col-lg-3">
                <div class="card h-100 overflow-hidden lift-hover seller-stat-card-gradient seller-stat-card-wallet">
                    <div class="card-body p-3 p-md-4 d-flex flex-column justify-content-between">
                        <div>
                            <span class="badge bg-body text-primary border px-2.5 py-1 mb-2 fw-bold text-uppercase" style="font-size: 0.68rem; border-radius: var(--radius-pill);">Pelanggan Aktif</span>
                            <h3 class="fw-bold mb-2 h4 m3-tabular-nums">{{ number_format($stats['pelanggan_aktif']) }}</h3>
                        </div>
                        <div class="d-flex align-items-center justify-content-between gap-2 pt-2" style="font-size: 0.74rem; border-top: 1px solid rgba(var(--primary-rgb, 101, 85, 143), 0.2);">
                            <span class="fw-semibold">Total: {{ number_format($stats['pelanggan_total']) }}</span>
                            <a href="{{ route('admin.pelanggan.index') }}" class="btn btn-light btn-xs rounded-pill px-2.5 fw-bold" style="font-size: 0.7rem;">Daftar</a>
                        </div>
                    </div>
                </div>
            </div>

            <div class="col-6 col-lg-3">
                <div class="card h-100 overflow-hidden lift-hover seller-stat-card-gradient seller-stat-card-held">
                    <div class="card-body p-3 p-md-4 d-flex flex-column justify-content-between">
                        <div>
                            <span class="badge bg-body text-warning-emphasis border px-2.5 py-1 mb-2 fw-bold text-uppercase" style="font-size: 0.68rem; border-radius: var(--radius-pill);">Tercatat ({{ $periode }})</span>
                            <h3 class="fw-bold mb-2 h4 m3-tabular-nums">{{ number_format($stats['tercatat_bulan_ini']) }}</h3>
                        </div>
                        <div class="d-flex align-items-center justify-content-between gap-2 pt-2" style="font-size: 0.74rem; border-top: 1px solid rgba(180, 83, 9, 0.22);">
                            <span class="fw-bold">{{ $persenCatat }}% selesai</span>
                            <a href="{{ route('admin.periode.index') }}" class="btn btn-light btn-xs rounded-pill px-2.5 fw-bold" style="font-size: 0.7rem;">Periode</a>
                        </div>
                    </div>
                </div>
            </div>

            <div class="col-6 col-lg-3">
                <div class="card border h-100 lift-hover overflow-hidden">
                    <div class="card-body p-3 p-md-4 d-flex flex-column justify-content-between">
                        <div>
                            <div class="d-flex justify-content-between align-items-center gap-2 mb-2">
                                <span class="badge bg-primary-subtle text-primary px-2.5 py-1 fw-bold text-uppercase" style="font-size: 0.68rem; border-radius: var(--radius-xs);">Jalur &amp; Cater</span>
                                <i class="fa-solid fa-route text-primary opacity-75"></i>
                            </div>
                            <h3 class="fw-bold text-body mb-2 h4 m3-tabular-nums">{{ $stats['jalur_aktif'] }} / {{ $stats['cater_aktif'] }}</h3>
                        </div>
                        <div class="d-flex align-items-center justify-content-between gap-2 pt-2 border-top" style="font-size: 0.74rem;">
                            <span class="text-muted">Jalur / Petugas</span>
                            <a href="{{ route('admin.jalur.index') }}" class="btn btn-xs btn-tonal rounded-pill px-2.5 fw-semibold" style="font-size: 0.7rem;">Atur</a>
                        </div>
                    </div>
                </div>
            </div>

            <div class="col-6 col-lg-3">
                <div class="card border h-100 lift-hover overflow-hidden">
                    <div class="card-body p-3 p-md-4 d-flex flex-column justify-content-between">
                        <div>
                            <div class="d-flex justify-content-between align-items-center gap-2 mb-2">
                                <span class="badge bg-warning-subtle text-warning-emphasis px-2.5 py-1 fw-bold text-uppercase" style="font-size: 0.68rem; border-radius: var(--radius-xs);">Usulan Tarif</span>
                                <i class="fa-solid fa-tags text-warning opacity-75"></i>
                            </div>
                            <h3 class="fw-bold text-body mb-2 h4 m3-tabular-nums">{{ $stats['tarif_pending'] }}</h3>
                        </div>
                        <div class="d-flex align-items-center justify-content-between gap-2 pt-2 border-top" style="font-size: 0.74rem;">
                            <span class="text-muted">Menunggu Ketua</span>
                            <a href="{{ route('admin.tarif.index') }}" class="btn btn-xs btn-tonal rounded-pill px-2.5 fw-semibold" style="font-size: 0.7rem;">Tarif</a>
                        </div>
                    </div>
                </div>
            </div>
        </div>
    </div>
</div>

<div class="row g-3">
    <div class="col-12 col-lg-7">
        <div class="card border h-100">
            <div class="card-header bg-transparent border-0 pt-4 px-4 pb-2 d-flex justify-content-between align-items-center">
                <h2 class="h6 fw-bold mb-0"><i class="fa-solid fa-route me-2 text-primary"></i>Distribusi Pelanggan per Jalur &amp; Penugasan Cater</h2>
                <a href="{{ route('admin.jalur.index') }}" class="btn btn-sm btn-tonal rounded-pill px-3">Kelola</a>
            </div>
            <div class="card-body px-4 pb-4 pt-2">
                @foreach($jalurSummary as $j)
                    @php $cater = $j->activePenugasan->first()?->cater; @endphp
                    <div class="m3-tonal-block mb-2 d-flex flex-wrap justify-content-between align-items-center gap-2">
                        <div>
                            <span class="m3-badge m3-badge-primary font-mono-tabular me-2">Jalur {{ $j->kode_jalur }}</span>
                            <strong>{{ $j->nama_jalur }}</strong>
                            <div class="small mt-1" style="color: var(--on-surface-variant);">
                                Petugas Cater: <strong>{{ $cater ? $cater->name . ' (@' . $cater->username . ')' : 'Belum ditugaskan' }}</strong>
                            </div>
                        </div>
                        <span class="font-mono-tabular fw-bold">{{ $j->aktif_count }} pelanggan</span>
                    </div>
                @endforeach
            </div>
        </div>
    </div>

    <div class="col-12 col-lg-5">
        <div class="card border h-100">
            <div class="card-header bg-transparent border-0 pt-4 px-4 pb-2 d-flex justify-content-between align-items-center">
                <h2 class="h6 fw-bold mb-0"><i class="fa-solid fa-tags me-2 text-primary"></i>Tarif Aktif per Golongan</h2>
                <a href="{{ route('admin.tarif.index') }}" class="btn btn-sm btn-tonal rounded-pill px-3">Atur</a>
            </div>
            <div class="card-body px-4 pb-4 pt-2">
                @foreach($golonganList as $g)
                    <div class="m3-tonal-block mb-2">
                        <div class="d-flex justify-content-between align-items-center">
                            <strong>{{ $g->nama_golongan }} ({{ $g->kode_golongan }})</strong>
                            <span class="m3-badge m3-badge-success">v{{ $g->activeTarif?->nomor_versi ?? 1 }}</span>
                        </div>
                        <div class="small font-mono-tabular mt-1" style="color: var(--on-surface-variant);">
                            Tarif: Rp {{ number_format($g->activeTarif?->tarif_per_m3 ?? 0, 0, ',', '.') }}/m³ &middot;
                            Abodemen: Rp {{ number_format($g->activeTarif?->biaya_abodemen ?? 5000, 0, ',', '.') }}
                        </div>
                    </div>
                @endforeach
            </div>
        </div>
    </div>
</div>
@endsection
