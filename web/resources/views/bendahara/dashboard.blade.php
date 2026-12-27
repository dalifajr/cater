@extends('bendahara.layout')

@section('title', 'Dashboard Bendahara')
@section('breadcrumb', 'Dashboard')
@section('page_heading', 'Dashboard Keuangan & Setoran')

@section('page_cta')
    <a href="{{ route('bendahara.pelanggan.index') }}" class="btn btn-kp-outline btn-sm">
        <i class="fa-solid fa-users me-1"></i>Pelanggan &amp; Bayar Bulanan
    </a>
    <a href="{{ route('bendahara.setoran.index') }}" class="btn btn-kp-primary btn-sm">
        <i class="fa-regular fa-circle-check me-1"></i>Verifikasi Setoran
    </a>
@endsection

@section('content')
<div class="d-flex flex-wrap justify-content-between align-items-end gap-2 mb-4">
    <div>
        <h2 class="h4 fw-bold mb-1" style="letter-spacing: -0.02em;">Selamat Datang, {{ auth()->user()->name }}</h2>
        <p class="small mb-0" style="color: var(--kp-text-muted);">
            Pantau posisi kas tunai di petugas Cater, rekonsiliasi Midtrans, tunggakan warga, dan verifikasi setoran lintas periode.
        </p>
    </div>
    <span class="kp-pill kp-pill-primary py-1.5 px-3 font-mono-tabular">
        <i class="fa-regular fa-calendar me-1"></i>Periode Aktif: {{ $periode }}
    </span>
</div>

{{-- 4 KPI Cards Sejajar (100% Persis Mockup Dashboard Bendahara — Klik Langsung ke Menu) --}}
<div class="row g-3 mb-4">
    <div class="col-6 col-xl-3">
        <div class="kp-kpi-card kp-card-clickable" data-href="{{ route('bendahara.pelanggan.index') }}">
            <div class="d-flex align-items-center gap-2 mb-3">
                <span class="kp-kpi-icon is-blue"><i class="fa-solid fa-users"></i></span>
                <span class="kp-kpi-label">Pelanggan Aktif</span>
            </div>
            <div class="kp-kpi-value font-mono-tabular mb-1">{{ number_format($stats['pelanggan_aktif']) }}</div>
            <div class="kp-kpi-meta">Klik untuk lihat daftar &amp; bayar bulanan</div>
        </div>
    </div>

    <div class="col-6 col-xl-3">
        <div class="kp-kpi-card kp-card-clickable" data-href="{{ route('bendahara.setoran.index') }}">
            <div class="d-flex align-items-center gap-2 mb-3">
                <span class="kp-kpi-icon is-amber"><i class="fa-solid fa-wallet"></i></span>
                <span class="kp-kpi-label">Tunai di Petugas</span>
            </div>
            <div class="kp-kpi-value font-mono-tabular mb-1">Rp {{ number_format($stats['tunai_di_petugas'], 0, ',', '.') }}</div>
            <div class="kp-kpi-meta">
                @if($stats['caters_pegang_kas'] > 0)
                    <span class="kp-pill kp-pill-warning" style="font-size: 0.68rem;">{{ $stats['caters_pegang_kas'] }} Petugas Belum Setor</span>
                @else
                    <span class="kp-pill kp-pill-success" style="font-size: 0.68rem;">Semua Kas Sudah Disetor</span>
                @endif
            </div>
        </div>
    </div>

    <div class="col-6 col-xl-3">
        <div class="kp-kpi-card kp-card-clickable" data-href="{{ route('bendahara.midtrans.index') }}">
            <div class="d-flex align-items-center gap-2 mb-3">
                <span class="kp-kpi-icon is-green"><i class="fa-solid fa-building-columns"></i></span>
                <span class="kp-kpi-label">Masuk Kas ({{ $periode }})</span>
            </div>
            <div class="kp-kpi-value font-mono-tabular mb-1">Rp {{ number_format($stats['masuk_kas_tunai'] + $stats['masuk_kas_midtrans'], 0, ',', '.') }}</div>
            <div class="kp-kpi-meta font-mono-tabular">
                Tunai Rp {{ number_format($stats['masuk_kas_tunai'], 0, ',', '.') }} &middot; Midtrans Rp {{ number_format($stats['masuk_kas_midtrans'], 0, ',', '.') }}
            </div>
        </div>
    </div>

    <div class="col-6 col-xl-3">
        <div class="kp-kpi-card kp-card-clickable" data-href="{{ route('bendahara.tunggakan.index') }}">
            <div class="d-flex align-items-center gap-2 mb-3">
                <span class="kp-kpi-icon is-red"><i class="fa-solid fa-triangle-exclamation"></i></span>
                <span class="kp-kpi-label">Total Tunggakan</span>
            </div>
            <div class="kp-kpi-value font-mono-tabular mb-1">Rp {{ number_format($stats['total_tunggakan'], 0, ',', '.') }}</div>
            <div class="kp-kpi-meta">
                <span class="kp-pill {{ $stats['pelanggan_menunggak'] > 0 ? 'kp-pill-danger' : 'kp-pill-success' }}" style="font-size: 0.68rem;">
                    {{ number_format($stats['pelanggan_menunggak']) }} Pelanggan Belum Lunas
                </span>
            </div>
        </div>
    </div>
</div>

{{-- Tabel Utama: Verifikasi Setoran Tunai Cater (Klik Baris Langsung -> Verifikasi Cater Tersebut) --}}
<div class="kp-card overflow-hidden">
    <div class="p-4 d-flex flex-wrap justify-content-between align-items-center gap-2">
        <div>
            <h3 class="h6 fw-bold mb-0">Verifikasi Setoran Tunai Cater</h3>
            <div class="small" style="color: var(--kp-text-muted);">Klik baris petugas untuk membuka buku besar kewajiban per bulan, rincian pelanggan, &amp; verifikasi setoran FIFO.</div>
        </div>
        <a href="{{ route('bendahara.rekap.index') }}" class="btn btn-kp-outline btn-sm">
            <i class="fa-regular fa-file-excel me-1"></i>Buka Rekap Bulanan
        </a>
    </div>

    <div class="table-responsive">
        <table class="kp-table">
            <thead>
                <tr>
                    <th>Petugas Cater</th>
                    <th>Jalur Operasional</th>
                    <th class="text-end">Sisa Periode Ini</th>
                    <th class="text-end">Sisa Periode Lalu</th>
                    <th class="text-end">Total Belum Disetor</th>
                    <th>Status Setoran</th>
                    <th class="text-end">Aksi</th>
                </tr>
            </thead>
            <tbody>
                @forelse($catersOverview as $row)
                    @php
                        $c = $row['cater'];
                        $s = $row['summary'];
                        $init = strtoupper(mb_substr($c->name, 0, 1));
                    @endphp
                    <tr class="kp-row-clickable" data-href="{{ route('bendahara.setoran.index', ['cater' => $c->id]) }}">
                        <td>
                            <div class="d-flex align-items-center gap-2.5">
                                <div class="kp-avatar">{{ $init }}</div>
                                <div>
                                    <div class="fw-semibold">{{ $c->name }}</div>
                                    <div style="font-size: 0.74rem; color: var(--kp-text-muted);">{{ '@' . $c->username }}{{ !$c->is_active ? ' • Nonaktif' : '' }}</div>
                                </div>
                            </div>
                        </td>
                        <td>{{ !empty($row['jalur_labels']) ? implode(', ', $row['jalur_labels']) : '-' }}</td>
                        <td class="text-end font-mono-tabular">Rp {{ number_format($s['sisa_periode_ini'], 0, ',', '.') }}</td>
                        <td class="text-end font-mono-tabular {{ $s['sisa_periode_sebelumnya'] > 0 ? 'fw-bold text-danger' : '' }}">
                            Rp {{ number_format($s['sisa_periode_sebelumnya'], 0, ',', '.') }}
                            @if($s['periode_tertua_menunggak'])
                                <div style="font-size: 0.7rem;">sejak {{ $s['periode_tertua_menunggak'] }}</div>
                            @endif
                        </td>
                        <td class="text-end font-mono-tabular fw-bold" style="color: {{ $s['total_sisa_belum_disetor'] > 0 ? 'var(--kp-primary)' : 'var(--kp-text-muted)' }};">
                            Rp {{ number_format($s['total_sisa_belum_disetor'], 0, ',', '.') }}
                        </td>
                        <td>
                            @if($s['sisa_periode_sebelumnya'] > 0)
                                <span class="kp-pill kp-pill-danger">Tunggakan Lintas Periode</span>
                            @elseif($s['total_sisa_belum_disetor'] > 0)
                                <span class="kp-pill kp-pill-warning">Menunggu Setoran</span>
                            @else
                                <span class="kp-pill kp-pill-success">Sudah Lunas / Nihil</span>
                            @endif
                        </td>
                        <td class="text-end" data-no-row-click>
                            <a href="{{ route('bendahara.setoran.index', ['cater' => $c->id]) }}" class="btn {{ $s['total_sisa_belum_disetor'] > 0 ? 'btn-kp-primary' : 'btn-kp-outline' }} btn-sm py-1 px-2.5">
                                {{ $s['total_sisa_belum_disetor'] > 0 ? 'Verifikasi Setoran' : 'Detail Riwayat' }}
                            </a>
                        </td>
                    </tr>
                @empty
                    <tr><td colspan="7" class="text-center py-4" style="color: var(--kp-text-muted);">Belum ada data petugas Cater.</td></tr>
                @endforelse
            </tbody>
        </table>
    </div>
</div>
@endsection
