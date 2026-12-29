@extends('bendahara.layout')

@section('title', 'Rekap Keuangan Bulanan')
@section('breadcrumb', 'Rekap Bulanan')
@section('page_heading', 'Rekapitulasi Keuangan Bulanan')

@section('page_cta')
    <a href="{{ route('bendahara.rekap.export.excel', ['periode' => $periode]) }}" class="btn btn-kp-outline btn-sm">
        <i class="fa-regular fa-file-excel me-1 text-success"></i>Ekspor Excel
    </a>
    <a href="{{ route('bendahara.rekap.export.pdf', ['periode' => $periode]) }}" class="btn btn-kp-primary btn-sm">
        <i class="fa-regular fa-file-pdf me-1"></i>Unduh Laporan PDF
    </a>
@endsection

@section('content')
{{-- Pemilih Periode --}}
<div class="kp-card p-3 mb-4 d-flex flex-wrap justify-content-between align-items-center gap-2">
    <form method="GET" action="{{ route('bendahara.rekap.index') }}" class="d-flex align-items-center gap-2">
        <label class="small fw-semibold mb-0" for="rekapPeriodeSel">Periode Laporan:</label>
        <select id="rekapPeriodeSel" name="periode" class="form-select kp-select font-mono-tabular" style="width: auto;" onchange="this.form.submit()">
            @foreach($availablePeriods as $pr)
                <option value="{{ $pr }}" @selected($pr === $periode)>{{ $pr }}</option>
            @endforeach
            @if(!$availablePeriods->contains($periode))
                <option value="{{ $periode }}" selected>{{ $periode }}</option>
            @endif
        </select>
    </form>
    <div class="small" style="color: var(--kp-text-muted);">
        Penerimaan Tunai Riil (Cash-Basis Alokasi FIFO + Kantor): <strong class="font-mono-tabular text-success">Rp {{ number_format($totals['tunai_riil_cash_basis'], 0, ',', '.') }}</strong>
    </div>
</div>

{{-- 4 KPI Cards Persis Mockup Rekap Bulanan --}}
<div class="row g-3 mb-4">
    <div class="col-6 col-xl-3">
        <div class="kp-kpi-card">
            <div class="kp-kpi-label">Total Tagihan Terbit</div>
            <div class="kp-kpi-value font-mono-tabular mt-1">Rp {{ number_format($totals['total_tagihan'], 0, ',', '.') }}</div>
            <div class="kp-kpi-meta mt-1 font-mono-tabular">{{ number_format($totals['tercatat']) }} / {{ number_format($totals['pelanggan_aktif']) }} tercatat</div>
        </div>
    </div>
    <div class="col-6 col-xl-3">
        <div class="kp-kpi-card">
            <div class="kp-kpi-label">Penerimaan Tunai Masuk Kas</div>
            <div class="kp-kpi-value font-mono-tabular text-success mt-1">Rp {{ number_format($totals['tunai_riil_cash_basis'], 0, ',', '.') }}</div>
            <div class="kp-kpi-meta mt-1 font-mono-tabular">Di tangan Cater: Rp {{ number_format($totals['tunai_di_cater'], 0, ',', '.') }}</div>
        </div>
    </div>
    <div class="col-6 col-xl-3">
        <div class="kp-kpi-card">
            <div class="kp-kpi-label">Penerimaan Cashless</div>
            <div class="kp-kpi-value font-mono-tabular mt-1" style="color: var(--kp-primary);">Rp {{ number_format($totals['midtrans_masuk_kas'], 0, ',', '.') }}</div>
            <div class="kp-kpi-meta mt-1">Settlement otomatis (Nontunai)</div>
        </div>
    </div>
    <div class="col-6 col-xl-3">
        <div class="kp-kpi-card">
            <div class="kp-kpi-label">Sisa Piutang Warga</div>
            <div class="kp-kpi-value font-mono-tabular text-danger mt-1">Rp {{ number_format($totals['sisa_piutang'], 0, ',', '.') }}</div>
            <div class="kp-kpi-meta mt-1">Tagihan belum bayar periode {{ $periode }}</div>
        </div>
    </div>
</div>

{{-- Tabel Ringkasan Rekap per Jalur Operasional --}}
<div class="kp-card overflow-hidden">
    <div class="p-4">
        <h2 class="h6 fw-bold mb-0">Ringkasan Rekap per Jalur Operasional &mdash; Periode {{ $periode }}</h2>
    </div>
    <div class="table-responsive">
        <table class="kp-table">
            <thead>
                <tr>
                    <th>Jalur Operasional</th>
                    <th>Petugas Cater</th>
                    <th class="text-end">Tercatat</th>
                    <th class="text-end">Tagihan Terbit</th>
                    <th class="text-end">Tunai Masuk Kas</th>
                    <th class="text-end">Di Tangan Cater</th>
                    <th class="text-end">Cashless</th>
                    <th class="text-end">Sisa Piutang</th>
                </tr>
            </thead>
            <tbody>
                @foreach($perJalur as $j)
                    <tr>
                        <td class="fw-semibold">Jalur {{ $j['kode_jalur'] }} &middot; {{ $j['nama_jalur'] }}</td>
                        <td>{{ $j['cater_nama'] }}</td>
                        <td class="text-end font-mono-tabular">{{ $j['tercatat'] }} / {{ $j['pelanggan_aktif'] }}</td>
                        <td class="text-end font-mono-tabular">Rp {{ number_format($j['total_tagihan'], 0, ',', '.') }}</td>
                        <td class="text-end font-mono-tabular text-success fw-semibold">Rp {{ number_format($j['tunai_masuk_kas'], 0, ',', '.') }}</td>
                        <td class="text-end font-mono-tabular" style="color: var(--kp-warning);">Rp {{ number_format($j['tunai_di_cater'], 0, ',', '.') }}</td>
                        <td class="text-end font-mono-tabular" style="color: var(--kp-primary);">Rp {{ number_format($j['midtrans_masuk_kas'], 0, ',', '.') }}</td>
                        <td class="text-end font-mono-tabular text-danger fw-semibold">Rp {{ number_format($j['sisa_piutang'], 0, ',', '.') }}</td>
                    </tr>
                @endforeach
            </tbody>
            <tfoot>
                <tr style="background: var(--kp-surface-subtle);">
                    <th colspan="2" class="px-3 py-3">TOTAL KESELURUHAN</th>
                    <th class="text-end px-3 font-mono-tabular">{{ $totals['tercatat'] }} / {{ $totals['pelanggan_aktif'] }}</th>
                    <th class="text-end px-3 font-mono-tabular">Rp {{ number_format($totals['total_tagihan'], 0, ',', '.') }}</th>
                    <th class="text-end px-3 font-mono-tabular text-success">Rp {{ number_format($totals['tunai_masuk_kas'], 0, ',', '.') }}</th>
                    <th class="text-end px-3 font-mono-tabular" style="color: var(--kp-warning);">Rp {{ number_format($totals['tunai_di_cater'], 0, ',', '.') }}</th>
                    <th class="text-end px-3 font-mono-tabular" style="color: var(--kp-primary);">Rp {{ number_format($totals['midtrans_masuk_kas'], 0, ',', '.') }}</th>
                    <th class="text-end px-3 font-mono-tabular text-danger">Rp {{ number_format($totals['sisa_piutang'], 0, ',', '.') }}</th>
                </tr>
            </tfoot>
        </table>
    </div>
</div>
@endsection
