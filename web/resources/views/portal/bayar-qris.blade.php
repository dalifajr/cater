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
                {{-- Kartu Utama QRIS — Varian B (Biru Air Minimalis Flat) --}}
                <div class="rounded-4 p-3 p-sm-4 mb-3 border" style="background: #edf5fd; border-color: #cbe0f5 !important; color: #0b2239;">
                    {{-- Header Brand Bar --}}
                    <div class="d-flex align-items-center justify-content-between gap-2 mb-3">
                        <div class="d-flex align-items-center gap-2.5 min-w-0">
                            <img src="{{ asset('images/logo-tirta-tama.png') }}" alt="Logo KP-SPAMS Tirta Tama"
                                width="40" height="40"
                                style="border-radius: 50%; background: #ffffff; padding: 2px; object-fit: cover; flex-shrink: 0; border: 1px solid #cbe0f5;">
                            <div class="min-w-0">
                                <div class="fw-bold text-truncate" style="font-size: 0.94rem; color: #0b2239;">SiTirta &middot; Tirta Tama</div>
                                <div class="text-truncate" style="font-size: 0.72rem; color: #526b84;">KP-SPAMS Desa Tanjung Makmur</div>
                            </div>
                        </div>
                        <span class="px-2.5 py-1 rounded-pill fw-bold flex-shrink-0" style="font-size: 0.66rem; background: {{ $session['is_demo'] ? '#b45309' : '#0959b8' }}; color: #ffffff;">
                            {{ $session['is_demo'] ? 'MODE DEMO' : 'QRIS DINAMIS' }}
                        </span>
                    </div>

                    {{-- Inner Flat White Card --}}
                    <div class="rounded-4 p-3 p-sm-4 mb-3 border" style="background: #ffffff; border-color: #cbe0f5 !important;">
                        {{-- Total Transfer + Kode Unik --}}
                        <div class="rounded-4 p-3 text-center mb-3" style="background: #f3f8fe;">
                            <div style="font-size: 0.7rem; color: #0959b8; font-weight: 700; letter-spacing: 0.04em;">TOTAL TRANSFER</div>
                            <div class="d-inline-flex align-items-center justify-content-center gap-2 mt-1">
                                <div class="h3 fw-bold font-mono-tabular mb-0" style="color: #0959b8;">
                                    @if($uniqueCode > 0 && strlen($grossFormatted) > 3)
                                        Rp {{ substr($grossFormatted, 0, -3) }}<span style="background: #fef3c7; color: #92400e; border-radius: 6px; padding: 0 5px;">{{ substr($grossFormatted, -3) }}</span>
                                    @else
                                        Rp {{ $grossFormatted }}
                                    @endif
                                </div>
                                <button type="button" id="copyExactBtn" class="btn btn-sm rounded-3 border-0"
                                    style="background: #e0f2fe; color: #0959b8; width: 32px; height: 32px; padding: 0;"
                                    title="Salin Nominal" onclick="copyExactNominal({{ (int) $session['gross_amount'] }})">
                                    <i class="fa-regular fa-copy"></i>
                                </button>
                            </div>
                            @if($uniqueCode > 0)
                                <div class="mt-1 fw-medium" style="font-size: 0.74rem; color: #526b84;">
                                    Tagihan Rp {{ number_format((int) $session['base_amount'], 0, ',', '.') }} &bull; Kode Unik +{{ $uniqueCode }}
                                </div>
                            @endif
                        </div>

                        {{-- Gambar QRIS --}}
                        <div class="text-center mb-3">
                            @if(!empty($session['qr_svg_data_uri']))
                                <div class="d-inline-block p-2 rounded-3" style="background: #ffffff;">
                                    <img id="qrisImage" src="{{ $session['qr_svg_data_uri'] }}" alt="QRIS Dinamis {{ $session['order_id'] }}"
                                        style="width: 240px; height: 240px; display: block;">
                                </div>
                            @else
                                <div class="alert alert-warning small">QRIS tidak tersedia.</div>
                            @endif
                        </div>

                        {{-- Divider & 2-Column Metadata --}}
                        <div class="border-top pt-3" style="border-color: #e2ecf5 !important;">
                            <div class="row g-2 align-items-start" style="font-size: 0.78rem;">
                                <div class="col-7 min-w-0">
                                    <div class="fw-bold text-uppercase" style="font-size: 0.64rem; color: #64748b; letter-spacing: 0.04em;">Pelanggan</div>
                                    <div class="fw-bold text-truncate" style="color: #0b2239;">
                                        <span class="font-mono-tabular">{{ $pelanggan->nomor_id_pelanggan }}</span> &bull; {{ $maskedName }}
                                    </div>
                                    <div class="text-truncate" style="font-size: 0.72rem; color: #526b84;">
                                        {{ $periodLabels }} ({{ $bills->count() }} Bln)
                                    </div>
                                </div>
                                <div class="col-5 text-end">
                                    <div class="fw-bold text-uppercase" style="font-size: 0.64rem; color: #64748b; letter-spacing: 0.04em;">Order ID</div>
                                    <div class="fw-bold font-mono-tabular text-truncate" style="font-size: 0.72rem; color: #0b2239;">{{ $session['order_id'] }}</div>
                                    <div style="font-size: 0.72rem; color: #526b84;">
                                        @if(!empty($session['merchant_city'])){{ $session['merchant_city'] }}@else OKU @endif
                                    </div>
                                </div>
                            </div>
                        </div>
                    </div>

                    {{-- Aksi Cepat Simpan Gambar & Salin Nominal --}}
                    <div class="row g-2">
                        <div class="col-6">
                            <button type="button" class="btn w-100 fw-semibold"
                                style="height: 42px; font-size: 0.82rem; background: #0959b8; color: #ffffff; border: 0;"
                                onclick="downloadQrisPng()">
                                <i class="fa-solid fa-download me-1.5"></i>Unduh QRIS
                            </button>
                        </div>
                        <div class="col-6">
                            <button type="button" id="copyNominalTextBtn" class="btn w-100 fw-semibold"
                                style="height: 42px; font-size: 0.82rem; background: #ffffff; color: #0b2239; border: 1px solid #cbe0f5;"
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
                                Transfer tepat sesuai nominal di atas. Sisa waktu: <strong id="qrisCountdown" class="font-mono-tabular">--:--</strong>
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
var baseAmount = @json((int) $session['base_amount']);
var uniqueCode = @json((int) $session['unique_code']);
var isDemo = @json((bool) $session['is_demo']);
var customerIdLabel = @json($pelanggan->nomor_id_pelanggan);
var customerMaskedName = @json($maskedName);
var periodLabelText = @json($periodLabels . ' (' . $bills->count() . ' Bln)');
var logoUrl = @json(asset('images/logo-tirta-tama.png'));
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

function drawRoundRect(ctx, x, y, w, h, r) {
    ctx.beginPath();
    ctx.moveTo(x + r, y);
    ctx.arcTo(x + w, y, x + w, y + h, r);
    ctx.arcTo(x + w, y + h, x, y + h, r);
    ctx.arcTo(x, y + h, x, y, r);
    ctx.arcTo(x, y, x + w, y, r);
    ctx.closePath();
}

function formatRupiahJs(num) {
    return Number(num || 0).toLocaleString('id-ID');
}

function formatExpiryWibJs(iso) {
    if (!iso) return { date: '-', time: '-' };
    var d = new Date(iso);
    if (isNaN(d.getTime())) return { date: '-', time: '-' };
    var months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
    var wib = new Date(d.getTime() + 7 * 3600 * 1000);
    var dd = String(wib.getUTCDate()).padStart(2, '0');
    var mmm = months[wib.getUTCMonth()];
    var yyyy = wib.getUTCFullYear();
    var hh = String(wib.getUTCHours()).padStart(2, '0');
    var mm = String(wib.getUTCMinutes()).padStart(2, '0');
    return { date: dd + ' ' + mmm + ' ' + yyyy, time: 'Pukul ' + hh + ':' + mm + ' WIB' };
}

function downloadQrisPng() {
    var img = document.getElementById('qrisImage');
    if (!img || !img.src) return;

    var W = 800, H = 1080;
    var canvas = document.createElement('canvas');
    canvas.width = W;
    canvas.height = H;
    var ctx = canvas.getContext('2d');

    var loadImg = function (src) {
        return new Promise(function (resolve) {
            var el = new Image();
            el.crossOrigin = 'anonymous';
            el.onload = function () { resolve(el); };
            el.onerror = function () { resolve(null); };
            el.src = src;
        });
    };

    Promise.all([loadImg(img.src), loadImg(logoUrl)]).then(function (imgs) {
        var qrEl = imgs[0];
        var logoEl = imgs[1];
        if (!qrEl) return;

        // Varian B: Minimalis Flat (Biru Air)
        ctx.fillStyle = '#EDF5FD';
        ctx.fillRect(0, 0, W, H);

        // Header logo + title
        var logoCx = 102, logoCy = 90, logoR = 38;
        ctx.save();
        ctx.beginPath();
        ctx.arc(logoCx, logoCy, logoR, 0, Math.PI * 2);
        ctx.fillStyle = '#FFFFFF';
        ctx.fill();
        ctx.closePath();
        if (logoEl) {
            ctx.beginPath();
            ctx.arc(logoCx, logoCy, logoR - 4, 0, Math.PI * 2);
            ctx.clip();
            var scale = Math.min(((logoR - 4) * 2) / logoEl.width, ((logoR - 4) * 2) / logoEl.height);
            var lw = logoEl.width * scale, lh = logoEl.height * scale;
            ctx.drawImage(logoEl, logoCx - lw / 2, logoCy - lh / 2, lw, lh);
        }
        ctx.restore();

        ctx.textAlign = 'left';
        ctx.fillStyle = '#0B2239';
        ctx.font = 'bold 30px "Plus Jakarta Sans", "Segoe UI", Arial, sans-serif';
        ctx.fillText('SiTirta · Tirta Tama', 156, 84);
        ctx.fillStyle = '#526B84';
        ctx.font = '500 19px "Plus Jakarta Sans", "Segoe UI", Arial, sans-serif';
        ctx.fillText('KP-SPAMS Desa Tanjung Makmur', 156, 114);

        // Pill kanan
        drawRoundRect(ctx, W - 220, 66, 156, 46, 23);
        ctx.fillStyle = isDemo ? '#B45309' : '#0959B8';
        ctx.fill();
        ctx.textAlign = 'center';
        ctx.fillStyle = '#FFFFFF';
        ctx.font = 'bold 17px "Plus Jakarta Sans", "Segoe UI", Arial, sans-serif';
        ctx.fillText(isDemo ? 'MODE DEMO' : 'QRIS DINAMIS', W - 142, 95);

        // Kartu putih utama
        drawRoundRect(ctx, 48, 152, W - 96, 820, 34);
        ctx.fillStyle = '#FFFFFF';
        ctx.fill();
        ctx.lineWidth = 2;
        ctx.strokeStyle = '#CBE0F5';
        ctx.stroke();

        // Kotak nominal biru es
        drawRoundRect(ctx, 80, 184, W - 160, 142, 22);
        ctx.fillStyle = '#F3F8FE';
        ctx.fill();

        ctx.textAlign = 'center';
        ctx.fillStyle = '#0959B8';
        ctx.font = 'bold 17px "Plus Jakarta Sans", "Segoe UI", Arial, sans-serif';
        ctx.fillText('TOTAL TRANSFER', W / 2, 218);

        var formatted = formatRupiahJs(grossAmount);
        ctx.font = 'bold 52px "Roboto Mono", Consolas, monospace';
        if (uniqueCode > 0 && formatted.length > 3) {
            var mainPart = 'Rp ' + formatted.slice(0, -3);
            var codePart = formatted.slice(-3);
            var w1 = ctx.measureText(mainPart).width;
            var w2 = ctx.measureText(codePart).width;
            var padX = 8, gap = 3;
            var startX = (W - (w1 + gap + w2 + padX * 2)) / 2;
            ctx.textAlign = 'left';
            ctx.fillStyle = '#0959B8';
            ctx.fillText(mainPart, startX, 276);
            drawRoundRect(ctx, startX + w1 + gap, 232, w2 + padX * 2, 56, 10);
            ctx.fillStyle = '#FEF3C7';
            ctx.fill();
            ctx.fillStyle = '#92400E';
            ctx.fillText(codePart, startX + w1 + gap + padX, 276);
        } else {
            ctx.fillStyle = '#0959B8';
            ctx.fillText('Rp ' + formatted, W / 2, 276);
        }

        ctx.textAlign = 'center';
        ctx.fillStyle = '#526B84';
        ctx.font = '500 18px "Plus Jakarta Sans", "Segoe UI", Arial, sans-serif';
        var breakdown = uniqueCode > 0
            ? ('Tagihan Rp ' + formatRupiahJs(baseAmount) + '  •  Kode Unik +' + uniqueCode)
            : ('Tagihan Rp ' + formatRupiahJs(baseAmount));
        ctx.fillText(breakdown, W / 2, 310);

        // QR tengah dengan ruang putih lega
        var qrSize = 440;
        var qrX = (W - qrSize) / 2;
        var qrY = 366;
        ctx.fillStyle = '#FFFFFF';
        ctx.fillRect(qrX - 16, qrY - 16, qrSize + 32, qrSize + 32);
        ctx.drawImage(qrEl, qrX, qrY, qrSize, qrSize);

        // Garis pemisah
        ctx.beginPath();
        ctx.moveTo(96, 838);
        ctx.lineTo(W - 96, 838);
        ctx.strokeStyle = '#E2ECF5';
        ctx.lineWidth = 2;
        ctx.stroke();

        // Info 2 kolom bawah
        var exp = formatExpiryWibJs(expiredIso);
        ctx.textAlign = 'left';
        ctx.fillStyle = '#64748B';
        ctx.font = 'bold 14px "Plus Jakarta Sans", "Segoe UI", Arial, sans-serif';
        ctx.fillText('PELANGGAN', 96, 872);
        ctx.fillStyle = '#0B2239';
        ctx.font = 'bold 23px "Plus Jakarta Sans", "Segoe UI", Arial, sans-serif';
        ctx.fillText(customerIdLabel + '  •  ' + customerMaskedName, 96, 902);
        ctx.fillStyle = '#526B84';
        ctx.font = '500 17px "Plus Jakarta Sans", "Segoe UI", Arial, sans-serif';
        var pLine = 'Periode: ' + periodLabelText;
        if (pLine.length > 36) pLine = pLine.slice(0, 35) + '…';
        ctx.fillText(pLine, 96, 932);

        ctx.textAlign = 'right';
        ctx.fillStyle = '#64748B';
        ctx.font = 'bold 14px "Plus Jakarta Sans", "Segoe UI", Arial, sans-serif';
        ctx.fillText('BERLAKU S/D', W - 96, 872);
        ctx.fillStyle = '#0B2239';
        ctx.font = 'bold 23px "Plus Jakarta Sans", "Segoe UI", Arial, sans-serif';
        ctx.fillText(exp.date, W - 96, 902);
        ctx.fillStyle = '#526B84';
        ctx.font = '500 17px "Plus Jakarta Sans", "Segoe UI", Arial, sans-serif';
        ctx.fillText(exp.time, W - 96, 932);

        // Footer luar kartu
        ctx.textAlign = 'center';
        ctx.fillStyle = '#0959B8';
        ctx.font = 'bold 18px "Plus Jakarta Sans", "Segoe UI", Arial, sans-serif';
        ctx.fillText('Pindai via DANA, GoPay, OVO, ShopeePay, atau m-Banking', W / 2, 1014);
        ctx.fillStyle = '#526B84';
        ctx.font = '500 16px "Plus Jakarta Sans", "Segoe UI", Arial, sans-serif';
        ctx.fillText('Status lunas terverifikasi otomatis  •  Order ' + orderId, W / 2, 1044);

        var link = document.createElement('a');
        link.download = 'QRIS-' + orderId + '-' + grossAmount + '.png';
        link.href = canvas.toDataURL('image/png');
        link.click();
    });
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
