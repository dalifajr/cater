@extends('bendahara.layout')

@section('title', 'Tunggakan & Bayar Langsung')
@section('breadcrumb', 'Tunggakan')
@section('page_heading', 'Pengelolaan Tunggakan & Bayar Langsung')

@section('content')
@if(session('receipt_pdf_url'))
    <div class="kp-banner-info mb-3 d-flex justify-content-between align-items-center flex-wrap gap-2">
        <span><i class="fa-solid fa-file-pdf me-1"></i>Pembayaran tersimpan LUNAS &amp; MASUK KAS. Kuitansi PDF siap diunduh.</span>
        <a href="{{ session('receipt_pdf_url') }}" class="btn btn-kp-primary btn-sm">Unduh Bukti PDF</a>
    </div>
@endif

{{-- 3 KPI Cards Persis Mockup Tunggakan --}}
<div class="row g-3 mb-4">
    <div class="col-12 col-md-4">
        <div class="kp-kpi-card">
            <div class="d-flex align-items-center gap-2 mb-2">
                <span class="kp-kpi-icon is-red"><i class="fa-solid fa-circle-dollar-to-slot"></i></span>
                <span class="kp-kpi-label">Total Tunggakan</span>
            </div>
            <div class="kp-kpi-value font-mono-tabular">Rp {{ number_format($totalTunggakan, 0, ',', '.') }}</div>
            <div class="kp-kpi-meta mt-1">Akumulasi seluruh tagihan belum lunas</div>
        </div>
    </div>
    <div class="col-12 col-md-4">
        <div class="kp-kpi-card">
            <div class="d-flex align-items-center gap-2 mb-2">
                <span class="kp-kpi-icon is-amber"><i class="fa-solid fa-users"></i></span>
                <span class="kp-kpi-label">Pelanggan Menunggak</span>
            </div>
            <div class="kp-kpi-value font-mono-tabular">{{ number_format($pelangganMenunggak) }} Pelanggan</div>
            <div class="kp-kpi-meta mt-1">Memiliki minimal 1 tagihan belum bayar</div>
        </div>
    </div>
    <div class="col-12 col-md-4">
        <div class="kp-kpi-card">
            <div class="d-flex align-items-center gap-2 mb-2">
                <span class="kp-kpi-icon is-red"><i class="fa-regular fa-calendar-xmark"></i></span>
                <span class="kp-kpi-label">Tunggakan &ge; 2 Bulan</span>
            </div>
            <div class="kp-kpi-value font-mono-tabular">{{ number_format($tunggakanLebih2) }} Pelanggan</div>
            <div class="kp-kpi-meta mt-1">Perlu penagihan prioritas</div>
        </div>
    </div>
</div>

{{-- Filter Bar --}}
<div class="kp-card p-3 mb-3">
    <form method="GET" action="{{ route('bendahara.tunggakan.index') }}" class="d-flex flex-wrap align-items-center gap-2">
        <div class="flex-grow-1" style="min-width: 200px;">
            <input type="text" name="q" value="{{ $search }}" class="form-control kp-input" placeholder="Cari ID (010001) atau nama pelanggan...">
        </div>
        <select name="jalur_id" class="form-select kp-select" style="width: auto; min-width: 150px;" onchange="this.form.submit()">
            <option value="">Semua Jalur</option>
            @foreach($jalurs as $j)
                <option value="{{ $j->id }}" @selected($jalurId == $j->id)>{{ $j->nama_jalur }} (Jalur {{ $j->kode_jalur }})</option>
            @endforeach
        </select>
        <select name="periode" class="form-select kp-select" style="width: auto; min-width: 140px;" onchange="this.form.submit()">
            <option value="">Semua Periode</option>
            @foreach($periodes as $pr)
                <option value="{{ $pr }}" @selected($periodeFilter === $pr)>{{ $pr }}</option>
            @endforeach
        </select>
        <button type="submit" class="btn btn-kp-outline">Filter</button>
    </form>
</div>

{{-- Tabel Daftar Tagihan Belum Lunas (Klik Baris -> Modal Catat Bayar Tunai Langsung) --}}
<div class="kp-card overflow-hidden">
    <div class="px-4 py-3 d-flex justify-content-between align-items-center flex-wrap gap-2">
        <div>
            <h2 class="h6 fw-bold mb-0">Daftar Tagihan Belum Lunas</h2>
            <div class="small" style="color: var(--kp-text-muted);">Klik baris pelanggan untuk langsung mencatat pembayaran tunai di kantor Bendahara.</div>
        </div>
        <span class="kp-pill kp-pill-danger font-mono-tabular">{{ number_format($tagihanList->total()) }} Tagihan</span>
    </div>
    <div class="table-responsive">
        <table class="kp-table">
            <thead>
                <tr>
                    <th>ID Pelanggan</th>
                    <th>Nama Pelanggan</th>
                    <th>Jalur</th>
                    <th>Periode</th>
                    <th>Pemakaian</th>
                    <th class="text-end">Total Tagihan</th>
                    <th>Status</th>
                    <th class="text-end">Aksi</th>
                </tr>
            </thead>
            <tbody>
                @forelse($tagihanList as $t)
                    @php
                        $payModalJson = json_encode([
                            'id' => $t->id,
                            'id_nama' => ($t->pelanggan?->nomor_id_pelanggan ?? '-') . ' • ' . ($t->pelanggan?->nama_lengkap ?? '-') . ' (Jalur ' . ($t->pelanggan?->jalur?->kode_jalur ?? '-') . ')',
                            'periode' => $t->periode,
                            'rincian' => 'Pemakaian ' . $t->pemakaian_m3 . ' m³ + Abodemen Rp ' . number_format($t->biaya_abodemen, 0, ',', '.'),
                            'total' => (int) $t->total_tagihan,
                            'pay_url' => route('bendahara.tunggakan.pay', $t),
                        ]);
                    @endphp
                    <tr class="kp-row-clickable" data-open-direct-pay="{{ $payModalJson }}">
                        <td class="font-mono-tabular fw-bold" style="color: var(--kp-primary);">{{ $t->pelanggan?->nomor_id_pelanggan }}</td>
                        <td class="fw-semibold">{{ $t->pelanggan?->nama_lengkap }}</td>
                        <td>{{ $t->pelanggan?->jalur?->nama_jalur ?? ('Jalur ' . ($t->pelanggan?->jalur?->kode_jalur ?? '-')) }}</td>
                        <td>
                            <div class="font-mono-tabular fw-semibold">{{ $t->periode }}</div>
                            @if($t->jatuh_tempo)
                                <div style="font-size: 0.72rem; color: var(--kp-text-muted);">Tempo {{ $t->jatuh_tempo->format('d M Y') }}</div>
                            @endif
                        </td>
                        <td class="font-mono-tabular">{{ $t->pemakaian_m3 }} m³</td>
                        <td class="text-end font-mono-tabular fw-bold text-danger">Rp {{ number_format($t->total_tagihan, 0, ',', '.') }}</td>
                        <td><span class="kp-pill kp-pill-danger">Belum Lunas</span></td>
                        <td class="text-end text-nowrap" data-no-row-click>
                            <button type="button" class="btn btn-kp-primary btn-sm py-1 px-2.5" data-open-direct-pay="{{ $payModalJson }}">
                                Catat Bayar Tunai
                            </button>
                        </td>
                    </tr>
                @empty
                    <tr><td colspan="8" class="text-center py-5 text-success fw-semibold">Tidak ada tagihan menunggak yang cocok dengan filter.</td></tr>
                @endforelse
            </tbody>
        </table>
    </div>
    <div class="px-4 py-3 border-top d-flex justify-content-between align-items-center flex-wrap gap-2" style="border-color: var(--kp-border) !important;">
        <div class="small" style="color: var(--kp-text-muted);">
            Menampilkan {{ $tagihanList->firstItem() ?? 0 }}–{{ $tagihanList->lastItem() ?? 0 }} dari {{ $tagihanList->total() }} tagihan
        </div>
        {{ $tagihanList->links('pagination::bootstrap-5') }}
    </div>
</div>

@include('bendahara.partials.direct-pay-modal')
@endsection
