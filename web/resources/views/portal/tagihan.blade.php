@extends('layouts.app')

@section('title', 'Cek Tagihan Pelanggan')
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
@endphp
<div class="kp-portal-container py-1 py-md-2">
    {{-- Bar Pencarian Ringkas (Sejajar dengan Header & Kartu di Bawahnya) --}}
    <div class="kp-card p-3 mb-3">
        <form method="GET" action="{{ route('portal.check') }}" class="d-flex gap-2 align-items-center">
            <input
                id="portalIdInput"
                name="id"
                type="text"
                inputmode="numeric"
                maxlength="6"
                value="{{ $queryId }}"
                autocomplete="off"
                class="form-control kp-input font-mono-tabular fw-semibold flex-grow-1"
                style="height: 44px; letter-spacing: 0.06em;"
                placeholder="ID 6 digit (contoh: 017394)"
                required
            >
            <button type="submit" class="btn btn-kp-primary px-3 px-sm-4 flex-shrink-0" style="height: 44px;">
                <i class="fa-solid fa-magnifying-glass"></i>
                <span class="d-none d-sm-inline ms-2">Cari</span>
            </button>
        </form>
    </div>

    @if(!empty($paymentBanner))
        <div class="alert alert-{{ $paymentBanner['type'] === 'success' ? 'success' : 'info' }} d-flex align-items-center gap-2 small mb-3" style="border-radius: 12px;" role="alert">
            <i class="fa-solid {{ $paymentBanner['type'] === 'success' ? 'fa-circle-check' : 'fa-circle-info' }}"></i>
            <span>{{ $paymentBanner['message'] }}</span>
        </div>
    @endif

    @if($errorMsg)
        <div class="alert alert-danger d-flex align-items-center gap-2 small mb-3" style="border-radius: 12px;" role="alert">
            <i class="fa-solid fa-circle-exclamation"></i>
            <span>{{ $errorMsg }}</span>
        </div>
    @endif

    @if(!$pelanggan && !$errorMsg)
        <div class="kp-card p-4 text-center">
            <div class="kp-kpi-icon is-blue mx-auto mb-2" style="width: 44px; height: 44px;">
                <i class="fa-solid fa-receipt"></i>
            </div>
            <div class="fw-bold mb-1">Masukkan 6 Digit ID Pelanggan</div>
            <div class="small" style="color: var(--kp-text-muted);">
                Contoh: <span class="font-mono-tabular fw-semibold" style="color: var(--kp-primary);">017394</span>. Rincian pemakaian, bukti foto meter, dan pembayaran akan muncul di sini.
            </div>
        </div>
    @endif

    @if($pelanggan)
        {{-- Kartu Profil Pelanggan Ringkas (Privacy-by-Design) --}}
        <div class="kp-card p-3 p-sm-4 mb-3">
            <div class="d-flex align-items-start justify-content-between gap-2 mb-2">
                <div class="min-w-0">
                    <div class="d-flex align-items-center gap-1.5 flex-wrap mb-1">
                        <span class="kp-pill kp-pill-primary font-mono-tabular">{{ $pelanggan->nomor_id_pelanggan }}</span>
                        <span class="kp-pill kp-pill-neutral">{{ $pelanggan->golongan?->nama_golongan }}</span>
                        @if($pelanggan->status === 'putus_sementara')
                            <span class="kp-pill kp-pill-danger"><i class="fa-solid fa-plug-circle-xmark me-1"></i>Putus Sementara</span>
                        @elseif($pelanggan->status === 'nonaktif')
                            <span class="kp-pill kp-pill-neutral"><i class="fa-solid fa-ban me-1"></i>Nonaktif</span>
                        @endif
                    </div>
                    <h1 class="h6 fw-bold mb-0.5 text-truncate">{{ $maskedName }}</h1>
                    <div class="small" style="color: var(--kp-text-muted); font-size: 0.78rem;">
                        {{ $pelanggan->jalur?->nama_jalur }} &bull; {{ $maskedAddress }}
                    </div>
                </div>
                <span class="kp-pill {{ $unpaidBills->isNotEmpty() ? 'kp-pill-danger' : 'kp-pill-success' }} flex-shrink-0">
                    {{ $unpaidBills->isNotEmpty() ? $unpaidBills->count() . ' Tagihan' : 'Lunas' }}
                </span>
            </div>

            <div class="kp-sub-box mt-2">
                <div class="d-flex align-items-center justify-content-between">
                    <div>
                        <div style="font-size: 0.74rem; color: var(--kp-text-muted);">Total Belum Dibayar</div>
                        <div class="h5 fw-bold font-mono-tabular mb-0 {{ $unpaidBills->isNotEmpty() ? 'text-danger' : 'text-success' }}">
                            Rp {{ number_format($unpaidBills->sum('total_tagihan'), 0, ',', '.') }}
                        </div>
                    </div>
                    @if($unpaidBills->isEmpty())
                        <i class="fa-regular fa-circle-check fa-lg text-success"></i>
                    @else
                        <i class="fa-solid fa-wallet fa-lg text-danger opacity-75"></i>
                    @endif
                </div>
                @if($unpaidBills->count() > 1 && $paymentGatewayEnabled)
                    <div class="d-grid mt-3 pt-2.5 border-top" style="border-color: var(--kp-border) !important;">
                        <button type="button" class="btn btn-kp-primary fw-semibold" style="height: 44px;"
                            onclick="startQrisCheckoutAll({{ $unpaidBills->count() }}, {{ (int) $unpaidBills->sum('total_tagihan') }})">
                            <i class="fa-solid fa-layer-group me-2"></i>Lunasi Semua Tagihan ({{ $unpaidBills->count() }} Bulan &bull; Rp {{ number_format($unpaidBills->sum('total_tagihan'), 0, ',', '.') }})
                        </button>
                    </div>
                @endif
            </div>
        </div>

        @if(!empty($statusNotice))
            <div class="alert {{ $statusNotice['code'] === 'putus_sementara' ? 'alert-warning' : 'alert-secondary' }} d-flex align-items-start gap-2.5 mb-3" style="border-radius: 14px; border-width: 1.5px;" role="alert">
                <i class="fa-solid {{ $statusNotice['code'] === 'putus_sementara' ? 'fa-triangle-exclamation text-warning' : 'fa-circle-info' }} mt-1 flex-shrink-0"></i>
                <div class="small">
                    <div class="fw-bold mb-1">{{ $statusNotice['title'] }}</div>
                    <div>{{ $statusNotice['message'] }}</div>
                    <div class="mt-2">
                        <a href="{{ route('portal.kontak') }}" class="btn btn-kp-outline btn-sm">
                            <i class="fa-solid fa-headset me-1"></i>Hubungi Pengurus KP-SPAMS
                        </a>
                    </div>
                </div>
            </div>
        @endif

        @if($unpaidBills->isNotEmpty() && !$paymentGatewayEnabled)
            <div class="kp-card p-3 mb-3 d-flex align-items-start gap-2.5" style="border-color: var(--kp-border);">
                <i class="fa-solid fa-circle-info mt-0.5" style="color: var(--kp-primary);"></i>
                <div class="small" style="color: var(--kp-text-secondary);">
                    Pembayaran <strong>Cashless (QRIS)</strong> saat ini sedang dinonaktifkan oleh pengurus. Silakan lakukan pembayaran tunai melalui petugas pencatat meter (Cater) atau kantor Bendahara KP-SPAMS.
                </div>
            </div>
        @endif

        {{-- Daftar Tagihan Belum Bayar (Mobile-First Cards) --}}
        <div class="mb-4">
            <div class="d-flex align-items-center justify-content-between mb-2 px-1">
                <h2 class="h6 fw-bold mb-0">Tagihan Belum Bayar</h2>
                <span class="small" style="color: var(--kp-text-muted); font-size: 0.74rem;">
                    @if(!$paymentGatewayEnabled)
                        Pembayaran Tunai
                    @elseif(!empty($gatewayConfig['qris_configured']))
                        QRIS Cashless Aktif
                    @else
                        QRIS Mode Demo
                    @endif
                </span>
            </div>

            @forelse($unpaidBills as $bill)
                @php
                    $foto = $bill->pembacaanMeter?->fotoMeter;
                    $photoUrl = $foto && $foto->file_path ? url('/api/v1/media/meter-photos/' . $foto->id) : null;
                    $tglCatat = $bill->pembacaanMeter?->tanggal_baca?->format('d M Y');
                    $tglJatuhTempo = $bill->jatuh_tempo?->format('d M Y');
                @endphp
                <div class="kp-card p-3 p-sm-4 mb-3">
                    <div class="d-flex align-items-start justify-content-between gap-2 pb-3 mb-3 border-bottom" style="border-color: var(--kp-border) !important;">
                        <div class="min-w-0">
                            <div class="fw-bold" style="font-size: 0.96rem;">{{ $formatPeriodeIndo($bill->periode) }}</div>
                            <div class="font-mono-tabular mt-0.5" style="font-size: 0.72rem; color: var(--kp-text-muted);">{{ $bill->nomor_tagihan }}</div>
                            @if($tglCatat || $tglJatuhTempo)
                                <div class="d-flex flex-wrap align-items-center gap-2 mt-1.5" style="font-size: 0.72rem; color: var(--kp-text-muted);">
                                    @if($tglCatat)
                                        <span><i class="fa-regular fa-calendar me-1"></i>Dicatat {{ $tglCatat }}</span>
                                    @endif
                                    @if($tglJatuhTempo)
                                        <span><i class="fa-regular fa-clock me-1"></i>Jatuh tempo {{ $tglJatuhTempo }}</span>
                                    @endif
                                </div>
                            @endif
                        </div>
                        <div class="text-end flex-shrink-0">
                            <div class="h5 fw-bold font-mono-tabular mb-1" style="color: var(--kp-primary);">Rp {{ number_format($bill->total_tagihan, 0, ',', '.') }}</div>
                            <span class="kp-pill kp-pill-danger" style="font-size: 0.68rem;">Belum Bayar</span>
                        </div>
                    </div>

                    <div class="row g-2 mb-3 text-center">
                        <div class="col-4">
                            <div class="kp-sub-box py-2 px-2">
                                <div style="font-size: 0.68rem; color: var(--kp-text-muted);">Stan Meter</div>
                                <div class="font-mono-tabular fw-semibold mt-0.5" style="font-size: 0.8rem;">{{ $bill->pembacaanMeter?->stan_lalu ?? 0 }} &rarr; {{ $bill->pembacaanMeter?->stan_kini ?? 0 }}</div>
                            </div>
                        </div>
                        <div class="col-4">
                            <div class="kp-sub-box py-2 px-2">
                                <div style="font-size: 0.68rem; color: var(--kp-text-muted);">Pemakaian</div>
                                <div class="font-mono-tabular fw-semibold mt-0.5" style="font-size: 0.8rem;">{{ $bill->pemakaian_m3 }} m³</div>
                            </div>
                        </div>
                        <div class="col-4">
                            <div class="kp-sub-box py-2 px-2">
                                <div style="font-size: 0.68rem; color: var(--kp-text-muted);">Abodemen</div>
                                <div class="font-mono-tabular fw-semibold mt-0.5" style="font-size: 0.8rem;">Rp {{ number_format($bill->biaya_abodemen, 0, ',', '.') }}</div>
                            </div>
                        </div>
                    </div>

                    <div class="d-flex gap-2">
                        @if($photoUrl)
                            <button type="button" class="btn btn-kp-outline {{ $paymentGatewayEnabled ? 'flex-shrink-0 px-3' : 'flex-grow-1' }}" style="height: 44px;"
                                onclick="openPortalPhoto('{{ $photoUrl }}', 'Periode {{ $bill->periode }}')" title="Lihat Foto Meter">
                                <i class="fa-regular fa-image me-2"></i>{{ $paymentGatewayEnabled ? 'Foto' : 'Lihat Foto Meter' }}
                            </button>
                        @endif
                        @if($paymentGatewayEnabled)
                            <button type="button" class="btn btn-kp-primary flex-grow-1 fw-semibold" style="height: 44px;"
                                onclick="startQrisCheckout({{ $bill->id }}, '{{ $bill->periode }}', {{ $bill->total_tagihan }})">
                                <i class="fa-solid fa-qrcode me-2"></i>Bayar QRIS Cashless
                            </button>
                        @endif
                    </div>
                </div>
            @empty
                <div class="kp-card p-4 text-center">
                    <i class="fa-regular fa-circle-check fa-2x text-success mb-2"></i>
                    <div class="fw-bold small">Semua Tagihan Sudah Lunas</div>
                    <div class="small" style="color: var(--kp-text-muted);">Terima kasih telah membayar tagihan air tepat waktu.</div>
                </div>
            @endforelse
        </div>

        {{-- Riwayat Pembayaran (List Card Rapi di Smartphone, Tabel di Desktop) --}}
        <div class="mb-2 px-1 d-flex align-items-center justify-content-between">
            <h2 class="h6 fw-bold mb-0">Riwayat Pembayaran</h2>
            <span class="small" style="color: var(--kp-text-muted);">{{ $paidBills->count() }} terakhir</span>
        </div>

        @forelse($paidBills as $pb)
            @php
                $pay = $pb->pembayaran->first();
                $foto = $pb->pembacaanMeter?->fotoMeter;
                $photoUrl = $foto && $foto->file_path ? url('/api/v1/media/meter-photos/' . $foto->id) : null;
                $kanalText = match($pay?->kanal_bayar) {
                    'midtrans' => 'Cashless',
                    'tunai_bendahara' => 'Tunai Kantor',
                    'tunai_cater' => 'Tunai Petugas',
                    default => '-',
                };
                $tglBayar = $pay?->tanggal_bayar?->format('d M Y, H:i')
                    ? ($pay->tanggal_bayar->format('d M Y, H:i') . ' WIB')
                    : null;
            @endphp
            <div class="kp-card p-3 mb-2.5">
                <div class="d-flex align-items-start justify-content-between gap-3">
                    <div class="min-w-0">
                        <div class="d-flex align-items-center gap-1.5 flex-wrap">
                            <span class="fw-bold small">{{ $formatPeriodeIndo($pb->periode) }}</span>
                            <span class="kp-pill kp-pill-success" style="font-size: 0.66rem;">LUNAS</span>
                            <span class="kp-pill kp-pill-neutral" style="font-size: 0.66rem;">{{ $kanalText }}</span>
                        </div>
                        <div class="font-mono-tabular mt-1" style="font-size: 0.76rem; color: var(--kp-text-secondary);">
                            {{ $pb->pembacaanMeter?->stan_lalu ?? 0 }} &rarr; {{ $pb->pembacaanMeter?->stan_kini ?? 0 }} m³ ({{ $pb->pemakaian_m3 }} m³)
                        </div>
                        @if($tglBayar)
                            <div class="mt-1" style="font-size: 0.73rem; color: var(--kp-text-muted);">
                                <i class="fa-regular fa-calendar-check me-1 text-success"></i>Dibayar {{ $tglBayar }}
                            </div>
                        @endif
                    </div>
                    <div class="text-end flex-shrink-0">
                        <div class="font-mono-tabular fw-bold mb-2" style="font-size: 0.92rem;">Rp {{ number_format($pb->total_tagihan, 0, ',', '.') }}</div>
                        <div class="d-inline-flex align-items-center gap-1.5">
                            @if($photoUrl)
                                <button type="button" class="btn btn-kp-outline btn-sm"
                                    onclick="openPortalPhoto('{{ $photoUrl }}', 'Periode {{ $pb->periode }}')" title="Foto Meter">
                                    <i class="fa-regular fa-image"></i>
                                </button>
                            @endif
                            <a href="{{ route('portal.bukti-pdf', ['tagihan' => $pb->id, 'id' => $pelanggan->nomor_id_pelanggan]) }}" class="btn btn-kp-outline btn-sm">
                                <i class="fa-regular fa-file-pdf me-1 text-danger"></i>PDF
                            </a>
                        </div>
                    </div>
                </div>
            </div>
        @empty
            <div class="kp-card p-4 text-center small" style="color: var(--kp-text-muted);">
                Belum ada riwayat pembayaran.
            </div>
        @endforelse
    @endif
</div>

{{-- Modal Lightbox Foto Meter --}}
<div class="modal fade" id="portalPhotoModal" tabindex="-1" aria-hidden="true">
    <div class="modal-dialog modal-dialog-centered">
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
        <div class="modal-content p-3 p-sm-4">
            <div class="d-flex align-items-center justify-content-between mb-3">
                <div class="d-flex align-items-center gap-2">
                    <span class="kp-kpi-icon is-blue"><i class="fa-solid fa-qrcode"></i></span>
                    <div>
                        <h5 class="modal-title fw-bold h6 mb-0">Pembayaran Cashless</h5>
                        <div class="small font-mono-tabular" id="mtOrderLabel" style="color: var(--kp-text-muted);">Menyiapkan transaksi...</div>
                    </div>
                </div>
                <button type="button" class="btn-close" data-bs-dismiss="modal" onclick="stopMidtransPoll()"></button>
            </div>

            <div id="mtModalBody">
                <div class="text-center py-4">
                    <div class="spinner-border text-primary mb-2" role="status"></div>
                    <div class="small" style="color: var(--kp-text-muted);">Menghubungi layanan pembayaran Cashless...</div>
                </div>
            </div>
        </div>
    </div>
</div>
@endsection

@section('bottom_nav')
    @include('portal.partials.bottom-nav')
@endsection

@push('scripts')
<script>
var qrisPollTimer = null;
var qrisCountdownTimer = null;
var qrisActiveOrder = null;

function openPortalPhoto(url, label) {
    document.getElementById('portalPhotoImg').src = url;
    document.getElementById('portalPhotoTitle').textContent = 'Bukti Foto Meter - ' + label;
    window.bootstrap.Modal.getOrCreateInstance(document.getElementById('portalPhotoModal')).show();
}

function stopMidtransPoll() {
    if (qrisPollTimer) {
        clearInterval(qrisPollTimer);
        qrisPollTimer = null;
    }
    if (qrisCountdownTimer) {
        clearInterval(qrisCountdownTimer);
        qrisCountdownTimer = null;
    }
}

function formatNominalWithUniqueCode(exactAmount, uniqueCode) {
    var formatted = Number(exactAmount || 0).toLocaleString('id-ID');
    if (!uniqueCode || uniqueCode <= 0 || formatted.length <= 3) {
        return 'Rp ' + formatted;
    }
    var prefix = formatted.slice(0, -3);
    var suffix = formatted.slice(-3);
    return 'Rp ' + prefix + '<span style="background:rgba(245,158,11,0.2);color:#B45309;border-radius:6px;padding:0 4px;">' + suffix + '</span>';
}

function copyExactNominal(amount) {
    var str = String(amount || '');
    if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(str).then(function () {
            var btn = document.getElementById('copyExactBtn');
            if (btn) {
                btn.innerHTML = '<i class="fa-solid fa-check me-1"></i>Nominal Tersalin';
                setTimeout(function () {
                    btn.innerHTML = '<i class="fa-regular fa-copy me-1"></i>Salin Nominal Eksak';
                }, 1800);
            }
        });
    }
}

function startQrisCheckout(tagihanId, periode, nominal) {
    _dispatchQrisCheckout(
        { tagihan_id: tagihanId },
        'Periode ' + periode + ' • Rp ' + Number(nominal).toLocaleString('id-ID')
    );
}

function startQrisCheckoutAll(jumlahTagihan, totalNominal) {
    _dispatchQrisCheckout(
        { pay_all: true },
        'Lunasi Semua (' + jumlahTagihan + ' Bulan) • Rp ' + Number(totalNominal).toLocaleString('id-ID')
    );
}

function _dispatchQrisCheckout(payloadBody, subtitleText) {
    stopMidtransPoll();
    var modalEl = document.getElementById('midtransCheckoutModal');
    var modal = window.bootstrap.Modal.getOrCreateInstance(modalEl);
    var body = document.getElementById('mtModalBody');
    var label = document.getElementById('mtOrderLabel');
    label.textContent = subtitleText;
    body.innerHTML = '<div class="text-center py-4"><div class="spinner-border text-primary mb-2"></div><div class="small text-muted">Menyiapkan QRIS Dinamis...</div></div>';
    modal.show();

    fetch('/api/v1/public/bills/{{ $pelanggan?->nomor_id_pelanggan ?? "" }}/checkout', {
        method: 'POST',
        headers: {
            'Content-Type': 'application/json',
            'Accept': 'application/json'
        },
        body: JSON.stringify(payloadBody)
    })
    .then(function (r) { return r.json().then(function (d) { return { ok: r.ok, data: d }; }); })
    .then(function (res) {
        if (!res.ok || !res.data.success) {
            body.innerHTML = '<div class="alert alert-danger small mb-0">' + (res.data.message || 'Gagal memulai pembayaran QRIS.') + '</div>';
            return;
        }
        var d = res.data.data;
        qrisActiveOrder = d;
        label.textContent = (d.merchant_name || 'KP-SPAMS Tirta Tama') + ' • ' + d.order_id;

        var qrImgHtml = d.qr_svg_data_uri
            ? '<img src="' + d.qr_svg_data_uri + '" alt="QRIS Dinamis" style="width:230px;height:230px;border-radius:14px;border:1px solid var(--kp-border);background:#fff;padding:8px;">'
            : '<div class="alert alert-warning small">QRIS tidak tersedia.</div>';

        var demoBtnHtml = d.is_demo
            ? '<button type="button" class="btn btn-kp-outline btn-sm mt-2" onclick="executeQrisSimulation(\'settlement\')"><i class="fa-solid fa-flask me-1"></i>Simulasikan Dana Masuk (Demo)</button>'
            : '';

        var statusNoticeHtml = '';
        if (d.status_notice && d.status_notice.message) {
            statusNoticeHtml =
                '<div class="alert alert-warning text-start small mb-3" style="border-radius:12px;">' +
                    '<div class="fw-bold mb-1"><i class="fa-solid fa-triangle-exclamation me-1"></i>' + (d.status_notice.title || 'Informasi Status Sambungan') + '</div>' +
                    '<div>' + d.status_notice.message + '</div>' +
                '</div>';
        }

        body.innerHTML =
            '<div class="text-center">' +
                statusNoticeHtml +
                '<div class="mb-2">' + qrImgHtml + '</div>' +
                '<div class="small fw-semibold mb-1">' + (d.merchant_name || 'KP-SPAMS Tirta Tama') + (d.merchant_city ? ' &bull; ' + d.merchant_city : '') + '</div>' +
                '<div class="kp-sub-box p-3 mb-2.5">' +
                    '<div style="font-size:0.72rem;color:var(--kp-text-muted);">Bayar Tepat Sesuai Nominal (Termasuk Kode Unik +' + (d.unique_code || 0) + ')</div>' +
                    '<div class="h4 fw-bold font-mono-tabular my-1" style="color:var(--kp-primary);">' + formatNominalWithUniqueCode(d.gross_amount, d.unique_code) + '</div>' +
                    '<div class="d-flex justify-content-center gap-3 small font-mono-tabular" style="color:var(--kp-text-muted);font-size:0.74rem;">' +
                        '<span>Pokok: Rp ' + Number(d.base_amount || 0).toLocaleString('id-ID') + '</span>' +
                        '<span>Kode Unik: +' + Number(d.unique_code || 0) + '</span>' +
                    '</div>' +
                    '<div class="mt-2">' +
                        '<button type="button" id="copyExactBtn" class="btn btn-kp-outline btn-sm" onclick="copyExactNominal(' + Number(d.gross_amount || 0) + ')"><i class="fa-regular fa-copy me-1"></i>Salin Nominal Eksak</button>' +
                    '</div>' +
                '</div>' +
                '<div class="d-flex align-items-center justify-content-center gap-2 small mb-2" style="color:var(--kp-text-muted);">' +
                    '<span class="spinner-border spinner-border-sm text-primary" role="status"></span>' +
                    '<span>Menunggu pembayaran otomatis... <strong id="qrisCountdown" class="font-mono-tabular"></strong></span>' +
                '</div>' +
                '<div class="d-grid gap-2">' +
                    '<button type="button" class="btn btn-kp-primary btn-sm" onclick="pollQrisStatusOnce(true)"><i class="fa-solid fa-rotate me-1"></i>Saya Sudah Bayar (Cek Status)</button>' +
                    demoBtnHtml +
                '</div>' +
            '</div>';

        startCountdown(d.expired_at);
        beginPolling(d.status_url);
    })
    .catch(function () {
        body.innerHTML = '<div class="alert alert-danger small mb-0">Gagal terhubung ke server pembayaran.</div>';
    });
}

function startCountdown(expiredIso) {
    if (!expiredIso) return;
    var expiresAt = new Date(expiredIso).getTime();
    function tick() {
        var el = document.getElementById('qrisCountdown');
        if (!el) return;
        var diff = Math.max(0, Math.floor((expiresAt - Date.now()) / 1000));
        var mins = String(Math.floor(diff / 60)).padStart(2, '0');
        var secs = String(diff % 60).padStart(2, '0');
        el.textContent = '(' + mins + ':' + secs + ')';
        if (diff <= 0) {
            clearInterval(qrisCountdownTimer);
            qrisCountdownTimer = null;
        }
    }
    tick();
    qrisCountdownTimer = setInterval(tick, 1000);
}

function executeQrisSimulation(targetStatus) {
    if (!qrisActiveOrder) return;
    fetch(qrisActiveOrder.simulate_url, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
        body: JSON.stringify({ status: targetStatus })
    })
    .then(function () { pollQrisStatusOnce(true); });
}

function pollQrisStatusOnce(manual) {
    if (!qrisActiveOrder || !qrisActiveOrder.status_url) return;
    var body = document.getElementById('mtModalBody');
    fetch(qrisActiveOrder.status_url, { headers: { 'Accept': 'application/json' } })
        .then(function (r) { return r.json(); })
        .then(function (res) {
            if (!res.success || !res.data) return;
            var st = res.data;
            if (st.is_paid) {
                stopMidtransPoll();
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

                var postPayNoticeHtml = '';
                if (qrisActiveOrder && qrisActiveOrder.status_notice && qrisActiveOrder.status_notice.post_payment_message) {
                    postPayNoticeHtml =
                        '<div class="alert alert-warning text-start small mb-3" style="border-radius:12px;">' +
                            '<div class="fw-bold mb-1"><i class="fa-solid fa-circle-info me-1"></i>Info Pengaktifan Kembali</div>' +
                            '<div>' + qrisActiveOrder.status_notice.post_payment_message + '</div>' +
                        '</div>';
                }

                body.innerHTML =
                    '<div class="text-center py-3">' +
                        '<div class="kp-kpi-icon is-green mx-auto mb-3" style="width:52px;height:52px;font-size:1.4rem;"><i class="fa-solid fa-check"></i></div>' +
                        '<h5 class="fw-bold mb-1">' + (payItems.length > 1 ? (payItems.length + ' Tagihan Lunas!') : 'Pembayaran Lunas!') + '</h5>' +
                        (payItems.length <= 1 ? '<div class="small text-muted mb-3">No. Bukti <strong class="font-mono-tabular">' + (st.nomor_bukti || '-') + '</strong></div>' : '<div class="small text-muted mb-2">Total Rp ' + Number(st.base_amount || st.gross_amount || 0).toLocaleString('id-ID') + ' terverifikasi otomatis</div>') +
                        postPayNoticeHtml +
                        receiptListHtml +
                        '<div class="d-grid gap-2">' +
                            (payItems.length <= 1 && st.bukti_pdf_url ? '<a href="' + st.bukti_pdf_url + '" class="btn btn-kp-primary"><i class="fa-regular fa-file-pdf me-1"></i>Unduh Bukti Lunas PDF</a>' : '') +
                            '<button type="button" class="btn btn-kp-outline" onclick="window.location.reload()">Perbarui Tagihan</button>' +
                        '</div>' +
                    '</div>';
            } else if (['expire', 'cancel', 'deny', 'failure'].indexOf(st.transaction_status) !== -1) {
                stopMidtransPoll();
                body.innerHTML =
                    '<div class="text-center py-3">' +
                        '<div class="kp-kpi-icon is-red mx-auto mb-3" style="width:52px;height:52px;font-size:1.4rem;"><i class="fa-solid fa-clock"></i></div>' +
                        '<h5 class="fw-bold mb-1">QRIS Kedaluwarsa / Dibatalkan</h5>' +
                        '<div class="small text-muted mb-3">Tagihan tetap berstatus Belum Bayar. Silakan buat QRIS baru jika ingin melanjutkan.</div>' +
                        '<button type="button" class="btn btn-kp-outline" data-bs-dismiss="modal">Tutup</button>' +
                    '</div>';
            }
        });
}

function beginPolling(statusUrl) {
    if (qrisPollTimer) {
        clearInterval(qrisPollTimer);
        qrisPollTimer = null;
    }
    qrisPollTimer = setInterval(function () { pollQrisStatusOnce(false); }, 3000);
}
</script>
@endpush
