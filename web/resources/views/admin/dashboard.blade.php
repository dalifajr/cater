@extends('admin.layout')

@section('title', 'Dashboard Admin')
@section('breadcrumb', 'Dashboard Admin')
@section('page_heading', 'Dashboard Admin')

@section('content')
{{-- Greeting Header (100% Persis Mockup Dashboard Admin) --}}
<div class="d-flex flex-wrap justify-content-between align-items-end gap-2 mb-4">
    <div>
        <h2 class="h4 fw-bold mb-1" style="letter-spacing: -0.02em;">Selamat Datang, {{ auth()->user()->name }}</h2>
        <p class="small mb-0" style="color: var(--kp-text-muted);">
            Kelola data pelanggan, jalur penugasan cater, tarif, periode pencatatan, dan pemisahan peran unit administrasi.
        </p>
    </div>
    <a href="{{ route('admin.periode.index') }}" class="kp-pill {{ $activePeriod->isOpen() ? 'kp-pill-success' : 'kp-pill-danger' }} text-decoration-none py-1.5 px-3">
        <i class="fa-regular fa-calendar-check"></i>
        <span>Periode Aktif: <strong class="font-mono-tabular">{{ $periode }}</strong> ({{ strtoupper($activePeriod->status) }})</span>
    </a>
</div>

{{-- 4 KPI Cards Sejajar (Klik Langsung ke Menu Terkait) --}}
<div class="row g-3 mb-4">
    <div class="col-6 col-xl-3">
        <div class="kp-kpi-card kp-card-clickable" data-href="{{ route('admin.pelanggan.index') }}">
            <div class="d-flex align-items-center gap-2 mb-3">
                <span class="kp-kpi-icon is-blue"><i class="fa-solid fa-users"></i></span>
                <span class="kp-kpi-label">Pelanggan Aktif</span>
            </div>
            <div class="kp-kpi-value font-mono-tabular mb-1">{{ number_format($stats['pelanggan_aktif']) }} <span class="fs-6 fw-semibold">Pelanggan</span></div>
            <div class="kp-kpi-meta">Tersebar di {{ $stats['jalur_aktif'] }} Dusun / Wilayah</div>
        </div>
    </div>

    <div class="col-6 col-xl-3">
        <div class="kp-kpi-card kp-card-clickable" data-href="{{ route('admin.jalur.index') }}">
            <div class="d-flex align-items-center gap-2 mb-3">
                <span class="kp-kpi-icon is-blue"><i class="fa-regular fa-map"></i></span>
                <span class="kp-kpi-label">Jalur &amp; Cater</span>
            </div>
            <div class="kp-kpi-value font-mono-tabular mb-1">{{ $stats['jalur_aktif'] }} Jalur Aktif</div>
            <div class="kp-kpi-meta d-flex align-items-center gap-1.5 flex-wrap">
                <span>Unit Teknis</span>
                <span class="kp-pill kp-pill-warning" style="font-size: 0.68rem;">{{ $stats['cater_aktif'] }} Petugas Lapangan</span>
            </div>
        </div>
    </div>

    <div class="col-6 col-xl-3">
        <div class="kp-kpi-card kp-card-clickable" data-href="{{ route('admin.tarif.index') }}">
            <div class="d-flex align-items-center gap-2 mb-3">
                <span class="kp-kpi-icon is-blue"><i class="fa-solid fa-tag"></i></span>
                <span class="kp-kpi-label">Versi Tarif</span>
            </div>
            <div class="kp-kpi-value font-mono-tabular mb-1">Tarif v{{ $latestTarifVersion }}</div>
            <div class="kp-kpi-meta d-flex align-items-center gap-1.5 flex-wrap">
                @if($stats['tarif_pending'] > 0)
                    <span>{{ $stats['tarif_pending'] }} Menunggu Pimpinan</span>
                    <span class="kp-pill kp-pill-warning" style="font-size: 0.68rem;">Menunggu Persetujuan</span>
                @else
                    <span class="kp-pill kp-pill-success" style="font-size: 0.68rem;">Abodemen Rp 5.000 Aktif</span>
                @endif
            </div>
        </div>
    </div>

    <div class="col-6 col-xl-3">
        <div class="kp-kpi-card kp-card-clickable" data-href="{{ route('admin.periode.index') }}">
            <div class="d-flex align-items-center gap-2 mb-3">
                <span class="kp-kpi-icon is-blue"><i class="fa-solid fa-shield-halved"></i></span>
                <span class="kp-kpi-label">Tercatat ({{ $periode }})</span>
            </div>
            <div class="kp-kpi-value font-mono-tabular mb-1">{{ number_format($stats['tercatat_bulan_ini']) }} <span class="fs-6 fw-semibold">/ {{ number_format($stats['pelanggan_aktif']) }}</span></div>
            <div class="kp-kpi-meta d-flex align-items-center gap-1.5 flex-wrap">
                <span>1 Akun = 1 Peran</span>
                <span class="kp-pill kp-pill-success" style="font-size: 0.68rem;">Pemisahan Peran Aktif</span>
            </div>
        </div>
    </div>
</div>

{{-- Grid 2 Kolom Utama: Kiri Tabel Ringkas Data Master Pelanggan | Kanan Penugasan Jalur Cater --}}
<div class="row g-3">
    <div class="col-12 col-xl-8">
        <div class="kp-card overflow-hidden h-100 d-flex flex-column">
            <div class="p-3 p-md-4 d-flex flex-wrap justify-content-between align-items-center gap-2">
                <div>
                    <h3 class="h6 fw-bold mb-0">Data Master Pelanggan</h3>
                    <div class="small" style="color: var(--kp-text-muted);">Daftar pelanggan air bersih aktif di KP-SPAMS Tirta Tama</div>
                </div>
                <div class="d-flex align-items-center gap-2 flex-wrap">
                    <form method="GET" action="{{ route('admin.pelanggan.index') }}" class="d-flex gap-2">
                        <input type="text" name="q" class="form-control kp-input" style="width: 175px;" placeholder="Cari ID atau nama...">
                    </form>
                    <a href="{{ route('admin.pelanggan.index') }}" class="btn btn-kp-primary btn-sm">
                        <i class="fa-solid fa-plus me-1"></i>Tambah Pelanggan
                    </a>
                </div>
            </div>

            <div class="table-responsive flex-grow-1">
                <table class="kp-table">
                    <thead>
                        <tr>
                            <th>No.</th>
                            <th>ID Pelanggan</th>
                            <th>Nama Pelanggan</th>
                            <th>Jalur</th>
                            <th>Golongan</th>
                            <th>Status</th>
                            <th class="text-end">Aksi</th>
                        </tr>
                    </thead>
                    <tbody>
                        @foreach($recentCustomers as $idx => $cust)
                            <tr class="kp-row-clickable" data-href="{{ route('admin.pelanggan.index', ['q' => $cust->nomor_id_pelanggan, 'open' => $cust->id]) }}">
                                <td class="font-mono-tabular" style="color: var(--kp-text-muted);">{{ $idx + 1 }}</td>
                                <td class="font-mono-tabular fw-semibold" style="color: var(--kp-primary);">{{ $cust->nomor_id_pelanggan }}</td>
                                <td class="fw-semibold">{{ $cust->nama_lengkap }}</td>
                                <td>Jalur {{ $cust->jalur?->kode_jalur }}</td>
                                <td>{{ $cust->golongan?->nama_golongan }}</td>
                                <td>
                                    <span class="kp-pill {{ $cust->status === 'aktif' ? 'kp-pill-success' : 'kp-pill-neutral' }}">
                                        {{ ucfirst($cust->status) }}
                                    </span>
                                </td>
                                <td class="text-end" style="color: var(--kp-text-muted);">
                                    <i class="fa-solid fa-chevron-right small"></i>
                                </td>
                            </tr>
                        @endforeach
                    </tbody>
                </table>
            </div>

            <div class="px-4 py-3 border-top d-flex justify-content-between align-items-center small" style="border-color: var(--kp-border) !important; color: var(--kp-text-muted);">
                <span>Menampilkan 1–{{ $recentCustomers->count() }} dari {{ number_format($stats['pelanggan_total']) }} pelanggan</span>
                <a href="{{ route('admin.pelanggan.index') }}" class="fw-semibold text-decoration-none" style="color: var(--kp-primary);">Lihat Semua &rarr;</a>
            </div>
        </div>
    </div>

    <div class="col-12 col-xl-4">
        <div class="kp-card p-4 h-100 d-flex flex-column justify-content-between">
            <div>
                <h3 class="h6 fw-bold mb-1">Penugasan Jalur Cater</h3>
                <p class="small mb-3" style="color: var(--kp-text-muted);">Petugas lapangan Unit Teknis saat ini</p>

                <div class="d-flex flex-column gap-2.5 mb-4">
                    @foreach($jalurSummary as $j)
                        @php
                            $cater = $j->activePenugasan->first()?->cater;
                            $cInit = $cater ? strtoupper(mb_substr($cater->name, 0, 1)) : '?';
                        @endphp
                        <div class="d-flex align-items-center justify-content-between gap-2 kp-sub-box kp-card-clickable" data-href="{{ route('admin.jalur.index') }}">
                            <div class="d-flex align-items-center gap-2.5 min-w-0">
                                <div class="kp-avatar">{{ $cInit }}</div>
                                <div class="min-w-0">
                                    <div class="fw-semibold small text-truncate">{{ $cater?->name ?? 'Belum ditugaskan' }}</div>
                                    <div class="text-truncate" style="font-size: 0.74rem; color: var(--kp-text-muted);">Jalur {{ $j->kode_jalur }}</div>
                                </div>
                            </div>
                            <span class="font-mono-tabular fw-bold small flex-shrink-0">{{ $j->aktif_count }} Pelanggan</span>
                        </div>
                    @endforeach
                </div>
            </div>

            <div class="kp-banner-warning">
                <div class="fw-bold mb-1"><i class="fa-solid fa-triangle-exclamation me-1"></i>Pemisahan Peran Tunggal Aktif</div>
                <div style="font-size: 0.78rem;">Tarif baru memerlukan persetujuan Pimpinan (Ketua). Admin hanya dapat merancang usulan &amp; mengelola data master.</div>
            </div>
        </div>
    </div>
</div>
@endsection
