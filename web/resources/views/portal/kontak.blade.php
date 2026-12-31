@extends('layouts.app')

@section('title', 'Kontak & Bantuan')
@section('no_sidebar', true)

@section('portal_header')
    @include('portal.partials.header')
@endsection

@section('content')
<div class="kp-portal-container py-1 py-md-2">
    <div class="mb-4">
        <h1 class="h4 fw-bold mb-1" style="letter-spacing: -0.02em;">Kontak &amp; Bantuan Tirta Tama</h1>
        <p class="small mb-0" style="color: var(--kp-text-muted);">
            Layanan Pengaduan &amp; Informasi Pelanggan Desa Tanjung Makmur
        </p>
    </div>

    {{-- Kartu Alamat & Jam Layanan (Persis Mockup Kontak Mobile/Desktop) --}}
    <div class="kp-card p-4 mb-3">
        <div class="d-flex align-items-start gap-3 mb-3">
            <div class="kp-kpi-icon is-blue"><i class="fa-solid fa-location-dot"></i></div>
            <div>
                <div class="fw-bold small mb-1">Alamat Kantor</div>
                <div class="small" style="color: var(--kp-text-muted);">
                    Jalan Blok H RT 003/RW 004, Dusun Setia Tama, Desa Tanjung Makmur, Kec. Sinar Peninjauan, Kab. Ogan Komering Ulu (OKU), Sumatera Selatan 32191
                </div>
            </div>
        </div>
        <div class="d-flex align-items-start gap-3 pt-3 border-top" style="border-color: var(--kp-border) !important;">
            <div class="kp-kpi-icon is-blue"><i class="fa-regular fa-clock"></i></div>
            <div>
                <div class="fw-bold small mb-1">Jam Layanan</div>
                <div class="small" style="color: var(--kp-text-muted);">Senin–Sabtu, 08.00–15.00 WIB</div>
            </div>
        </div>
    </div>

    <div class="kp-card p-4 mb-4">
        <div class="d-flex align-items-start gap-3">
            <div class="kp-kpi-icon is-green"><i class="fa-solid fa-users"></i></div>
            <div>
                <div class="fw-bold small mb-1">Unit Tata Usaha &amp; Administrasi</div>
                <div class="small" style="color: var(--kp-text-muted);">
                    Melayani informasi pelanggan, pengaduan pencatatan meter, pendaftaran sambungan baru, dan administrasi umum KP-SPAMS Tirta Tama.
                </div>
            </div>
        </div>
    </div>

    @php
        $waRaw = preg_replace('/\D+/', '', (string) config('services.kpspams.whatsapp', ''));
        if (str_starts_with($waRaw, '0')) {
            $waRaw = '62' . substr($waRaw, 1);
        }
        $waAvailable = strlen($waRaw) >= 10;
    @endphp

    @if($waAvailable)
        <div class="d-grid mb-2">
            <a href="https://wa.me/{{ $waRaw }}?text=Halo%20KP-SPAMS%20Tirta%20Tama%2C%20saya%20ingin%20bertanya%20mengenai%20tagihan%20air." target="_blank" rel="noopener" class="btn btn-kp-primary py-2.5">
                <i class="fa-brands fa-whatsapp me-2"></i>Hubungi via WhatsApp
            </a>
        </div>
        <p class="text-center small" style="color: var(--kp-text-muted);">
            Respons cepat pada jam operasional kerja &middot; KP-SPAMS Tirta Tama Desa Tanjung Makmur
        </p>
    @else
        <div class="kp-card p-3 mb-2 text-center small" style="color: var(--kp-text-muted);">
            <i class="fa-solid fa-circle-info me-1" style="color: var(--kp-primary);"></i>
            Layanan pengaduan tersedia langsung di Kantor KP-SPAMS Tirta Tama pada jam layanan atau melalui petugas Cater di jalur Anda.
        </div>
    @endif
</div>
@endsection

@section('bottom_nav')
    @include('portal.partials.bottom-nav')
@endsection
