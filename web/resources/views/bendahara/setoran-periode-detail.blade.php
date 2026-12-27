@extends('bendahara.layout')

@section('title', 'Rincian Bulan ' . $periode . ' — ' . $cater->name)
@section('breadcrumb', 'Verifikasi Setoran / ' . $cater->name . ' / ' . $periode)
@section('page_heading', 'Rincian Pelanggan Periode ' . $periode)

@section('page_cta')
    <a href="{{ route('bendahara.setoran.index', ['cater' => $cater->id]) }}" class="btn btn-kp-outline btn-sm">
        <i class="fa-solid fa-arrow-left me-1"></i>Kembali ke Verifikasi Setoran
    </a>
@endsection

@section('content')
@if(session('receipt_pdf_url'))
    <div class="kp-banner-info mb-3 d-flex justify-content-between align-items-center flex-wrap gap-2">
        <span><i class="fa-solid fa-file-pdf me-1"></i>Kuitansi pembayaran tunai langsung siap diunduh.</span>
        <a href="{{ session('receipt_pdf_url') }}" class="btn btn-kp-primary btn-sm">Unduh Bukti PDF</a>
    </div>
@endif

{{-- Ringkasan Rekonsiliasi Bulan Ini untuk Cater Terpilih --}}
<div class="row g-3 mb-4">
    <div class="col-12 col-md-4">
        <div class="kp-kpi-card">
            <div class="kp-kpi-label">Total Diterima {{ $cater->name }} ({{ $periode }})</div>
            <div class="kp-kpi-value font-mono-tabular mt-1">Rp {{ number_format($period_summary['total_diterima_cater'], 0, ',', '.') }}</div>
            <div class="kp-kpi-meta mt-1">{{ $sudah_bayar_cater->count() }} pelanggan membayar tunai ke Cater</div>
        </div>
    </div>
    <div class="col-12 col-md-4">
        <div class="kp-kpi-card">
            <div class="kp-kpi-label">Sudah Disetor ke Bendahara</div>
            <div class="kp-kpi-value font-mono-tabular text-success mt-1">Rp {{ number_format($period_summary['total_sudah_disetor'], 0, ',', '.') }}</div>
            <div class="kp-kpi-meta mt-1">{{ $alokasi_history->count() }} alokasi setoran masuk</div>
        </div>
    </div>
    <div class="col-12 col-md-4">
        <div class="kp-kpi-card" style="{{ $period_summary['sisa_kewajiban'] > 0 ? 'border-color: rgba(220,38,38,0.45);' : '' }}">
            <div class="kp-kpi-label">Sisa Tanggungan Cater ({{ $periode }})</div>
            <div class="kp-kpi-value font-mono-tabular {{ $period_summary['sisa_kewajiban'] > 0 ? 'text-danger' : '' }} mt-1">
                Rp {{ number_format($period_summary['sisa_kewajiban'], 0, ',', '.') }}
            </div>
            <div class="kp-kpi-meta mt-1">
                Belum bayar warga: <strong>{{ $belum_bayar->count() }}</strong> &middot; Lunas kanal lain: <strong>{{ $lunas_kanal_lain->count() }}</strong>
            </div>
        </div>
    </div>
</div>

{{-- 3 Tab Rincian Pelanggan (Sudah Bayar ke Cater | Belum Bayar | Lunas Kanal Lain) --}}
<div class="kp-card overflow-hidden mb-4">
    <div class="px-4 pt-3 border-bottom" style="border-color: var(--kp-border) !important;">
        <ul class="nav nav-tabs border-0 gap-2" role="tablist">
            <li class="nav-item" role="presentation">
                <button class="nav-link active fw-semibold small" data-bs-toggle="tab" data-bs-target="#tabSudahCater" type="button">
                    Sudah Bayar ke Cater <span class="kp-pill kp-pill-primary ms-1">{{ $sudah_bayar_cater->count() }}</span>
                </button>
            </li>
            <li class="nav-item" role="presentation">
                <button class="nav-link fw-semibold small" data-bs-toggle="tab" data-bs-target="#tabBelumBayar" type="button">
                    Belum Bayar / Menunggak <span class="kp-pill kp-pill-danger ms-1">{{ $belum_bayar->count() }}</span>
                </button>
            </li>
            <li class="nav-item" role="presentation">
                <button class="nav-link fw-semibold small" data-bs-toggle="tab" data-bs-target="#tabKanalLain" type="button">
                    Lunas via Bendahara / Midtrans <span class="kp-pill kp-pill-success ms-1">{{ $lunas_kanal_lain->count() }}</span>
                </button>
            </li>
        </ul>
    </div>

    <div class="tab-content">
        {{-- TAB 1: Sudah Bayar ke Cater --}}
        <div class="tab-pane fade show active" id="tabSudahCater">
            <div class="table-responsive">
                <table class="kp-table">
                    <thead>
                        <tr>
                            <th>ID &amp; Pelanggan</th>
                            <th>No. Bukti</th>
                            <th>Tanggal Bayar</th>
                            <th class="text-end">Nominal</th>
                            <th>Status Dana</th>
                            <th class="text-end">Bukti</th>
                        </tr>
                    </thead>
                    <tbody>
                        @forelse($sudah_bayar_cater as $pay)
                            @php $pel = $pay->tagihan?->pelanggan; @endphp
                            <tr>
                                <td>
                                    <div class="font-mono-tabular fw-bold" style="color: var(--kp-primary);">{{ $pel?->nomor_id_pelanggan }}</div>
                                    <div class="small fw-semibold">{{ $pel?->nama_lengkap }}</div>
                                </td>
                                <td class="font-mono-tabular small">{{ $pay->nomor_bukti }}</td>
                                <td class="small font-mono-tabular" style="color: var(--kp-text-muted);">{{ $pay->tanggal_bayar?->format('d/m/Y H:i') }}</td>
                                <td class="text-end font-mono-tabular fw-bold">Rp {{ number_format($pay->nominal_bayar, 0, ',', '.') }}</td>
                                <td>
                                    <span class="kp-pill {{ $pay->status_dana === 'masuk_kas' ? 'kp-pill-success' : 'kp-pill-warning' }}">
                                        {{ $pay->status_dana === 'masuk_kas' ? 'Masuk Kas' : 'Di Tangan Cater' }}
                                    </span>
                                </td>
                                <td class="text-end">
                                    @if($pay->tagihan)
                                        <a href="{{ route('bendahara.tagihan.pdf', $pay->tagihan) }}" class="btn btn-kp-outline btn-sm py-1 px-2">PDF</a>
                                    @endif
                                </td>
                            </tr>
                        @empty
                            <tr><td colspan="6" class="text-center py-4" style="color: var(--kp-text-muted);">Belum ada pelanggan yang membayar tunai ke Cater pada periode {{ $periode }}.</td></tr>
                        @endforelse
                    </tbody>
                </table>
            </div>
        </div>

        {{-- TAB 2: Belum Bayar (dengan Modal Bayar Tunai Langsung Bendahara!) --}}
        <div class="tab-pane fade" id="tabBelumBayar">
            <div class="table-responsive">
                <table class="kp-table">
                    <thead>
                        <tr>
                            <th>ID &amp; Pelanggan</th>
                            <th>Alamat</th>
                            <th>Pemakaian</th>
                            <th class="text-end">Total Tagihan</th>
                            <th>Jatuh Tempo</th>
                            <th class="text-end">Aksi</th>
                        </tr>
                    </thead>
                    <tbody>
                        @forelse($belum_bayar as $t)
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
                                <td>
                                    <div class="font-mono-tabular fw-bold" style="color: var(--kp-primary);">{{ $t->pelanggan?->nomor_id_pelanggan }}</div>
                                    <div class="small fw-semibold">{{ $t->pelanggan?->nama_lengkap }}</div>
                                </td>
                                <td class="small" style="color: var(--kp-text-secondary);">{{ $t->pelanggan?->alamat }}</td>
                                <td class="font-mono-tabular">{{ $t->pemakaian_m3 }} m³</td>
                                <td class="text-end font-mono-tabular fw-bold text-danger">Rp {{ number_format($t->total_tagihan, 0, ',', '.') }}</td>
                                <td class="small font-mono-tabular" style="color: var(--kp-text-muted);">{{ $t->jatuh_tempo?->format('d/m/Y') ?? '-' }}</td>
                                <td class="text-end" data-no-row-click>
                                    <button type="button" class="btn btn-kp-primary btn-sm py-1 px-2.5" data-open-direct-pay="{{ $payModalJson }}">
                                        Catat Bayar Tunai
                                    </button>
                                </td>
                            </tr>
                        @empty
                            <tr><td colspan="6" class="text-center py-4 text-success fw-semibold">Seluruh tagihan terbit periode {{ $periode }} pada jalur ini sudah dibayar!</td></tr>
                        @endforelse
                    </tbody>
                </table>
            </div>
        </div>

        {{-- TAB 3: Lunas via Bendahara / Midtrans --}}
        <div class="tab-pane fade" id="tabKanalLain">
            <div class="table-responsive">
                <table class="kp-table">
                    <thead>
                        <tr>
                            <th>ID &amp; Pelanggan</th>
                            <th>Kanal Bayar</th>
                            <th>No. Bukti</th>
                            <th class="text-end">Total Tagihan</th>
                            <th>Status</th>
                        </tr>
                    </thead>
                    <tbody>
                        @forelse($lunas_kanal_lain as $t)
                            @php $pay = $t->pembayaran->first(); @endphp
                            <tr>
                                <td>
                                    <div class="font-mono-tabular fw-bold" style="color: var(--kp-primary);">{{ $t->pelanggan?->nomor_id_pelanggan }}</div>
                                    <div class="small fw-semibold">{{ $t->pelanggan?->nama_lengkap }}</div>
                                </td>
                                <td>{{ strtoupper(str_replace('_', ' ', $pay?->kanal_bayar ?? '-')) }}</td>
                                <td class="font-mono-tabular small">{{ $pay?->nomor_bukti ?? '-' }}</td>
                                <td class="text-end font-mono-tabular fw-bold">Rp {{ number_format($t->total_tagihan, 0, ',', '.') }}</td>
                                <td><span class="kp-pill kp-pill-success">{{ ucfirst(str_replace('_', ' ', $t->status)) }}</span></td>
                            </tr>
                        @empty
                            <tr><td colspan="5" class="text-center py-4" style="color: var(--kp-text-muted);">Belum ada pembayaran melalui kantor Bendahara atau Midtrans untuk jalur ini di periode {{ $periode }}.</td></tr>
                        @endforelse
                    </tbody>
                </table>
            </div>
        </div>
    </div>
</div>

{{-- Riwayat Alokasi Setoran yang Mengalir ke Bulan Ini --}}
@if($alokasi_history->isNotEmpty())
<div class="kp-card overflow-hidden">
    <div class="p-4">
        <h3 class="h6 fw-bold mb-0">Riwayat Alokasi Setoran Masuk ke Periode {{ $periode }}</h3>
    </div>
    <div class="table-responsive">
        <table class="kp-table">
            <thead>
                <tr>
                    <th>Kode Setoran</th>
                    <th>Tanggal Serah Terima</th>
                    <th>Bendahara Verifikator</th>
                    <th class="text-end">Dialokasikan ke {{ $periode }}</th>
                    <th>Status Periode</th>
                </tr>
            </thead>
            <tbody>
                @foreach($alokasi_history as $al)
                    <tr>
                        <td class="font-mono-tabular fw-bold">{{ $al->setoran?->kode_setoran }}</td>
                        <td class="small font-mono-tabular">{{ $al->setoran?->tanggal_serah_terima?->format('d M Y, H:i') }} WIB</td>
                        <td>{{ $al->setoran?->bendahara?->name ?? 'Bendahara' }}</td>
                        <td class="text-end font-mono-tabular fw-bold text-success">Rp {{ number_format($al->nominal_dialokasikan, 0, ',', '.') }}</td>
                        <td>
                            <span class="kp-pill {{ $al->status_periode_sesudah === 'lunas' ? 'kp-pill-success' : 'kp-pill-warning' }}">
                                {{ ucfirst($al->status_periode_sesudah) }}
                            </span>
                        </td>
                    </tr>
                @endforeach
            </tbody>
        </table>
    </div>
</div>
@endif

@include('bendahara.partials.direct-pay-modal')
@endsection
