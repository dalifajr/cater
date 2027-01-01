@extends('layouts.app')

@section('title', 'Bayar QRIS Cashless')
@section('no_sidebar', true)

@section('portal_header')
    @include('portal.partials.header')
@endsection

@section('content')
@php
    $formatPeriodeIndo = static function (?string $ym): string {
        if (! $ym || ! preg_match('/^(\d{4})-(\d{2})$/', $ym, $m)) {
            return (string) $ym;
        }
        $bulan = [
            '01' => 'Januari', '02' => 'Februari', '03' => 'Maret', '04' => 'April',
            '05' => 'Mei', '06' => 'Juni', '07' => 'Juli', '08' => 'Agustus',
            '09' => 'September', '10' => 'Oktober', '11' => 'November', '12' => 'Desember',
        ];
        return ($bulan[$m[2]] ?? $m[2]) . ' ' . $m[1];
    };

    $periodLabels = $bills->map(fn ($b) => $formatPeriodeIndo($b->periode))->implode(', ');
    $retryParams = ['id' => $pelanggan->nomor_id_pelanggan];
    if (!empty($payAll)) {
        $retryParams['pay_all'] = 1;
    } elseif (!empty($tagihanId)) {
        $retryParams['tagihan_id'] = $tagihanId;
    }
    $grossFormatted = $session ? number_format((int) $session['gross_amount'], 0, ',', '.') : '0';
    $uniqueCode = $session ? (int) $session['unique_code'] : 0;
@endphp

<div class="kp-portal-container py-2 py-md-3" style="max-width: 560px;">
    {{-- Navigasi Kembali --}}
    <div class="mb-3">
        <a href="{{ route('portal.check', ['id' => $pelanggan->nomor_id_pelanggan]) }}" class="btn btn-kp-outline btn-sm">
            <i class="fa-solid fa-arrow-left me-1.5"></i>Kembali ke Cek Tagihan
        </a>
    </div>

    @if(!empty($statusNotice))
        <div class="alert {{ $statusNotice['code'] === 'putus_sementara' ? 'alert-warning' : 'alert-secondary' }} d-flex align-items-start gap-2.5 small mb-3" style="border-radius: 14px;" role="alert">
            <i class="fa-solid {{ $statusNotice['code'] === 'putus_sementara' ? 'fa-triangle-exclamation text-warning' : 'fa-circle-info' }} mt-1 flex-shrink-0"></i>
            <div>
                <div class="fw-bold mb-1">{{ $statusNotice['title'] }}</div>
                <div>{{ $statusNotice['message'] }}</div>
            </div>
        </div>
    @endif

    @if($errorMsg)
        <div class="kp-card p-4 text-center">
            <div class="kp-kpi-icon is-red mx-auto mb-3" style="width: 48px; height: 48px; font-size: 1.25rem;">
                <i class="fa-solid fa-circle-exclamation"></i>
            </div>
            <h1 class="h6 fw-bold mb-1">Pembayaran QRIS Tidak Dapat Dimulai</h1>
            <p class="small mb-3" style="color: var(--kp-text-muted);">{{ $errorMsg }}</p>
            <a href="{{ route('portal.check', ['id' => $pelanggan->nomor_id_pelanggan]) }}" class="btn btn-kp-primary btn-sm px-4">
                Kembali ke Tagihan
            </a>
        </div>
    @elseif($session)
        {{-- Container Dinamis: State Menunggu / Lunas / Kedaluwarsa --}}
        <div id="qrisPageState">
            @if($session['is_settled'])
                <div class="kp-card p-4 text-center">
                    <div class="kp-kpi-icon is-green mx-auto mb-3" style="width: 56px; height: 56px; font-size: 1.5rem;">
                        <i class="fa-solid fa-check"></i>
                    </div>
                    <h1 class="h5 fw-bold mb-1">Pembayaran Lunas!</h1>
                    <p class="small mb-3" style="color: var(--kp-text-muted);">
                        Order <span class="font-mono-tabular fw-semibold">{{ $session['order_id'] }}</span> telah terverifikasi otomatis.
                    </p>
                    <a href="{{ route('portal.check', ['id' => $pelanggan->nomor_id_pelanggan]) }}" class="btn btn-kp-primary w-100" style="height: 44px;">
                        Lihat Status &amp; Unduh Bukti PDF
                    </a>
                </div>
            @elseif(in_array($session['transaction_status'], ['expire', 'cancel', 'deny', 'failure'], true))
                <div class="kp-card p-4 text-center">
                    <div class="kp-kpi-icon is-red mx-auto mb-3" style="width: 56px; height: 56px; font-size: 1.4rem;">
                        <i class="fa-solid fa-clock"></i>
                    </div>
                    <h1 class="h5 fw-bold mb-1">QRIS Kedaluwarsa / Dibatalkan</h1>
                    <p class="small mb-3" style="color: var(--kp-text-muted);">
                        Tagihan Anda tetap berstatus Belum Bayar. Silakan buat kode QRIS baru untuk melanjutkan pembayaran.
                    </p>
                    <div class="d-grid gap-2">
                        <a href="{{ route('portal.pay-qris', $retryParams) }}" class="btn btn-kp-primary" style="height: 44px;">
                            <i class="fa-solid fa-rotate-right me-2"></i>Buat QRIS Baru
                        </a>
                        <a href="{{ route('portal.check', ['id' => $pelanggan->nomor_id_pelanggan]) }}" class="btn btn-kp-outline" style="height: 42px;">
                            Kembali ke Cek Tagihan
                        </a>
                    </div>
                </div>
            @else
                {{-- Kartu Utama QRIS Putih Kontras Tinggi (Selalu Putih Agar Mudah Dipindai Kamera) --}}
                <div class="rounded-4 p-3 p-sm-4 mb-3 border" style="background: #ffffff; border-color: #d0dfec !important; color: #0f2537;">
                    <div class="d-flex align-items-center justify-content-between gap-2 pb-3 mb-3 border-bottom" style="border-color: #e6eef5 !important;">
                        <div class="min-w-0">
                            <div class="fw-bold text-uppercase text-truncate" style="font-size: 0.9rem; color: #0b2239; letter-spacing: 0.02em;">
                                {{ $session['merchant_name'] ?: 'KP-SPAMS TIRTA TAMA' }}
                            </div>
                            <div class="text-truncate" style="font-size: 0.74rem; color: #557189;">
                                QRIS Dinamis &bull; {{ $session['merchant_city'] ?: 'OKU' }}
                            </div>
                        </div>
                        <span class="px-2.5 py-1 rounded-pill fw-bold flex-shrink-0" style="font-size: 0.66rem; background: {{ $session['is_demo'] ? '#fef3c7' : '#e0f2fe' }}; color: {{ $session['is_demo'] ? '#b45309' : '#0369a1' }};">
                            {{ $session['is_demo'] ? 'MODE DEMO' : 'QRIS DINAMIS' }}
                        </span>
                    </div>

                    {{-- Nominal Eksak + Kode Unik --}}
                    <div class="text-center mb-3">
                        <div style="font-size: 0.74rem; color: #557189; font-weight: 600;">Total Transfer Eksak</div>
                        <div class="d-inline-flex align-items-center justify-content-center gap-2 mt-1">
                            <div class="h3 fw-bold font-mono-tabular mb-0" style="color: #0369a1;">
                                @if($uniqueCode > 0 && strlen($grossFormatted) > 3)
                                    Rp {{ substr($grossFormatted, 0, -3) }}<span style="background: #fef3c7; color: #b45309; border-radius: 6px; padding: 0 5px;">{{ substr($grossFormatted, -3) }}</span>
                                @else
                                    Rp {{ $grossFormatted }}
                                @endif
                            </div>
                            <button type="button" id="copyExactBtn" class="btn btn-sm rounded-3 border-0"
                                style="background: #e0f2fe; color: #0369a1; width: 34px; height: 34px; padding: 0;"
                                title="Salin Nominal Eksak" onclick="copyExactNominal({{ (int) $session['gross_amount'] }})">
                                <i class="fa-regular fa-copy"></i>
                            </button>
                        </div>
                        @if($uniqueCode > 0)
                            <div class="mt-1 fw-semibold" style="font-size: 0.75rem; color: #b45309;">
                                Pokok Rp {{ number_format((int) $session['base_amount'], 0, ',', '.') }} + Kode Unik +{{ $uniqueCode }}
                            </div>
                        @endif
                    </div>

                    {{-- Gambar QRIS --}}
                    <div class="text-center mb-3">
                        @if(!empty($session['qr_svg_data_uri']))
                            <div class="d-inline-block p-2.5 rounded-4 border" style="background: #ffffff; border-color: #bae6fd !important;">
                                <img id="qrisImage" src="{{ $session['qr_svg_data_uri'] }}" alt="QRIS Dinamis {{ $session['order_id'] }}"
                                    style="width: 240px; height: 240px; display: block;">
                            </div>
                        @else
                            <div class="alert alert-warning small">QRIS tidak tersedia.</div>
                        @endif
                    </div>

                    {{-- Info Pelanggan & Periode --}}
                    <div class="rounded-3 p-2.5 px-3 text-center mb-3" style="background: #f4f8fc; font-size: 0.8rem;">
                        <div class="fw-bold" style="color: #0b2239;">
                            <span class="font-mono-tabular">{{ $pelanggan->nomor_id_pelanggan }}</span> &bull; {{ $maskedName }}
                        </div>
                        <div style="color: #557189; font-size: 0.75rem;">
                            {{ $periodLabels }} ({{ $bills->count() }} Bulan) &bull; Order <span class="font-mono-tabular">{{ $session['order_id'] }}</span>
                        </div>
                    </div>

                    {{-- Aksi Cepat Simpan Gambar & Salin Nominal --}}
                    <div class="row g-2">
                        <div class="col-6">
                            <button type="button" class="btn w-100 fw-semibold"
                                style="height: 42px; font-size: 0.82rem; background: #e8f3ff; color: #0b67c2; border: 1px solid #bfdbfe;"
                                onclick="downloadQrisPng()">
                                <i class="fa-solid fa-download me-1.5"></i>Unduh QRIS
                            </button>
                        </div>
                        <div class="col-6">
                            <button type="button" id="copyNominalTextBtn" class="btn w-100 fw-semibold"
                                style="height: 42px; font-size: 0.82rem; background: #f8fafc; color: #0f2537; border: 1px solid #d6e3ef;"
                                onclick="copyExactNominal({{ (int) $session['gross_amount'] }})">
                                <i class="fa-regular fa-copy me-1.5"></i>Salin Nominal
                            </button>
                        </div>
                    </div>
                </div>

                {{-- Status Menunggu & Countdown --}}
                <div class="kp-card p-3 mb-3">
                    <div class="d-flex align-items-center gap-3">
                        <div class="spinner-border spinner-border-sm text-primary flex-shrink-0" role="status"></div>
                        <div class="small flex-grow-1">
                            <div class="fw-bold">Menunggu Pembayaran Otomatis...</div>
                            <div style="color: var(--kp-text-muted); font-size: 0.76rem;">
                                Transfer tepat sesuai nominal eksak. Sisa waktu: <strong id="qrisCountdown" class="font-mono-tabular">--:--</strong>
                            </div>
                        </div>
                    </div>
                    <div class="d-grid gap-2 mt-3">
                        <button type="button" class="btn btn-kp-primary fw-semibold" style="height: 44px;" onclick="pollQrisStatusOnce(true)">
                            <i class="fa-solid fa-rotate me-2"></i>Saya Sudah Bayar (Cek Status)
                        </button>
                        @if($session['is_demo'])
                            <button type="button" class="btn btn-kp-outline btn-sm" onclick="executeQrisSimulation('settlement')">
                                <i class="fa-solid fa-flask me-1.5"></i>Simulasikan Dana Masuk (Demo)
                            </button>
                        @endif
                    </div>
                </div>

                {{-- Panduan Singkat 3 Langkah --}}
                <div class="kp-card p-3">
                    <div class="fw-bold small mb-2">Cara Membayar (DANA / GoPay / ShopeePay / M-Banking)</div>
                    <ol class="small mb-0 ps-3" style="color: var(--kp-text-secondary); line-height: 1.65;">
                        <li>Ketuk <strong>Unduh QRIS</strong> (atau screenshot halaman ini), lalu buka aplikasi e-wallet / m-banking Anda.</li>
                        <li>Pilih menu <strong>Scan QRIS</strong> &rarr; unggah gambar QRIS dari galeri (atau scan langsung dari HP lain).</li>
                        <li>Pastikan nominal tepat <strong>Rp {{ $grossFormatted }}</strong> (termasuk 3 digit kode unik), lalu bayar.</li>
                    </ol>
                </div>
            @endif
        </div>
    @endif
</div>
@endsection

@section('bottom_nav')
    @include('portal.partials.bottom-nav')
@endsection

@if($session && !$session['is_settled'] && !in_array($session['transaction_status'], ['expire', 'cancel', 'deny', 'failure'], true))
@push('scripts')
<script>
var qrisPollTimer = null;
var qrisCountdownTimer = null;
var statusUrl = @json($session['status_url']);
var simulateUrl = @json($session['simulate_url']);
var expiredIso = @json($session['expired_at']);
var orderId = @json($session['order_id']);
var grossAmount = @json((int) $session['gross_amount']);
var postPayNotice = @json($statusNotice['post_payment_message'] ?? '');
var checkUrl = @json(route('portal.check', ['id' => $pelanggan->nomor_id_pelanggan]));
var retryUrl = @json(route('portal.pay-qris', $retryParams));

function copyExactNominal(amount) {
    var str = String(amount || '');
    if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(str).then(function () {
            var btn = document.getElementById('copyNominalTextBtn');
            if (btn) {
                btn.innerHTML = '<i class="fa-solid fa-check me-1.5 text-success"></i>Tersalin';
                setTimeout(function () {
                    btn.innerHTML = '<i class="fa-regular fa-copy me-1.5"></i>Salin Nominal';
                }, 1800);
            }
        });
    }
}

function downloadQrisPng() {
    var img = document.getElementById('qrisImage');
    if (!img || !img.src) return;
    var canvas = document.createElement('canvas');
    var size = 720;
    var pad = 48;
    canvas.width = size;
    canvas.height = size;
    var ctx = canvas.getContext('2d');
    ctx.fillStyle = '#ffffff';
    ctx.fillRect(0, 0, size, size);

    var temp = new Image();
    temp.crossOrigin = 'anonymous';
    temp.onload = function () {
        ctx.drawImage(temp, pad, pad, size - pad * 2, size - pad * 2);
        var link = document.createElement('a');
        link.download = 'QRIS-' + orderId + '-' + grossAmount + '.png';
        link.href = canvas.toDataURL('image/png');
        link.click();
    };
    temp.src = img.src;
}

function stopTimers() {
    if (qrisPollTimer) { clearInterval(qrisPollTimer); qrisPollTimer = null; }
    if (qrisCountdownTimer) { clearInterval(qrisCountdownTimer); qrisCountdownTimer = null; }
}

function startCountdown() {
    if (!expiredIso) return;
    var expiresAt = new Date(expiredIso).getTime();
    function tick() {
        var el = document.getElementById('qrisCountdown');
        if (!el) return;
        var diff = Math.max(0, Math.floor((expiresAt - Date.now()) / 1000));
        var mins = String(Math.floor(diff / 60)).padStart(2, '0');
        var secs = String(diff % 60).padStart(2, '0');
        el.textContent = mins + ':' + secs;
        if (diff <= 0) {
            clearInterval(qrisCountdownTimer);
            qrisCountdownTimer = null;
        }
    }
    tick();
    qrisCountdownTimer = setInterval(tick, 1000);
}

function executeQrisSimulation(targetStatus) {
    fetch(simulateUrl, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
        body: JSON.stringify({ status: targetStatus })
    }).then(function () { pollQrisStatusOnce(true); });
}

function pollQrisStatusOnce() {
    var container = document.getElementById('qrisPageState');
    fetch(statusUrl, { headers: { 'Accept': 'application/json' } })
        .then(function (r) { return r.json(); })
        .then(function (res) {
            if (!res.success || !res.data || !container) return;
            var st = res.data;
            if (st.is_paid) {
                stopTimers();
                var payItems = Array.isArray(st.pembayaran) ? st.pembayaran : [];
                var receiptListHtml = '';
                if (payItems.length > 1) {
                    receiptListHtml = '<div class="kp-sub-box text-start mb-3">' +
                        payItems.map(function (p) {
                            return '<div class="d-flex align-items-center justify-content-between gap-2 py-1">' +
                                '<span class="small font-mono-tabular"><strong>' + p.periode + '</strong> &middot; ' + p.nomor_bukti + '</span>' +
                                (p.bukti_pdf_url ? '<a href="' + p.bukti_pdf_url + '" class="btn btn-kp-outline btn-sm"><i class="fa-regular fa-file-pdf text-danger me-1"></i>PDF</a>' : '') +
                            '</div>';
                        }).join('') +
                    '</div>';
                }
                var noticeHtml = postPayNotice
                    ? '<div class="alert alert-warning text-start small mb-3" style="border-radius:12px;"><div class="fw-bold mb-1"><i class="fa-solid fa-circle-info me-1"></i>Info Pengaktifan Kembali</div><div>' + postPayNotice + '</div></div>'
                    : '';

                container.innerHTML =
                    '<div class="kp-card p-4 text-center">' +
                        '<div class="kp-kpi-icon is-green mx-auto mb-3" style="width:56px;height:56px;font-size:1.5rem;"><i class="fa-solid fa-check"></i></div>' +
                        '<h1 class="h5 fw-bold mb-1">' + (payItems.length > 1 ? (payItems.length + ' Tagihan Lunas!') : 'Pembayaran Lunas!') + '</h1>' +
                        (payItems.length <= 1
                            ? '<div class="small mb-3" style="color:var(--kp-text-muted);">No. Bukti <strong class="font-mono-tabular">' + (st.nomor_bukti || '-') + '</strong></div>'
                            : '<div class="small mb-3" style="color:var(--kp-text-muted);">Total Rp ' + Number(st.base_amount || st.gross_amount || 0).toLocaleString('id-ID') + ' terverifikasi otomatis</div>') +
                        noticeHtml +
                        receiptListHtml +
                        '<div class="d-grid gap-2">' +
                            (payItems.length <= 1 && st.bukti_pdf_url ? '<a href="' + st.bukti_pdf_url + '" class="btn btn-kp-primary" style="height:44px;"><i class="fa-regular fa-file-pdf me-1.5"></i>Unduh Bukti Lunas PDF</a>' : '') +
                            '<a href="' + checkUrl + '" class="btn btn-kp-outline" style="height:42px;">Kembali ke Cek Tagihan</a>' +
                        '</div>' +
                    '</div>';
            } else if (['expire', 'cancel', 'deny', 'failure'].indexOf(st.transaction_status) !== -1) {
                stopTimers();
                container.innerHTML =
                    '<div class="kp-card p-4 text-center">' +
                        '<div class="kp-kpi-icon is-red mx-auto mb-3" style="width:56px;height:56px;font-size:1.4rem;"><i class="fa-solid fa-clock"></i></div>' +
                        '<h1 class="h5 fw-bold mb-1">QRIS Kedaluwarsa / Dibatalkan</h1>' +
                        '<p class="small mb-3" style="color:var(--kp-text-muted);">Tagihan tetap berstatus Belum Bayar. Silakan buat QRIS baru untuk melanjutkan.</p>' +
                        '<div class="d-grid gap-2">' +
                            '<a href="' + retryUrl + '" class="btn btn-kp-primary" style="height:44px;"><i class="fa-solid fa-rotate-right me-2"></i>Buat QRIS Baru</a>' +
                            '<a href="' + checkUrl + '" class="btn btn-kp-outline" style="height:42px;">Kembali ke Cek Tagihan</a>' +
                        '</div>' +
                    '</div>';
            }
        });
}

startCountdown();
qrisPollTimer = setInterval(pollQrisStatusOnce, 3000);
</script>
@endpush
@endif
