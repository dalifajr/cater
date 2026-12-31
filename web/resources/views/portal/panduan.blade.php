@extends('layouts.app')

@section('title', 'Panduan Pembayaran')
@section('no_sidebar', true)

@section('portal_header')
    @include('portal.partials.header')
@endsection

@section('content')
<div class="kp-portal-container py-1 py-md-2">
    <div class="mb-4">
        <h1 class="h4 fw-bold mb-1" style="letter-spacing: -0.02em;">Panduan Cek &amp; Bayar Tagihan</h1>
        <p class="small mb-0" style="color: var(--kp-text-muted);">
            Ikuti 4 langkah mudah tanpa perlu membuat akun atau login
        </p>
    </div>

    {{-- 4 Kartu Langkah Bernomor --}}
    <div class="row g-3 mb-4">
        <div class="col-12 col-md-6">
            <div class="kp-card p-3 p-sm-4 h-100">
                <span class="kp-pill kp-pill-primary font-mono-tabular mb-2">Langkah 01</span>
                <h2 class="h6 fw-bold mb-1">Siapkan Nomor ID Pelanggan</h2>
                <p class="small mb-0" style="color: var(--kp-text-muted);">
                    Tertera pada kartu pelanggan atau struk pembayaran sebelumnya (6 digit: 2 digit jalur + 4 digit nomor urutan, contoh <span class="font-mono-tabular">010001</span>).
                </p>
            </div>
        </div>
        <div class="col-12 col-md-6">
            <div class="kp-card p-3 p-sm-4 h-100">
                <span class="kp-pill kp-pill-primary font-mono-tabular mb-2">Langkah 02</span>
                <h2 class="h6 fw-bold mb-1">Cek Tagihan &amp; Foto Meter</h2>
                <p class="small mb-0" style="color: var(--kp-text-muted);">
                    Masukkan ID di beranda untuk melihat rincian pemakaian air, biaya tetap abodemen (Rp 5.000), dan bukti foto meter air Anda.
                </p>
            </div>
        </div>
        <div class="col-12 col-md-6">
            <div class="kp-card p-3 p-sm-4 h-100">
                <span class="kp-pill kp-pill-primary font-mono-tabular mb-2">Langkah 03</span>
                <h2 class="h6 fw-bold mb-1">Pilih Pembayaran Cashless</h2>
                <p class="small mb-0" style="color: var(--kp-text-muted);">
                    Bayar secara aman via QRIS (GoPay, OVO, DANA, mobile banking) atau Virtual Account bank yang tersedia.
                </p>
            </div>
        </div>
        <div class="col-12 col-md-6">
            <div class="kp-card p-3 p-sm-4 h-100">
                <span class="kp-pill kp-pill-primary font-mono-tabular mb-2">Langkah 04</span>
                <h2 class="h6 fw-bold mb-1">Status Lunas Otomatis</h2>
                <p class="small mb-0" style="color: var(--kp-text-muted);">
                    Tagihan langsung terverifikasi dan tercatat lunas secara otomatis setelah pembayaran berhasil beserta bukti bayar digital.
                </p>
            </div>
        </div>
    </div>

    {{-- FAQ Accordion (Persis Mockup) --}}
    <div class="kp-card p-4">
        <h2 class="h6 fw-bold mb-3">Pertanyaan Sering Diajukan (FAQ)</h2>
        <div class="accordion accordion-flush" id="faqAccordion">
            <div class="accordion-item bg-transparent border-bottom" style="border-color: var(--kp-border) !important;">
                <h3 class="accordion-header">
                    <button class="accordion-button collapsed bg-transparent px-0 fw-semibold small" style="color: var(--kp-text);" type="button" data-bs-toggle="collapse" data-bs-target="#faq1">
                        Bagaimana jika saya lupa Nomor ID Pelanggan?
                    </button>
                </h3>
                <div id="faq1" class="accordion-collapse collapse" data-bs-parent="#faqAccordion">
                    <div class="accordion-body px-0 pt-0 small" style="color: var(--kp-text-muted);">
                        Anda dapat melihat Nomor ID 6 digit pada struk cetak dari petugas Cater bulan sebelumnya, atau menghubungi Unit Tata Usaha KP-SPAMS Tirta Tama pada halaman <a href="{{ route('portal.kontak') }}">Kontak &amp; Bantuan</a>.
                    </div>
                </div>
            </div>
            <div class="accordion-item bg-transparent border-bottom" style="border-color: var(--kp-border) !important;">
                <h3 class="accordion-header">
                    <button class="accordion-button collapsed bg-transparent px-0 fw-semibold small" style="color: var(--kp-text);" type="button" data-bs-toggle="collapse" data-bs-target="#faq2">
                        Berapa lama status pembayaran berubah menjadi lunas?
                    </button>
                </h3>
                <div id="faq2" class="accordion-collapse collapse" data-bs-parent="#faqAccordion">
                    <div class="accordion-body px-0 pt-0 small" style="color: var(--kp-text-muted);">
                        Untuk pembayaran Cashless (QRIS / Virtual Account), status berubah menjadi <strong>Lunas</strong> secara otomatis dalam hitungan detik setelah transaksi berhasil. Untuk pembayaran tunai melalui Petugas Cater maupun langsung di kantor, status tagihan Anda juga langsung tercatat <strong>Lunas</strong> beserta bukti pembayaran resmi.
                    </div>
                </div>
            </div>
            <div class="accordion-item bg-transparent">
                <h3 class="accordion-header">
                    <button class="accordion-button collapsed bg-transparent px-0 fw-semibold small" style="color: var(--kp-text);" type="button" data-bs-toggle="collapse" data-bs-target="#faq3">
                        Apakah ada biaya tambahan untuk pembayaran online?
                    </button>
                </h3>
                <div id="faq3" class="accordion-collapse collapse" data-bs-parent="#faqAccordion">
                    <div class="accordion-body px-0 pt-0 small" style="color: var(--kp-text-muted);">
                        Rincian tagihan KP-SPAMS Tirta Tama terdiri dari biaya pemakaian air (m³ &times; tarif golongan) ditambah biaya tetap (abodemen) Rp 5.000. Seluruh komponen ditampilkan transparan sebelum Anda membayar.
                    </div>
                </div>
            </div>
        </div>
    </div>
</div>
@endsection

@section('bottom_nav')
    @include('portal.partials.bottom-nav')
@endsection
