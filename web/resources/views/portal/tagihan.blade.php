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
                inputmode="tel"
                maxlength="20"
                value="{{ $queryId }}"
                autocomplete="off"
                class="form-control kp-input font-mono-tabular fw-semibold flex-grow-1"
                style="height: 44px; letter-spacing: 0.04em;"
                placeholder="ID 6 digit atau Nomor WA (08...)"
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
        <div class="alert alert-danger d-flex flex-column flex-sm-row align-items-start align-items-sm-center justify-content-between gap-2 small mb-3" style="border-radius: 12px;" role="alert">
            <div class="d-flex align-items-start gap-2">
                <i class="fa-solid fa-circle-exclamation mt-0.5 flex-shrink-0"></i>
                <span>{{ $errorMsg }}</span>
            </div>
            @if(!empty($showWaRegisterHint))
                <a href="{{ route('portal.isi-wa') }}" class="btn btn-sm btn-outline-danger flex-shrink-0 fw-semibold">
                    <i class="fa-brands fa-whatsapp me-1"></i>Daftar Nomor WA
                </a>
            @endif
        </div>
    @endif

    @if($matchedCustomers->isNotEmpty())
        <div class="kp-card p-3 p-sm-4 mb-3">
            <div class="d-flex align-items-center gap-2 mb-2">
                <div class="kp-kpi-icon is-blue flex-shrink-0" style="width: 34px; height: 34px; font-size: 0.9rem;">
                    <i class="fa-solid fa-users"></i>
                </div>
                <div>
                    <div class="fw-bold small">Ditemukan {{ $matchedCustomers->count() }} Sambungan Meter</div>
                    <div style="font-size: 0.76rem; color: var(--kp-text-muted);">Pilih salah satu meter yang ingin dilihat tagihannya.</div>
                </div>
            </div>
            <div class="d-flex flex-column gap-2 mt-3">
                @foreach($matchedCustomers as $mc)
                    <a href="{{ route('portal.check', ['id' => $mc['nomor_id_pelanggan']]) }}"
                        class="text-decoration-none p-3 d-flex align-items-center justify-content-between gap-2"
                        style="border: 1px solid var(--kp-border); border-radius: 12px; color: inherit; background: var(--kp-surface-sub, #f8fafc);">
                        <div class="min-w-0">
                            <div class="d-flex align-items-center gap-1.5 flex-wrap mb-1">
                                <span class="kp-pill kp-pill-primary font-mono-tabular">{{ $mc['nomor_id_pelanggan'] }}</span>
                                <span class="kp-pill kp-pill-neutral">{{ $mc['nama_jalur'] }}</span>
                                <span class="kp-pill kp-pill-neutral">{{ $mc['nama_golongan'] }}</span>
                            </div>
                            <div class="fw-bold small text-truncate">{{ $mc['masked_name'] }}</div>
                            <div style="font-size: 0.75rem; color: var(--kp-text-muted);" class="text-truncate">{{ $mc['masked_address'] }}</div>
                        </div>
                        <div class="text-end flex-shrink-0">
                            @if($mc['unpaid_count'] > 0)
                                <div class="font-mono-tabular fw-bold small text-danger">Rp {{ number_format($mc['unpaid_total'], 0, ',', '.') }}</div>
                                <span class="kp-pill kp-pill-danger" style="font-size: 0.65rem;">{{ $mc['unpaid_count'] }} Tagihan</span>
                            @else
                                <span class="kp-pill kp-pill-success" style="font-size: 0.68rem;">Lunas</span>
                            @endif
                        </div>
                    </a>
                @endforeach
            </div>
        </div>
    @endif

    @if(!$pelanggan && !$errorMsg && $matchedCustomers->isEmpty())
        <div class="kp-card p-4 text-center">
            <div class="kp-kpi-icon is-blue mx-auto mb-2" style="width: 44px; height: 44px;">
                <i class="fa-solid fa-receipt"></i>
            </div>
            <div class="fw-bold mb-1">Masukkan ID Pelanggan atau Nomor WA</div>
            <div class="small" style="color: var(--kp-text-muted);">
                Contoh ID: <span class="font-mono-tabular fw-semibold" style="color: var(--kp-primary);">010001</span> atau Nomor WA: <span class="font-mono-tabular fw-semibold" style="color: var(--kp-primary);">0812xxxxxxxx</span>. Rincian pemakaian, bukti foto meter, dan pembayaran akan muncul di sini.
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
                        <a href="{{ route('portal.pay-qris', ['id' => $pelanggan->nomor_id_pelanggan, 'pay_all' => 1]) }}"
                            class="btn btn-kp-primary fw-semibold d-flex align-items-center justify-content-center" style="height: 44px;">
                            <i class="fa-solid fa-layer-group me-2"></i>Lunasi Semua Tagihan ({{ $unpaidBills->count() }} Bulan &bull; Rp {{ number_format($unpaidBills->sum('total_tagihan'), 0, ',', '.') }})
                        </a>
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
                            <a href="{{ route('portal.pay-qris', ['id' => $pelanggan->nomor_id_pelanggan, 'tagihan_id' => $bill->id]) }}"
                                class="btn btn-kp-primary flex-grow-1 fw-semibold d-flex align-items-center justify-content-center" style="height: 44px;">
                                <i class="fa-solid fa-qrcode me-2"></i>Bayar QRIS Cashless
                            </a>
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
@endsection

@section('bottom_nav')
    @include('portal.partials.bottom-nav')
@endsection

@push('scripts')
<script>
function openPortalPhoto(url, label) {
    document.getElementById('portalPhotoImg').src = url;
    document.getElementById('portalPhotoTitle').textContent = 'Bukti Foto Meter - ' + label;
    window.bootstrap.Modal.getOrCreateInstance(document.getElementById('portalPhotoModal')).show();
}
</script>
@endpush
