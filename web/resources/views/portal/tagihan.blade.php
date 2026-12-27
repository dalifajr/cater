@extends('layouts.app')

@section('title', 'Cek Tagihan Pelanggan')
@section('no_sidebar', true)

@section('portal_header')
<header class="kp-portal-nav d-flex align-items-center">
    <div class="container d-flex align-items-center justify-content-between gap-3">
        <a href="{{ route('home') }}" class="d-flex align-items-center gap-2 text-decoration-none">
            <img src="{{ asset('images/logo-tirta-tama.png') }}" alt="Logo KP-SPAMS Tirta Tama" width="34" height="34" style="border-radius: 50%; object-fit: cover; flex-shrink: 0;">
            <div>
                <div class="kp-brand-title">KP-SPAMS Tirta Tama</div>
                <div class="kp-brand-sub">Portal Pelanggan</div>
            </div>
        </a>

        <nav class="d-none d-md-flex align-items-center gap-2">
            <a href="{{ route('home') }}" class="kp-portal-link">Beranda</a>
            <a href="{{ route('portal.check') }}" class="kp-portal-link active">Cek Tagihan</a>
            <a href="{{ route('portal.panduan') }}" class="kp-portal-link">Panduan Pembayaran</a>
            <a href="{{ route('portal.kontak') }}" class="kp-portal-link">Kontak</a>
        </nav>

        <div class="d-flex align-items-center gap-2">
            <button type="button" class="kp-icon-btn" id="kpThemeToggle" title="Ganti Tema">
                <i class="fa-regular fa-moon" id="kpThemeIcon"></i>
            </button>
            <a href="{{ route('login') }}" class="btn btn-kp-outline btn-sm d-none d-sm-inline-flex align-items-center gap-1.5">
                <i class="fa-solid fa-right-to-bracket"></i>
                <span>Login Pengurus</span>
            </a>
        </div>
    </div>
</header>
@endsection

@section('content')
<div class="container py-2" style="max-width: 900px;">
    {{-- Kotak Pencarian ID Pelanggan --}}
    <div class="kp-card p-4 mb-4">
        <form method="GET" action="{{ route('portal.check') }}" class="row g-2 align-items-end">
            <div class="col-12 col-md-8">
                <label for="portalIdInput" class="form-label small fw-semibold mb-1">Nomor ID Pelanggan (6 Digit)</label>
                <input
                    id="portalIdInput"
                    name="id"
                    type="text"
                    inputmode="numeric"
                    maxlength="6"
                    value="{{ $queryId }}"
                    class="form-control kp-input font-mono-tabular py-2"
                    placeholder="Masukkan 6 digit ID (contoh: 010001)"
                    required
                >
            </div>
            <div class="col-12 col-md-4 d-grid">
                <button type="submit" class="btn btn-kp-primary py-2">
                    <i class="fa-solid fa-magnifying-glass me-1"></i>Cari Tagihan
                </button>
            </div>
        </form>
    </div>

    @if($errorMsg)
        <div class="alert alert-danger d-flex align-items-center gap-2" style="border-radius: 12px;" role="alert">
            <i class="fa-solid fa-circle-exclamation"></i>
            <span>{{ $errorMsg }}</span>
        </div>
    @endif

    @if($pelanggan)
        {{-- Kartu Profil Tersamarkan (Privacy-by-Design) --}}
        <div class="kp-card p-4 mb-4">
            <div class="d-flex flex-wrap align-items-center justify-content-between gap-3">
                <div>
                    <div class="d-flex align-items-center gap-2 flex-wrap mb-1">
                        <span class="kp-pill kp-pill-primary font-mono-tabular">ID: {{ $pelanggan->nomor_id_pelanggan }}</span>
                        <span class="kp-pill kp-pill-success">{{ strtoupper($pelanggan->status) }}</span>
                        <span class="kp-pill kp-pill-neutral">{{ $pelanggan->golongan?->nama_golongan }}</span>
                    </div>
                    <h1 class="h5 fw-bold mb-1">{{ $maskedName }}</h1>
                    <div class="small" style="color: var(--kp-text-muted);">
                        {{ $pelanggan->jalur?->nama_jalur }} &bull; {{ $maskedAddress }}
                    </div>
                </div>
                <div class="text-md-end">
                    <div class="small" style="color: var(--kp-text-muted);">Total Belum Dibayar</div>
                    <div class="h4 fw-bold font-mono-tabular mb-0 {{ $unpaidBills->isNotEmpty() ? 'text-danger' : 'text-success' }}">
                        Rp {{ number_format($unpaidBills->sum('total_tagihan'), 0, ',', '.') }}
                    </div>
                    <div class="small" style="color: var(--kp-text-muted);">{{ $unpaidBills->count() }} periode belum lunas</div>
                </div>
            </div>
        </div>

        {{-- Daftar Tagihan Belum Bayar --}}
        <div class="mb-4">
            <div class="d-flex align-items-center justify-content-between mb-2">
                <h2 class="h6 fw-bold mb-0">Tagihan Belum Bayar ({{ $unpaidBills->count() }})</h2>
                <span class="kp-pill kp-pill-warning">
                    <i class="fa-solid fa-flask me-1"></i>{{ $midtransConfigured ? 'Midtrans Sandbox Aktif' : 'Midtrans Simulasi Sandbox' }}
                </span>
            </div>

            @forelse($unpaidBills as $bill)
                @php
                    $foto = $bill->pembacaanMeter?->fotoMeter;
                    $photoUrl = $foto && $foto->file_path ? url('/api/v1/media/meter-photos/' . $foto->id) : null;
                @endphp
                <div class="kp-card p-4 mb-3">
                    <div class="row g-3 align-items-center">
                        <div class="col-12 col-md-8">
                            <div class="d-flex align-items-center gap-2 flex-wrap mb-2">
                                <span class="kp-pill kp-pill-primary font-mono-tabular">Periode {{ $bill->periode }}</span>
                                <span class="kp-pill kp-pill-danger">Belum Bayar</span>
                                <span class="small font-mono-tabular" style="color: var(--kp-text-muted);">{{ $bill->nomor_tagihan }}</span>
                            </div>
                            <div class="row g-2 small">
                                <div class="col-6 col-sm-4">
                                    <div style="color: var(--kp-text-muted);">Stan Meter</div>
                                    <div class="font-mono-tabular fw-semibold">{{ $bill->pembacaanMeter?->stan_lalu ?? 0 }} &rarr; {{ $bill->pembacaanMeter?->stan_kini ?? 0 }} m³</div>
                                </div>
                                <div class="col-6 col-sm-4">
                                    <div style="color: var(--kp-text-muted);">Pemakaian</div>
                                    <div class="font-mono-tabular fw-semibold">{{ $bill->pemakaian_m3 }} m³</div>
                                </div>
                                <div class="col-12 col-sm-4">
                                    <div style="color: var(--kp-text-muted);">Abodemen + Air</div>
                                    <div class="font-mono-tabular fw-semibold">Rp {{ number_format($bill->biaya_abodemen, 0, ',', '.') }} + Rp {{ number_format($bill->biaya_pemakaian, 0, ',', '.') }}</div>
                                </div>
                            </div>
                        </div>
                        <div class="col-12 col-md-4 text-md-end">
                            <div class="small" style="color: var(--kp-text-muted);">Total Tagihan</div>
                            <div class="h4 fw-bold font-mono-tabular mb-2" style="color: var(--kp-primary);">Rp {{ number_format($bill->total_tagihan, 0, ',', '.') }}</div>
                            <div class="d-flex flex-wrap gap-2 justify-content-md-end">
                                @if($photoUrl)
                                    <button type="button" class="btn btn-kp-outline btn-sm"
                                        onclick="openPortalPhoto('{{ $photoUrl }}', 'Periode {{ $bill->periode }}')">
                                        <i class="fa-regular fa-image me-1"></i>Foto Meter
                                    </button>
                                @endif
                                <button type="button" class="btn btn-kp-primary btn-sm"
                                    onclick="startMidtransCheckout({{ $bill->id }}, '{{ $bill->periode }}', {{ $bill->total_tagihan }})">
                                    <i class="fa-solid fa-qrcode me-1"></i>Bayar Midtrans
                                </button>
                            </div>
                        </div>
                    </div>
                </div>
            @empty
                <div class="kp-card p-4 text-center">
                    <i class="fa-regular fa-circle-check fa-2x text-success mb-2"></i>
                    <div class="fw-bold">Tidak ada tagihan belum bayar</div>
                    <div class="small" style="color: var(--kp-text-muted);">Terima kasih, seluruh tagihan air Anda saat ini sudah lunas.</div>
                </div>
            @endforelse
        </div>

        {{-- Riwayat Pembayaran Lunas --}}
        <div class="kp-card overflow-hidden">
            <div class="p-4">
                <h2 class="h6 fw-bold mb-0">Riwayat Pembayaran Terakhir ({{ $paidBills->count() }})</h2>
            </div>
            <div class="table-responsive">
                <table class="kp-table">
                    <thead>
                        <tr>
                            <th>Periode</th>
                            <th>Meter (m³)</th>
                            <th class="text-end">Total</th>
                            <th>Kanal</th>
                            <th>Status</th>
                            <th class="text-end">Bukti</th>
                        </tr>
                    </thead>
                    <tbody>
                        @forelse($paidBills as $pb)
                            @php
                                $pay = $pb->pembayaran->first();
                                $foto = $pb->pembacaanMeter?->fotoMeter;
                                $photoUrl = $foto && $foto->file_path ? url('/api/v1/media/meter-photos/' . $foto->id) : null;
                            @endphp
                            <tr>
                                <td class="font-mono-tabular fw-bold">{{ $pb->periode }}</td>
                                <td class="font-mono-tabular small">{{ $pb->pembacaanMeter?->stan_lalu ?? 0 }} &rarr; {{ $pb->pembacaanMeter?->stan_kini ?? 0 }} ({{ $pb->pemakaian_m3 }} m³)</td>
                                <td class="text-end font-mono-tabular fw-bold">Rp {{ number_format($pb->total_tagihan, 0, ',', '.') }}</td>
                                <td class="small">{{ strtoupper(str_replace('_', ' ', $pay?->kanal_bayar ?? '-')) }}</td>
                                <td><span class="kp-pill kp-pill-success">LUNAS</span></td>
                                <td class="text-end">
                                    <div class="d-inline-flex gap-1">
                                        @if($photoUrl)
                                            <button type="button" class="btn btn-kp-outline btn-sm py-0.5 px-2"
                                                onclick="openPortalPhoto('{{ $photoUrl }}', 'Periode {{ $pb->periode }}')">
                                                <i class="fa-regular fa-image"></i>
                                            </button>
                                        @endif
                                        <a href="{{ route('portal.bukti-pdf', ['tagihan' => $pb->id, 'id' => $pelanggan->nomor_id_pelanggan]) }}" class="btn btn-kp-outline btn-sm py-0.5 px-2">
                                            <i class="fa-regular fa-file-pdf me-1 text-danger"></i>PDF
                                        </a>
                                    </div>
                                </td>
                            </tr>
                        @empty
                            <tr>
                                <td colspan="6" class="text-center py-4 small" style="color: var(--kp-text-muted);">Belum ada riwayat pembayaran.</td>
                            </tr>
                        @endforelse
                    </tbody>
                </table>
            </div>
        </div>
    @endif
</div>

{{-- Modal Lightbox Foto Meter --}}
<div class="modal fade" id="portalPhotoModal" tabindex="-1" aria-hidden="true">
    <div class="modal-dialog modal-dialog-centered modal-lg">
        <div class="modal-content p-3">
            <div class="modal-header border-0 pb-2">
                <h5 class="modal-title fw-bold small" id="portalPhotoTitle">Bukti Foto Meter</h5>
                <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
            </div>
            <div class="modal-body text-center pt-0">
                <img id="portalPhotoImg" src="" alt="Bukti Foto Meter" class="img-fluid rounded-3" style="max-height: 70vh;">
            </div>
        </div>
    </div>
</div>

{{-- Modal Checkout / Simulasi Midtrans Sandbox + Auto-Polling --}}
<div class="modal fade" id="midtransCheckoutModal" tabindex="-1" data-bs-backdrop="static" aria-hidden="true">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content p-4">
            <div class="d-flex align-items-center justify-content-between mb-3">
                <div class="d-flex align-items-center gap-2">
                    <span class="kp-kpi-icon is-blue"><i class="fa-solid fa-qrcode"></i></span>
                    <div>
                        <h5 class="modal-title fw-bold h6 mb-0">Pembayaran Midtrans Sandbox</h5>
                        <div class="small font-mono-tabular" id="mtOrderLabel" style="color: var(--kp-text-muted);">Menyiapkan transaksi...</div>
                    </div>
                </div>
                <button type="button" class="btn-close" data-bs-dismiss="modal" onclick="stopMidtransPoll()"></button>
            </div>

            <div id="mtModalBody">
                <div class="text-center py-4">
                    <div class="spinner-border text-primary mb-2" role="status"></div>
                    <div class="small" style="color: var(--kp-text-muted);">Menghubungi layanan Midtrans Snap...</div>
                </div>
            </div>
        </div>
    </div>
</div>
@endsection

@section('bottom_nav')
    <a href="{{ route('home') }}" class="kp-mob-item"><i class="fa-solid fa-house"></i><span>Beranda</span></a>
    <a href="{{ route('portal.check') }}" class="kp-mob-item active"><i class="fa-solid fa-magnifying-glass"></i><span>Tagihan</span></a>
    <a href="{{ route('portal.panduan') }}" class="kp-mob-item"><i class="fa-solid fa-book-open"></i><span>Panduan</span></a>
    <a href="{{ route('portal.kontak') }}" class="kp-mob-item"><i class="fa-solid fa-headset"></i><span>Kontak</span></a>
@endsection

@push('scripts')
@if($midtransConfigured && $midtransClientKey)
    <script src="{{ $midtransSnapJs }}" data-client-key="{{ $midtransClientKey }}"></script>
@endif
<script>
var mtPollTimer = null;
var mtActiveOrder = null;

function openPortalPhoto(url, label) {
    document.getElementById('portalPhotoImg').src = url;
    document.getElementById('portalPhotoTitle').textContent = 'Bukti Foto Meter — ' + label;
    window.bootstrap.Modal.getOrCreateInstance(document.getElementById('portalPhotoModal')).show();
}

function stopMidtransPoll() {
    if (mtPollTimer) {
        clearInterval(mtPollTimer);
        mtPollTimer = null;
    }
}

function startMidtransCheckout(tagihanId, periode, nominal) {
    stopMidtransPoll();
    var modalEl = document.getElementById('midtransCheckoutModal');
    var modal = window.bootstrap.Modal.getOrCreateInstance(modalEl);
    var body = document.getElementById('mtModalBody');
    var label = document.getElementById('mtOrderLabel');
    label.textContent = 'Periode ' + periode + ' • Rp ' + Number(nominal).toLocaleString('id-ID');
    body.innerHTML = '<div class="text-center py-4"><div class="spinner-border text-primary mb-2"></div><div class="small text-muted">Membuat transaksi Midtrans Snap...</div></div>';
    modal.show();

    fetch('/api/v1/public/bills/{{ $pelanggan?->nomor_id_pelanggan ?? "" }}/checkout', {
        method: 'POST',
        headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json'
        },
        body: JSON.stringify({ tagihan_id: tagihanId })
    })
    .then(function (r) { return r.json().then(function (d) { return { ok: r.ok, data: d }; }); })
    .then(function (res) {
        if (!res.ok || !res.data.success) {
            body.innerHTML = '<div class="alert alert-danger small mb-0">' + (res.data.message || 'Gagal memulai pembayaran.') + '</div>';
            return;
        }
        var d = res.data.data;
        mtActiveOrder = d;
        label.textContent = 'Order: ' + d.order_id;

        if (!d.is_simulation && window.snap && d.snap_token) {
            modal.hide();
            window.snap.pay(d.snap_token, {
                onSuccess: function () { modal.show(); beginPolling(d.status_url); },
                onPending: function () { modal.show(); beginPolling(d.status_url); },
                onError: function () {
                    modal.show();
                    body.innerHTML = '<div class="alert alert-danger small mb-0">Pembayaran gagal diproses oleh Midtrans.</div>';
                },
                onClose: function () {
                    modal.show();
                    beginPolling(d.status_url);
                }
            });
            return;
        }

        // Mode Simulasi Sandbox SHA-512 (menguji alur webhook & rekonsiliasi secara penuh)
        body.innerHTML =
            '<div class="kp-banner-info small mb-3">' +
                '<i class="fa-solid fa-flask me-1"></i>' +
                '<strong>Mode Simulasi Sandbox SHA-512:</strong> Kunci Midtrans Sandbox belum diisi di <code>.env</code>. Pilih kanal simulasi di bawah untuk mengirim callback bertanda-tangan SHA-512 ke server.' +
            '</div>' +
            '<div class="kp-sub-box mb-3 text-center">' +
                '<div class="small text-muted">Total Pembayaran</div>' +
                '<div class="h4 fw-bold font-mono-tabular mb-1" style="color:var(--kp-primary)">Rp ' + Number(d.gross_amount).toLocaleString('id-ID') + '</div>' +
                '<div class="small font-mono-tabular text-muted">Snap Token: ' + d.snap_token + '</div>' +
            '</div>' +
            '<div class="mb-3">' +
                '<label class="form-label small fw-semibold mb-1">Pilih Kanal Pembayaran Sandbox</label>' +
                '<select id="simPayChannel" class="form-select kp-select">' +
                    '<option value="qris">QRIS (Semua E-Wallet &amp; Mobile Banking)</option>' +
                    '<option value="bank_transfer">Virtual Account Bank (BRI / BNI / Mandiri)</option>' +
                    '<option value="gopay">GoPay</option>' +
                '</select>' +
            '</div>' +
            '<div class="d-grid gap-2">' +
                '<button type="button" class="btn btn-kp-primary" onclick="executeSimulation(\'settlement\')"><i class="fa-solid fa-check-circle me-1"></i>Simulasikan Bayar Sukses (Settlement)</button>' +
                '<button type="button" class="btn btn-kp-outline btn-sm" onclick="executeSimulation(\'expire\')">Simulasikan Kedaluwarsa (Expire)</button>' +
            '</div>';
    })
    .catch(function () {
        body.innerHTML = '<div class="alert alert-danger small mb-0">Gagal terhubung ke server pembayaran.</div>';
    });
}

function executeSimulation(targetStatus) {
    if (!mtActiveOrder) return;
    var body = document.getElementById('mtModalBody');
    var channel = document.getElementById('simPayChannel') ? document.getElementById('simPayChannel').value : 'qris';
    body.innerHTML = '<div class="text-center py-4"><div class="spinner-border text-primary mb-2"></div><div class="small text-muted">Mengirim webhook SHA-512 &amp; memverifikasi...</div></div>';

    fetch(mtActiveOrder.simulate_url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
        body: JSON.stringify({ status: targetStatus, payment_type: channel })
    })
    .then(function (r) { return r.json(); })
    .then(function () {
        beginPolling(mtActiveOrder.status_url);
    });
}

function beginPolling(statusUrl) {
    stopMidtransPoll();
    var body = document.getElementById('mtModalBody');

    function pollOnce() {
        fetch(statusUrl, { headers: { 'Accept': 'application/json' } })
            .then(function (r) { return r.json(); })
            .then(function (res) {
                if (!res.success || !res.data) return;
                var st = res.data;
                if (st.is_paid) {
                    stopMidtransPoll();
                    body.innerHTML =
                        '<div class="text-center py-3">' +
                            '<div class="kp-kpi-icon is-green mx-auto mb-3" style="width:52px;height:52px;font-size:1.4rem;"><i class="fa-solid fa-check"></i></div>' +
                            '<h5 class="fw-bold mb-1">Pembayaran Lunas Otomatis!</h5>' +
                            '<div class="small text-muted mb-3">Signature SHA-512 terverifikasi &bull; No. Bukti <strong class="font-mono-tabular">' + (st.nomor_bukti || '-') + '</strong></div>' +
                            '<div class="d-grid gap-2">' +
                                (st.bukti_pdf_url ? '<a href="' + st.bukti_pdf_url + '" class="btn btn-kp-primary"><i class="fa-regular fa-file-pdf me-1"></i>Unduh Bukti Lunas PDF</a>' : '') +
                                '<button type="button" class="btn btn-kp-outline" onclick="window.location.reload()">Perbarui Halaman Tagihan</button>' +
                            '</div>' +
                        '</div>';
                } else if (['expire', 'cancel', 'deny', 'failure'].indexOf(st.transaction_status) !== -1) {
                    stopMidtransPoll();
                    body.innerHTML =
                        '<div class="text-center py-3">' +
                            '<div class="kp-kpi-icon is-red mx-auto mb-3" style="width:52px;height:52px;font-size:1.4rem;"><i class="fa-solid fa-clock"></i></div>' +
                            '<h5 class="fw-bold mb-1">Transaksi ' + st.transaction_status.toUpperCase() + '</h5>' +
                            '<div class="small text-muted mb-3">Tagihan tetap berstatus Belum Bayar. Anda dapat membuat transaksi baru kapan saja.</div>' +
                            '<button type="button" class="btn btn-kp-outline" data-bs-dismiss="modal">Tutup</button>' +
                        '</div>';
                } else {
                    body.innerHTML =
                        '<div class="text-center py-3">' +
                            '<div class="spinner-border text-primary mb-2"></div>' +
                            '<div class="fw-semibold small">Menunggu konfirmasi pembayaran Midtrans...</div>' +
                            '<div class="small text-muted">Status akan otomatis berubah menjadi Lunas begitu pembayaran diterima.</div>' +
                        '</div>';
                }
            });
    }

    pollOnce();
    mtPollTimer = setInterval(pollOnce, 3000);
}
</script>
@endpush
