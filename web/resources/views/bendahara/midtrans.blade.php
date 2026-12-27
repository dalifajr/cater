@extends('bendahara.layout')

@section('title', 'Rekonsiliasi Midtrans')
@section('breadcrumb', 'Rekonsiliasi Midtrans')
@section('page_heading', 'Rekonsiliasi Pembayaran Digital (Midtrans)')

@section('page_cta')
    <span class="kp-pill kp-pill-warning py-1.5 px-3">
        <i class="fa-solid fa-flask me-1"></i>Mode Sandbox
    </span>
@endsection

@section('content')
{{-- 3 KPI Cards Persis Mockup Rekonsiliasi Midtrans --}}
<div class="row g-3 mb-4">
    <div class="col-12 col-md-4">
        <div class="kp-kpi-card">
            <div class="d-flex align-items-center gap-2 mb-2">
                <span class="kp-kpi-icon is-green"><i class="fa-regular fa-circle-check"></i></span>
                <span class="kp-kpi-label">Total Terbayar (Settlement)</span>
            </div>
            <div class="kp-kpi-value font-mono-tabular">Rp {{ number_format($paidTotal, 0, ',', '.') }}</div>
            <div class="kp-kpi-meta mt-1">Otomatis tervalidasi SHA-512 &amp; masuk kas</div>
        </div>
    </div>
    <div class="col-12 col-md-4">
        <div class="kp-kpi-card">
            <div class="d-flex align-items-center gap-2 mb-2">
                <span class="kp-kpi-icon is-amber"><i class="fa-regular fa-clock"></i></span>
                <span class="kp-kpi-label">Menunggu Pembayaran</span>
            </div>
            <div class="kp-kpi-value font-mono-tabular">{{ number_format($pendingCount) }} Transaksi</div>
            <div class="kp-kpi-meta mt-1">Snap QRIS / Virtual Account belum dibayar</div>
        </div>
    </div>
    <div class="col-12 col-md-4">
        <div class="kp-kpi-card">
            <div class="d-flex align-items-center gap-2 mb-2">
                <span class="kp-kpi-icon is-red"><i class="fa-regular fa-circle-xmark"></i></span>
                <span class="kp-kpi-label">Kedaluwarsa / Gagal</span>
            </div>
            <div class="kp-kpi-value font-mono-tabular">{{ number_format($expiredCount) }} Transaksi</div>
            <div class="kp-kpi-meta mt-1">Tagihan tetap berstatus belum bayar</div>
        </div>
    </div>
</div>

{{-- Tabel Log Transaksi & Verifikasi Webhook Midtrans --}}
<div class="kp-card overflow-hidden">
    <div class="p-4">
        <h2 class="h6 fw-bold mb-1">Log Transaksi &amp; Verifikasi Webhook Midtrans</h2>
        <div class="small" style="color: var(--kp-text-muted);">Transaksi nontunai dari Portal Pelanggan Tanpa Login (Midtrans Snap Sandbox akan diaktifkan pada Iterasi 3).</div>
    </div>
    <div class="table-responsive">
        <table class="kp-table">
            <thead>
                <tr>
                    <th>Order ID</th>
                    <th>Pelanggan</th>
                    <th>Periode</th>
                    <th>Kanal</th>
                    <th class="text-end">Nominal</th>
                    <th>Webhook Signature</th>
                    <th>Status</th>
                </tr>
            </thead>
            <tbody>
                @forelse($rows as $r)
                    <tr>
                        <td class="font-mono-tabular fw-semibold small">{{ $r->order_id }}</td>
                        <td>
                            <div class="font-mono-tabular small fw-bold" style="color: var(--kp-primary);">{{ $r->nomor_id_pelanggan }}</div>
                            <div class="small">{{ $r->nama_lengkap }}</div>
                        </td>
                        <td class="font-mono-tabular">{{ $r->periode }}</td>
                        <td>{{ strtoupper($r->payment_type ?: 'SNAP') }}</td>
                        <td class="text-end font-mono-tabular fw-bold">Rp {{ number_format($r->gross_amount, 0, ',', '.') }}</td>
                        <td>
                            <span class="kp-pill {{ $r->signature_verified ? 'kp-pill-success' : 'kp-pill-neutral' }}">
                                {{ $r->signature_verified ? 'Signature Valid' : 'Menunggu Webhook' }}
                            </span>
                        </td>
                        <td>
                            <span class="kp-pill {{ in_array($r->transaction_status, ['settlement', 'capture']) ? 'kp-pill-success' : ($r->transaction_status === 'pending' ? 'kp-pill-warning' : 'kp-pill-danger') }}">
                                {{ strtoupper($r->transaction_status) }}
                            </span>
                        </td>
                    </tr>
                @empty
                    <tr>
                        <td colspan="7" class="text-center py-5" style="color: var(--kp-text-muted);">
                            Belum ada transaksi Midtrans Sandbox tercatat. Integrasi live Midtrans Snap Portal Pelanggan akan diaktifkan pada Iterasi 3.
                        </td>
                    </tr>
                @endforelse
            </tbody>
        </table>
    </div>
</div>
@endsection
