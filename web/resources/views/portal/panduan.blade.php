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
                <h2 class="h6 fw-bold mb-1">Siapkan ID Pelanggan atau Nomor WA</h2>
                <p class="small mb-0" style="color: var(--kp-text-muted);">
                    Gunakan <strong>ID Pelanggan 6 digit</strong> pada kartu/struk sebelumnya (contoh <span class="font-mono-tabular">010001</span>), atau gunakan <strong>nomor WhatsApp terdaftar</strong> (<span class="font-mono-tabular">08...</span>, <span class="font-mono-tabular">628...</span>, atau <span class="font-mono-tabular">+62 8...</span>). Belum mendaftarkan WA? Isi melalui <a href="{{ route('portal.isi-wa') }}">laman daftar nomor WA</a>.
                </p>
            </div>
        </div>
        <div class="col-12 col-md-6">
            <div class="kp-card p-3 p-sm-4 h-100">
                <span class="kp-pill kp-pill-primary font-mono-tabular mb-2">Langkah 02</span>
                <h2 class="h6 fw-bold mb-1">Cek Tagihan &amp; Bukti Foto Meter</h2>
                <p class="small mb-0" style="color: var(--kp-text-muted);">
                    Masukkan ID atau nomor WA di beranda. Jika 1 nomor WA terhubung ke beberapa sambungan, pilih meteran dari daftar. Anda dapat melihat rincian pemakaian (m³), biaya tetap (abodemen), serta foto meter air sebagai bukti pencatatan.
                </p>
            </div>
        </div>
        <div class="col-12 col-md-6">
            <div class="kp-card p-3 p-sm-4 h-100">
                <span class="kp-pill kp-pill-primary font-mono-tabular mb-2">Langkah 03</span>
                <h2 class="h6 fw-bold mb-1">Bayar di Laman QRIS Khusus</h2>
                <p class="small mb-0" style="color: var(--kp-text-muted);">
                    Tekan <strong>Bayar QRIS Cashless</strong> (per bulan) atau <strong>Lunasi Semua Tagihan</strong> (beberapa bulan sekaligus) untuk membuka laman QRIS. Pindai dengan DANA, GoPay, OVO, ShopeePay, atau mobile banking dan bayar sesuai <strong>nominal tepat beserta 3 digit kode unik</strong>.
                </p>
            </div>
        </div>
        <div class="col-12 col-md-6">
            <div class="kp-card p-3 p-sm-4 h-100">
                <span class="kp-pill kp-pill-primary font-mono-tabular mb-2">Langkah 04</span>
                <h2 class="h6 fw-bold mb-1">Status Lunas &amp; Bukti PDF</h2>
                <p class="small mb-0" style="color: var(--kp-text-muted);">
                    Setelah pembayaran terverifikasi otomatis, status tagihan langsung berubah menjadi <strong>Lunas</strong> dan Anda dapat mengunduh <strong>bukti pembayaran PDF</strong> resmi langsung dari riwayat tagihan.
                </p>
            </div>
        </div>
    </div>

    {{-- FAQ Accordion --}}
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
                        Anda bisa langsung mencari tagihan menggunakan <strong>nomor WhatsApp yang sudah terdaftar</strong>. Jika nomor WA belum terdaftar, silakan daftarkan melalui <a href="{{ route('portal.isi-wa') }}">laman daftar nomor WA</a>, cek struk cetak bulan sebelumnya, atau hubungi pengurus pada halaman <a href="{{ route('portal.kontak') }}">Kontak &amp; Bantuan</a>.
                    </div>
                </div>
            </div>
            <div class="accordion-item bg-transparent border-bottom" style="border-color: var(--kp-border) !important;">
                <h3 class="accordion-header">
                    <button class="accordion-button collapsed bg-transparent px-0 fw-semibold small" style="color: var(--kp-text);" type="button" data-bs-toggle="collapse" data-bs-target="#faqMultiWa">
                        Bagaimana jika 1 nomor WA dipakai untuk lebih dari satu meteran?
                    </button>
                </h3>
                <div id="faqMultiWa" class="accordion-collapse collapse" data-bs-parent="#faqAccordion">
                    <div class="accordion-body px-0 pt-0 small" style="color: var(--kp-text-muted);">
                        Saat Anda mencari dengan nomor WA tersebut, portal akan menampilkan daftar seluruh sambungan yang terhubung lengkap dengan ID, jalur, golongan, dan jumlah tagihan belum bayar. Cukup ketuk salah satu sambungan untuk membuka rinciannya.
                    </div>
                </div>
            </div>
            <div class="accordion-item bg-transparent border-bottom" style="border-color: var(--kp-border) !important;">
                <h3 class="accordion-header">
                    <button class="accordion-button collapsed bg-transparent px-0 fw-semibold small" style="color: var(--kp-text);" type="button" data-bs-toggle="collapse" data-bs-target="#faqKodeUnik">
                        Mengapa nominal QRIS memiliki 3 digit tambahan di belakang?
                    </button>
                </h3>
                <div id="faqKodeUnik" class="accordion-collapse collapse" data-bs-parent="#faqAccordion">
                    <div class="accordion-body px-0 pt-0 small" style="color: var(--kp-text-muted);">
                        Tiga digit tambahan tersebut adalah <strong>kode unik verifikasi</strong> agar sistem dapat mengenali pembayaran Anda secara otomatis tanpa perlu mengirim bukti transfer manual. Pastikan nominal yang ditransfer sama persis dengan yang tertera pada laman QRIS.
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
                        Untuk pembayaran Cashless (QRIS) dengan nominal tepat sesuai kode unik, status berubah menjadi <strong>Lunas</strong> secara otomatis dalam hitungan detik setelah transaksi berhasil. Untuk pembayaran tunai melalui Petugas Cater maupun langsung di kantor Bendahara, status tagihan juga langsung tercatat <strong>Lunas</strong> beserta bukti pembayaran resmi.
                    </div>
                </div>
            </div>
            <div class="accordion-item bg-transparent">
                <h3 class="accordion-header">
                    <button class="accordion-button collapsed bg-transparent px-0 fw-semibold small" style="color: var(--kp-text);" type="button" data-bs-toggle="collapse" data-bs-target="#faq3">
                        Bagaimana jika pembayaran QRIS tidak langsung terverifikasi atau sambungan putus sementara?
                    </button>
                </h3>
                <div id="faq3" class="accordion-collapse collapse" data-bs-parent="#faqAccordion">
                    <div class="accordion-body px-0 pt-0 small" style="color: var(--kp-text-muted);">
                        Cek kembali nominal yang dibayar lalu segarkan halaman QRIS. Jika masih berstatus menunggu atau sambungan Anda berstatus <strong>Putus Sementara</strong> (menunggak 3 bulan berturut-turut), silakan lunasi tunggakan tersisa dan konfirmasi ke pengurus melalui halaman <a href="{{ route('portal.kontak') }}">Kontak &amp; Bantuan</a> untuk proses pengaktifan kembali.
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
