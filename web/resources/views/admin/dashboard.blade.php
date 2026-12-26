@extends('admin.layout')

@section('title', 'Dashboard Admin')

@section('content')
<div class="d-flex flex-wrap justify-content-between align-items-center gap-2 mb-4">
    <div>
        <h1 class="h4 fw-bold mb-1">Dashboard Admin (Unit Tata Usaha)</h1>
        <p class="small mb-0" style="color: var(--on-surface-variant);">Periode Aktif: <span class="font-mono-tabular fw-semibold">{{ $periode }}</span></p>
    </div>
    <a href="{{ route('admin.pelanggan.index') }}" class="btn btn-m3-primary">
        <i class="fa-solid fa-user-plus me-2"></i>Kelola 457 Pelanggan
    </a>
</div>

<div class="row g-3 mb-4">
    <div class="col-6 col-lg-3">
        <div class="m3-card p-3 h-100">
            <div class="small mb-1" style="color: var(--on-surface-variant);">Pelanggan Aktif</div>
            <div class="h3 fw-bold font-mono-tabular mb-0" style="color: var(--primary);">{{ number_format($stats['pelanggan_aktif']) }}</div>
            <div class="small mt-1" style="color: var(--on-surface-variant);">Total terdaftar: {{ number_format($stats['pelanggan_total']) }}</div>
        </div>
    </div>
    <div class="col-6 col-lg-3">
        <div class="m3-card p-3 h-100">
            <div class="small mb-1" style="color: var(--on-surface-variant);">Tercatat ({{ $periode }})</div>
            <div class="h3 fw-bold font-mono-tabular mb-0" style="color: var(--tertiary);">{{ number_format($stats['tercatat_bulan_ini']) }}</div>
            <div class="small mt-1" style="color: var(--on-surface-variant);">Pembacaan meter masuk</div>
        </div>
    </div>
    <div class="col-6 col-lg-3">
        <div class="m3-card p-3 h-100">
            <div class="small mb-1" style="color: var(--on-surface-variant);">Jalur &amp; Cater</div>
            <div class="h3 fw-bold font-mono-tabular mb-0">{{ $stats['jalur_aktif'] }} / {{ $stats['cater_aktif'] }}</div>
            <div class="small mt-1" style="color: var(--on-surface-variant);">Jalur aktif / Petugas Cater</div>
        </div>
    </div>
    <div class="col-6 col-lg-3">
        <div class="m3-card p-3 h-100">
            <div class="small mb-1" style="color: var(--on-surface-variant);">Usulan Tarif Pending</div>
            <div class="h3 fw-bold font-mono-tabular mb-0" style="color: var(--warning);">{{ $stats['tarif_pending'] }}</div>
            <div class="small mt-1" style="color: var(--on-surface-variant);">Menunggu Pimpinan</div>
        </div>
    </div>
</div>

<div class="row g-3">
    <div class="col-12 col-lg-7">
        <div class="m3-card p-3 p-lg-4 h-100">
            <h2 class="h6 fw-bold mb-3">Distribusi Pelanggan per Jalur &amp; Penugasan Cater</h2>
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
    <div class="col-12 col-lg-5">
        <div class="m3-card p-3 p-lg-4 h-100">
            <h2 class="h6 fw-bold mb-3">Tarif Aktif per Golongan</h2>
            @foreach($golonganList as $g)
                <div class="m3-tonal-block mb-2">
                    <div class="d-flex justify-content-between align-items-center">
                        <strong>{{ $g->nama_golongan }} ({{ $g->kode_golongan }})</strong>
                        <span class="m3-badge m3-badge-success">v{{ $g->activeTarif?->nomor_versi ?? 1 }}</span>
                    </div>
                    <div class="small font-mono-tabular mt-1" style="color: var(--on-surface-variant);">
                        Tarif: Rp {{ number_format($g->activeTarif?->tarif_per_m3 ?? 0, 0, ',', '.') }}/m³ •
                        Abodemen: Rp {{ number_format($g->activeTarif?->biaya_abodemen ?? 5000, 0, ',', '.') }}
                    </div>
                </div>
            @endforeach
        </div>
    </div>
</div>
@endsection
