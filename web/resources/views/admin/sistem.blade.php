@extends('admin.layout')

@section('title', 'Sistem & Backup VPS')
@section('breadcrumb', 'Sistem & Backup')
@section('page_heading', 'System Health & Backup Database')
@section('page_subtitle', 'Pemantauan kesehatan server VPS, kapasitas foto meter, status Midtrans, dan pencadangan basis data')

@section('page_cta')
    <form method="POST" action="{{ route('admin.sistem.clear-cache') }}" class="m-0">
        @csrf
        <button type="submit" class="btn btn-kp-outline btn-sm">
            <i class="fa-solid fa-broom me-1"></i>Bersihkan Cache
        </button>
    </form>
    <form method="POST" action="{{ route('admin.sistem.backup') }}" class="m-0">
        @csrf
        <button type="submit" class="btn btn-kp-primary btn-sm">
            <i class="fa-solid fa-database me-1"></i>Buat Backup Sekarang
        </button>
    </form>
@endsection

@section('content')
{{-- 4 KPI Kesehatan Server --}}
<div class="row g-3 mb-4">
    <div class="col-12 col-sm-6 col-xl-3">
        <div class="kp-kpi-card">
            <div class="d-flex align-items-center justify-content-between mb-2">
                <span class="kp-kpi-label">Runtime Framework</span>
                <span class="kp-kpi-icon is-blue"><i class="fa-solid fa-server"></i></span>
            </div>
            <div class="kp-kpi-value font-mono-tabular" style="font-size: 1.2rem;">Laravel {{ $stats['laravel_version'] }}</div>
            <div class="kp-kpi-meta mt-1">PHP {{ $stats['php_version'] }} &middot; {{ $stats['os'] }}</div>
        </div>
    </div>

    <div class="col-12 col-sm-6 col-xl-3">
        <div class="kp-kpi-card">
            <div class="d-flex align-items-center justify-content-between mb-2">
                <span class="kp-kpi-label">Basis Data ({{ strtoupper($stats['db_connection']) }})</span>
                <span class="kp-kpi-icon {{ $stats['db_status'] === 'ok' ? 'is-green' : 'is-red' }}"><i class="fa-solid fa-database"></i></span>
            </div>
            <div class="kp-kpi-value font-mono-tabular" style="font-size: 1.2rem;">
                {{ $stats['db_status'] === 'ok' ? 'Sehat (' . $stats['db_latency_ms'] . ' ms)' : 'Gangguan' }}
            </div>
            <div class="kp-kpi-meta mt-1">{{ number_format($stats['counts']['pelanggan']) }} pelanggan &middot; {{ number_format($stats['counts']['tagihan']) }} tagihan</div>
        </div>
    </div>

    <div class="col-12 col-sm-6 col-xl-3">
        <div class="kp-kpi-card">
            <div class="d-flex align-items-center justify-content-between mb-2">
                <span class="kp-kpi-label">Storage Foto Meter</span>
                <span class="kp-kpi-icon is-amber"><i class="fa-regular fa-images"></i></span>
            </div>
            <div class="kp-kpi-value font-mono-tabular" style="font-size: 1.2rem;">{{ $stats['photo_mb'] }} MB</div>
            <div class="kp-kpi-meta mt-1">{{ number_format($stats['photo_files']) }} berkas &middot; Disk terpakai {{ $stats['disk_used_pct'] }}%</div>
        </div>
    </div>

    <div class="col-12 col-sm-6 col-xl-3">
        <div class="kp-kpi-card">
            <div class="d-flex align-items-center justify-content-between mb-2">
                <span class="kp-kpi-label">Integrasi Midtrans</span>
                <span class="kp-kpi-icon {{ $stats['midtrans_configured'] ? 'is-green' : 'is-amber' }}"><i class="fa-solid fa-qrcode"></i></span>
            </div>
            <div class="kp-kpi-value font-mono-tabular" style="font-size: 1.2rem;">
                {{ $stats['midtrans_configured'] ? ($stats['midtrans_production'] ? 'Production' : 'Sandbox API') : 'Simulasi' }}
            </div>
            <div class="kp-kpi-meta mt-1">{{ number_format($stats['counts']['midtrans_tx']) }} log transaksi &middot; Commit {{ $stats['git_commit'] }}</div>
        </div>
    </div>
</div>

<div class="row g-3">
    {{-- Daftar Arsip Backup Database --}}
    <div class="col-12 col-lg-8">
        <div class="kp-card overflow-hidden">
            <div class="p-4 d-flex flex-wrap align-items-center justify-content-between gap-2">
                <div>
                    <h2 class="h6 fw-bold mb-0">Arsip Backup Basis Data</h2>
                    <div class="small" style="color: var(--kp-text-muted);">File terkompresi `.sql.gz` / `.sqlite.gz` siap diunduh untuk cadangan luar server</div>
                </div>
                <span class="kp-pill kp-pill-primary">{{ count($backups) }} Arsip</span>
            </div>
            <div class="table-responsive">
                <table class="kp-table">
                    <thead>
                        <tr>
                            <th>Nama Berkas</th>
                            <th>Sumber</th>
                            <th class="text-end">Ukuran</th>
                            <th>Tanggal</th>
                            <th class="text-end">Aksi</th>
                        </tr>
                    </thead>
                    <tbody>
                        @forelse($backups as $b)
                            <tr>
                                <td class="font-mono-tabular small fw-semibold">{{ $b['name'] }}</td>
                                <td><span class="kp-pill kp-pill-neutral">{{ $b['source'] }}</span></td>
                                <td class="text-end font-mono-tabular small">{{ number_format($b['size_kb'], 1) }} KB</td>
                                <td class="font-mono-tabular small" style="color: var(--kp-text-muted);">{{ $b['modified_at'] }}</td>
                                <td class="text-end">
                                    <div class="d-inline-flex gap-1">
                                        <a href="{{ route('admin.sistem.backup.download', $b['name']) }}" class="btn btn-kp-outline btn-sm py-0.5 px-2" title="Unduh">
                                            <i class="fa-solid fa-download"></i>
                                        </a>
                                        @if($b['deletable'])
                                            <form method="POST" action="{{ route('admin.sistem.backup.delete', $b['name']) }}" class="m-0" onsubmit="return confirm('Hapus arsip backup {{ $b['name'] }}?');">
                                                @csrf
                                                @method('DELETE')
                                                <button type="submit" class="btn btn-kp-danger-soft btn-sm py-0.5 px-2" title="Hapus">
                                                    <i class="fa-regular fa-trash-can"></i>
                                                </button>
                                            </form>
                                        @endif
                                    </div>
                                </td>
                            </tr>
                        @empty
                            <tr>
                                <td colspan="5" class="text-center py-5 small" style="color: var(--kp-text-muted);">
                                    Belum ada arsip backup di panel web. Klik <strong>Buat Backup Sekarang</strong> di atas.
                                </td>
                            </tr>
                        @endforelse
                    </tbody>
                </table>
            </div>
        </div>
    </div>

    {{-- Referensi Perintah Panel CLI VPS --}}
    <div class="col-12 col-lg-4">
        <div class="kp-card p-4">
            <h2 class="h6 fw-bold mb-2">Kontrol Panel CLI VPS</h2>
            <p class="small mb-3" style="color: var(--kp-text-muted);">
                Perintah operasional cepat langsung pada server Ubuntu 24.04 (ARM64 / x86_64):
            </p>
            <div class="kp-sub-box mb-2 font-mono-tabular small">
                <strong>app update</strong>
                <div class="mt-0.5" style="font-family: var(--font-sans); color: var(--kp-text-muted); font-size: 0.76rem;">Tarik pembaruan GitHub, migrasi DB, &amp; optimasi cache</div>
            </div>
            <div class="kp-sub-box mb-2 font-mono-tabular small">
                <strong>app backup</strong> / <strong>app restore</strong>
                <div class="mt-0.5" style="font-family: var(--font-sans); color: var(--kp-text-muted); font-size: 0.76rem;">Backup &amp; pemulihan penuh MySQL + foto meter</div>
            </div>
            <div class="kp-sub-box mb-2 font-mono-tabular small">
                <strong>app diag</strong>
                <div class="mt-0.5" style="font-family: var(--font-sans); color: var(--kp-text-muted); font-size: 0.76rem;">Diagnostik Nginx, PHP-FPM, MySQL, SSL, &amp; REST API</div>
            </div>
            <div class="kp-sub-box font-mono-tabular small">
                <strong>app sync-apk</strong>
                <div class="mt-0.5" style="font-family: var(--font-sans); color: var(--kp-text-muted); font-size: 0.76rem;">Sinkronkan APK Cater terbaru dari GitHub Release</div>
            </div>
        </div>
    </div>
</div>
@endsection
