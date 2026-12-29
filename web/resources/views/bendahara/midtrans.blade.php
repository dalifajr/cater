@extends('bendahara.layout')

@section('title', 'Rekonsiliasi Cashless')
@section('breadcrumb', 'Rekonsiliasi Cashless')
@section('page_heading', 'Rekonsiliasi Pembayaran Cashless')
@section('page_subtitle', 'Log transaksi QRIS / Virtual Account (Portal & Aplikasi Cater), validasi SHA-512, dan sinkronisasi status')

@section('page_cta')
    <span class="kp-pill {{ $midtransConfigured ? 'kp-pill-success' : 'kp-pill-warning' }} py-1.5 px-3">
        <i class="fa-solid {{ $midtransConfigured ? 'fa-shield-halved' : 'fa-flask' }} me-1"></i>
        {{ $midtransConfigured ? ($midtransIsProduction ? 'Mode Production' : 'Sandbox API Aktif') : 'Mode Simulasi Sandbox' }}
    </span>
@endsection

@section('content')
{{-- 3 KPI Cards Persis Mockup Rekonsiliasi Midtrans --}}
<div class="row g-3 mb-4">
    <div class="col-12 col-md-4">
        <div class="kp-kpi-card kp-card-clickable" data-href="{{ route('bendahara.midtrans.index', ['status' => 'paid']) }}">
            <div class="d-flex align-items-center gap-2 mb-2">
                <span class="kp-kpi-icon is-green"><i class="fa-regular fa-circle-check"></i></span>
                <span class="kp-kpi-label">Total Terbayar (Settlement)</span>
            </div>
            <div class="kp-kpi-value font-mono-tabular">Rp {{ number_format($paidTotal, 0, ',', '.') }}</div>
            <div class="kp-kpi-meta mt-1">Otomatis tervalidasi SHA-512 &amp; masuk kas</div>
        </div>
    </div>
    <div class="col-12 col-md-4">
        <div class="kp-kpi-card kp-card-clickable" data-href="{{ route('bendahara.midtrans.index', ['status' => 'pending']) }}">
            <div class="d-flex align-items-center gap-2 mb-2">
                <span class="kp-kpi-icon is-amber"><i class="fa-regular fa-clock"></i></span>
                <span class="kp-kpi-label">Menunggu Pembayaran</span>
            </div>
            <div class="kp-kpi-value font-mono-tabular">{{ number_format($pendingCount) }} Transaksi</div>
            <div class="kp-kpi-meta mt-1">Snap QRIS / Virtual Account belum dibayar</div>
        </div>
    </div>
    <div class="col-12 col-md-4">
        <div class="kp-kpi-card kp-card-clickable" data-href="{{ route('bendahara.midtrans.index', ['status' => 'expired']) }}">
            <div class="d-flex align-items-center gap-2 mb-2">
                <span class="kp-kpi-icon is-red"><i class="fa-regular fa-circle-xmark"></i></span>
                <span class="kp-kpi-label">Kedaluwarsa / Gagal</span>
            </div>
            <div class="kp-kpi-value font-mono-tabular">{{ number_format($expiredCount) }} Transaksi</div>
            <div class="kp-kpi-meta mt-1">Tagihan tetap berstatus belum bayar</div>
        </div>
    </div>
</div>

{{-- Filter & Pencarian --}}
<div class="kp-card p-3 mb-4">
    <form method="GET" action="{{ route('bendahara.midtrans.index') }}" class="row g-2 align-items-end">
        <div class="col-12 col-md-5">
            <label class="form-label small fw-semibold mb-1">Cari Order ID / Pelanggan</label>
            <input type="text" name="q" value="{{ $search }}" class="form-control kp-input" placeholder="TT-202701-... atau 010001">
        </div>
        <div class="col-12 col-md-4">
            <label class="form-label small fw-semibold mb-1">Filter Status</label>
            <select name="status" class="form-select kp-select">
                <option value="">Semua Aktif (Sembunyikan Beralih Tunai)</option>
                <option value="paid" @selected($statusFilter === 'paid')>Settlement / Lunas</option>
                <option value="pending" @selected($statusFilter === 'pending')>Pending</option>
                <option value="expired" @selected($statusFilter === 'expired')>Kedaluwarsa / Gagal</option>
                <option value="superseded" @selected($statusFilter === 'superseded')>Dibatalkan (Beralih Tunai)</option>
                <option value="all_archive" @selected($statusFilter === 'all_archive')>Semua Termasuk Arsip</option>
            </select>
        </div>
        <div class="col-12 col-md-3 d-flex gap-2">
            <button type="submit" class="btn btn-kp-primary flex-grow-1">Filter</button>
            <a href="{{ route('bendahara.midtrans.index') }}" class="btn btn-kp-outline">Reset</a>
        </div>
    </form>
</div>

{{-- Tabel Log Transaksi & Verifikasi Webhook Midtrans --}}
<div class="kp-card overflow-hidden">
    <div class="p-4">
        <h2 class="h6 fw-bold mb-1">Log Transaksi &amp; Verifikasi Webhook Cashless</h2>
        <div class="small" style="color: var(--kp-text-muted);">Seluruh transaksi dari Portal Pelanggan Tanpa Login dilengkapi pemeriksaan SHA-512 &amp; idempotency.</div>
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
                    <th>Webhook SHA-512</th>
                    <th>Status</th>
                    <th class="text-end">Aksi</th>
                </tr>
            </thead>
            <tbody>
                @forelse($rows as $r)
                    <tr>
                        <td>
                            <div class="font-mono-tabular fw-semibold small">{{ $r->order_id }}</div>
                            <div class="small" style="color: var(--kp-text-muted); font-size: 0.73rem;">
                                @if($r->settled_at)
                                    <span class="text-success fw-medium">Dibayar {{ \Carbon\Carbon::parse($r->settled_at)->format('d M Y, H:i') }} WIB</span>
                                @else
                                    Dibuat {{ \Carbon\Carbon::parse($r->created_at)->format('d M Y, H:i') }} WIB
                                @endif
                            </div>
                        </td>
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
                        <td class="text-end">
                            <div class="d-inline-flex gap-1">
                                @if($r->transaction_status === 'pending')
                                    <form method="POST" action="{{ route('bendahara.midtrans.sync', $r->id) }}" class="m-0">
                                        @csrf
                                        <button type="submit" class="btn btn-kp-outline btn-sm py-0.5 px-2" title="Sinkronkan status ke Midtrans">
                                            <i class="fa-solid fa-arrows-rotate"></i>
                                        </button>
                                    </form>
                                @endif
                                @if($r->raw_webhook_payload)
                                    <button type="button" class="btn btn-kp-outline btn-sm py-0.5 px-2"
                                        data-payload="{{ e($r->raw_webhook_payload) }}"
                                        onclick="openWebhookModal('{{ $r->order_id }}', this.dataset.payload)"
                                        title="Lihat Log Webhook">
                                        <i class="fa-solid fa-code"></i>
                                    </button>
                                @endif
                            </div>
                        </td>
                    </tr>
                @empty
                    <tr>
                        <td colspan="8" class="text-center py-5" style="color: var(--kp-text-muted);">
                            Belum ada transaksi Cashless tercatat. Coba lakukan pembayaran dari <a href="{{ route('home') }}" style="color: var(--kp-primary);">Portal Pelanggan</a> atau aplikasi Cater.
                        </td>
                    </tr>
                @endforelse
            </tbody>
        </table>
    </div>
</div>

{{-- Modal Pratinjau Payload Webhook JSON --}}
<div class="modal fade" id="webhookPayloadModal" tabindex="-1" aria-hidden="true">
    <div class="modal-dialog modal-dialog-centered modal-lg">
        <div class="modal-content p-3">
            <div class="modal-header border-0 pb-2">
                <h5 class="modal-title fw-bold small" id="webhookModalTitle">Log Webhook Midtrans</h5>
                <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
            </div>
            <div class="modal-body pt-0">
                <pre id="webhookModalPre" class="p-3 rounded-3 font-mono-tabular small mb-0" style="background: var(--kp-surface-subtle); max-height: 60vh; overflow: auto;"></pre>
            </div>
        </div>
    </div>
</div>
@endsection

@push('scripts')
<script>
function openWebhookModal(orderId, rawJson) {
    document.getElementById('webhookModalTitle').textContent = 'Log Webhook — ' + orderId;
    try {
        document.getElementById('webhookModalPre').textContent = JSON.stringify(JSON.parse(rawJson), null, 2);
    } catch (e) {
        document.getElementById('webhookModalPre').textContent = rawJson;
    }
    window.bootstrap.Modal.getOrCreateInstance(document.getElementById('webhookPayloadModal')).show();
}
</script>
@endpush
