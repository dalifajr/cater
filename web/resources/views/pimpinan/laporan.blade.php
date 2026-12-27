@extends('pimpinan.layout')

@section('title', 'Laporan Strategis')
@section('breadcrumb', 'Laporan Strategis')
@section('page_heading', 'Laporan Strategis Pimpinan')
@section('page_subtitle', 'Analisis kinerja penerimaan tunai vs digital Midtrans, pemakaian air, dan kolektibilitas per jalur')

@section('page_cta')
    <a href="{{ route('pimpinan.laporan.export.excel', ['periode' => $selectedPeriode, 'jalur_id' => $selectedJalurId]) }}" class="btn btn-kp-outline btn-sm">
        <i class="fa-regular fa-file-excel me-1 text-success"></i>Ekspor Excel (.xlsx)
    </a>
    <a href="{{ route('pimpinan.laporan.export.pdf', ['periode' => $selectedPeriode, 'jalur_id' => $selectedJalurId]) }}" class="btn btn-kp-primary btn-sm">
        <i class="fa-regular fa-file-pdf me-1"></i>Unduh Laporan PDF
    </a>
@endsection

@section('content')
{{-- Filter Periode & Jalur --}}
<div class="kp-card p-3 mb-4">
    <form method="GET" action="{{ route('pimpinan.laporan.index') }}" class="row g-2 align-items-end">
        <div class="col-12 col-md-4">
            <label class="form-label small fw-semibold mb-1">Periode Tagihan</label>
            <select name="periode" class="form-select kp-select">
                @if(!$periods->contains($selectedPeriode))
                    <option value="{{ $selectedPeriode }}" selected>{{ $selectedPeriode }} (Tanpa Data)</option>
                @endif
                @foreach($periods as $p)
                    <option value="{{ $p }}" @selected($p === $selectedPeriode)>{{ $p }}</option>
                @endforeach
            </select>
        </div>
        <div class="col-12 col-md-4">
            <label class="form-label small fw-semibold mb-1">Filter Jalur</label>
            <select name="jalur_id" class="form-select kp-select">
                <option value="">Semua Jalur ({{ $jalurs->count() }} Area)</option>
                @foreach($jalurs as $j)
                    <option value="{{ $j->id }}" @selected((int)$selectedJalurId === (int)$j->id)>{{ $j->nama_jalur }} (Kode {{ $j->kode_jalur }})</option>
                @endforeach
            </select>
        </div>
        <div class="col-12 col-md-4 d-flex gap-2">
            <button type="submit" class="btn btn-kp-primary">
                <i class="fa-solid fa-filter me-1"></i>Terapkan Filter
            </button>
            <a href="{{ route('pimpinan.laporan.index') }}" class="btn btn-kp-outline">Reset</a>
        </div>
    </form>
</div>

@if($isEmptyPeriod)
    <div class="kp-banner-warning mb-4 d-flex align-items-center gap-2">
        <i class="fa-solid fa-circle-info"></i>
        <span>
            Belum terdapat tagihan terbit pada periode <strong class="font-mono-tabular">{{ $selectedPeriode }}</strong>. Seluruh metrik ditampilkan bernilai 0 dengan aman.
        </span>
    </div>
@endif

{{-- 4 KPI Strategis --}}
<div class="row g-3 mb-4">
    <div class="col-12 col-sm-6 col-xl-3">
        <div class="kp-kpi-card">
            <div class="kp-kpi-label mb-1">Total Tagihan Terbit</div>
            <div class="kp-kpi-value font-mono-tabular">Rp {{ number_format($totals['total_tagihan'], 0, ',', '.') }}</div>
            <div class="kp-kpi-meta mt-1">{{ number_format($totals['volume_m3']) }} m³ &middot; {{ number_format($totals['jumlah_tagihan']) }} tagihan</div>
        </div>
    </div>
    <div class="col-12 col-sm-6 col-xl-3">
        <div class="kp-kpi-card">
            <div class="kp-kpi-label mb-1">Realisasi Tunai (Cater + Kantor)</div>
            <div class="kp-kpi-value font-mono-tabular">Rp {{ number_format($totals['tunai_cater'] + $totals['tunai_bendahara'], 0, ',', '.') }}</div>
            <div class="kp-kpi-meta mt-1">Cater Rp {{ number_format($totals['tunai_cater'], 0, ',', '.') }} &middot; Kantor Rp {{ number_format($totals['tunai_bendahara'], 0, ',', '.') }}</div>
        </div>
    </div>
    <div class="col-12 col-sm-6 col-xl-3">
        <div class="kp-kpi-card">
            <div class="kp-kpi-label mb-1">Realisasi Digital (Midtrans)</div>
            <div class="kp-kpi-value font-mono-tabular text-success">Rp {{ number_format($totals['digital_midtrans'], 0, ',', '.') }}</div>
            <div class="kp-kpi-meta mt-1">{{ number_format($midtransSettlementCount) }} transaksi settlement SHA-512</div>
        </div>
    </div>
    <div class="col-12 col-sm-6 col-xl-3">
        <div class="kp-kpi-card">
            <div class="kp-kpi-label mb-1">Kolektibilitas &amp; Sisa Piutang</div>
            <div class="kp-kpi-value font-mono-tabular">{{ number_format($totals['kolektibilitas_pct'], 1) }}%</div>
            <div class="kp-kpi-meta mt-1">Tunggakan periode ini: Rp {{ number_format($totals['sisa_tunggakan'], 0, ',', '.') }}</div>
        </div>
    </div>
</div>

{{-- Tabel Rincian per Jalur --}}
<div class="kp-card overflow-hidden">
    <div class="p-4">
        <h2 class="h6 fw-bold mb-0">Rincian Kinerja Penagihan per Jalur ({{ $selectedPeriode }})</h2>
    </div>
    <div class="table-responsive">
        <table class="kp-table">
            <thead>
                <tr>
                    <th>Jalur</th>
                    <th class="text-end">Pelanggan</th>
                    <th class="text-end">Volume (m³)</th>
                    <th class="text-end">Tagihan Terbit</th>
                    <th class="text-end">Tunai Cater</th>
                    <th class="text-end">Tunai Kantor</th>
                    <th class="text-end">Midtrans</th>
                    <th class="text-end">Sisa Tunggakan</th>
                    <th class="text-end">Kolektibilitas</th>
                </tr>
            </thead>
            <tbody>
                @foreach($rows as $r)
                    <tr>
                        <td>
                            <div class="fw-bold">{{ $r['nama_jalur'] }}</div>
                            <div class="small font-mono-tabular" style="color: var(--kp-text-muted);">Kode {{ $r['kode_jalur'] }}</div>
                        </td>
                        <td class="text-end font-mono-tabular">{{ number_format($r['pelanggan_aktif']) }}</td>
                        <td class="text-end font-mono-tabular">{{ number_format($r['volume_m3']) }}</td>
                        <td class="text-end font-mono-tabular fw-semibold">Rp {{ number_format($r['total_tagihan'], 0, ',', '.') }}</td>
                        <td class="text-end font-mono-tabular">Rp {{ number_format($r['tunai_cater'], 0, ',', '.') }}</td>
                        <td class="text-end font-mono-tabular">Rp {{ number_format($r['tunai_bendahara'], 0, ',', '.') }}</td>
                        <td class="text-end font-mono-tabular text-success fw-semibold">Rp {{ number_format($r['digital_midtrans'], 0, ',', '.') }}</td>
                        <td class="text-end font-mono-tabular text-danger">Rp {{ number_format($r['sisa_tunggakan'], 0, ',', '.') }}</td>
                        <td class="text-end font-mono-tabular fw-bold">
                            <span class="kp-pill {{ $r['kolektibilitas_pct'] >= 80 ? 'kp-pill-success' : ($r['kolektibilitas_pct'] >= 40 ? 'kp-pill-warning' : 'kp-pill-neutral') }}">
                                {{ number_format($r['kolektibilitas_pct'], 1) }}%
                            </span>
                        </td>
                    </tr>
                @endforeach
            </tbody>
            <tfoot>
                <tr style="background: var(--kp-surface-subtle); font-weight: 700;">
                    <td class="p-3">TOTAL KESELURUHAN</td>
                    <td class="text-end font-mono-tabular p-3">{{ number_format($totals['pelanggan_aktif']) }}</td>
                    <td class="text-end font-mono-tabular p-3">{{ number_format($totals['volume_m3']) }}</td>
                    <td class="text-end font-mono-tabular p-3">Rp {{ number_format($totals['total_tagihan'], 0, ',', '.') }}</td>
                    <td class="text-end font-mono-tabular p-3">Rp {{ number_format($totals['tunai_cater'], 0, ',', '.') }}</td>
                    <td class="text-end font-mono-tabular p-3">Rp {{ number_format($totals['tunai_bendahara'], 0, ',', '.') }}</td>
                    <td class="text-end font-mono-tabular p-3 text-success">Rp {{ number_format($totals['digital_midtrans'], 0, ',', '.') }}</td>
                    <td class="text-end font-mono-tabular p-3 text-danger">Rp {{ number_format($totals['sisa_tunggakan'], 0, ',', '.') }}</td>
                    <td class="text-end font-mono-tabular p-3">{{ number_format($totals['kolektibilitas_pct'], 1) }}%</td>
                </tr>
            </tfoot>
        </table>
    </div>
</div>
@endsection
