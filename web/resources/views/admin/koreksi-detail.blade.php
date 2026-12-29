@extends('admin.layout')

@section('title', 'Detail Laporan Salah Catat')
@section('breadcrumb', 'Laporan Salah Catat / Detail')
@section('page_heading', 'Detail Laporan Salah Catat')

@section('page_cta')
    <a href="{{ route('admin.koreksi.index') }}" class="btn btn-kp-outline btn-sm">
        <i class="fa-solid fa-arrow-left me-1"></i>Kembali ke Daftar
    </a>
@endsection

@section('content')
@php
    $reading = $koreksi->pembacaanMeter;
    $pelanggan = $reading?->pelanggan;
    $bill = $reading?->tagihan;
    $foto = $reading?->fotoMeter;
    $usulan = $koreksi->nilai_sesudah['stan_kini_usulan'] ?? null;
    $stanLama = $koreksi->nilai_sebelum['stan_kini'] ?? ($reading?->stan_kini ?? 0);
    $statusPill = match($koreksi->status) {
        'disetujui' => 'kp-pill-success',
        'ditolak' => 'kp-pill-danger',
        default => 'kp-pill-warning',
    };
@endphp

<div class="kp-card p-4">
    <div class="row g-4 align-items-start">
        <div class="col-12 col-lg-8">
            <div class="d-flex flex-wrap align-items-center gap-2 mb-1">
                <h2 class="h5 fw-bold mb-0">
                    Permohonan Koreksi Meter &middot; ID
                    <span class="font-mono-tabular" style="color: var(--kp-primary);">{{ $pelanggan?->nomor_id_pelanggan ?? '-' }}</span>
                </h2>
                <span class="kp-pill {{ $statusPill }}">{{ ucfirst($koreksi->status) }}</span>
            </div>
            <div class="small mb-3" style="color: var(--kp-text-muted);">
                Diajukan oleh <strong>{{ $koreksi->pemohon?->name ?? '-' }}</strong> &middot;
                {{ $pelanggan?->nama_lengkap ?? '-' }}
                @if($pelanggan?->jalur)
                    (Jalur {{ $pelanggan->jalur->kode_jalur }})
                @endif
                &middot; Periode <span class="font-mono-tabular">{{ $reading?->periode ?? '-' }}</span> &middot;
                {{ $koreksi->created_at?->format('d M Y, H:i') }} WIB
            </div>

            <div class="row g-2 mb-3">
                <div class="col-12 col-sm-6">
                    <div class="kp-sub-box h-100">
                        <div class="small" style="color: var(--kp-text-muted);">Angka Meter</div>
                        <div class="fw-bold font-mono-tabular fs-5 mt-1">
                            {{ $stanLama }} m³
                            &rarr;
                            <span style="color: var(--kp-primary);">
                                {{ $usulan !== null ? $usulan . ' m³' : 'Menunggu verifikasi' }}
                            </span>
                        </div>
                        <div class="small mt-1" style="color: var(--kp-text-muted);">
                            Stan lalu: <span class="font-mono-tabular">{{ $reading?->stan_lalu ?? 0 }} m³</span>
                        </div>
                    </div>
                </div>
                <div class="col-12 col-sm-6">
                    <div class="kp-sub-box h-100">
                        <div class="small" style="color: var(--kp-text-muted);">Tagihan Saat Ini</div>
                        <div class="fw-bold font-mono-tabular fs-5 mt-1">
                            Rp {{ number_format($bill?->total_tagihan ?? 0, 0, ',', '.') }}
                            <span class="kp-pill kp-pill-neutral ms-1" style="font-size: 0.68rem;">{{ $bill?->status ?? '-' }}</span>
                        </div>
                        <div class="small mt-1" style="color: var(--kp-text-muted);">
                            Pemakaian tercatat: <span class="font-mono-tabular">{{ $reading?->pemakaian_m3 ?? 0 }} m³</span>
                        </div>
                    </div>
                </div>
            </div>

            <div class="kp-sub-box">
                <div class="small fw-semibold mb-1">Alasan Laporan Cater</div>
                <div class="small" style="color: var(--kp-text-secondary);">{{ $koreksi->alasan_koreksi }}</div>
            </div>
        </div>

        <div class="col-12 col-lg-4">
            @if($foto && $foto->file_path)
                <div class="kp-sub-box p-2 text-center">
                    <a href="{{ \Illuminate\Support\Facades\Storage::disk('public')->url($foto->file_path) }}" target="_blank" rel="noopener">
                        <img src="{{ \Illuminate\Support\Facades\Storage::disk('public')->url($foto->file_path) }}" alt="Bukti Foto Meter" class="img-fluid rounded mb-2" style="max-height: 240px; object-fit: cover; width: 100%;">
                    </a>
                    <div class="small fw-semibold">Bukti Foto Meter</div>
                    <a href="{{ \Illuminate\Support\Facades\Storage::disk('public')->url($foto->file_path) }}" target="_blank" rel="noopener" class="small text-decoration-none" style="color: var(--kp-primary);">
                        Buka ukuran penuh &rarr;
                    </a>
                </div>
            @else
                <div class="kp-sub-box text-center py-5 small" style="color: var(--kp-text-muted);">
                    <i class="fa-regular fa-image fa-2x mb-2 d-block"></i>
                    Foto meter belum tersedia
                </div>
            @endif
        </div>
    </div>

    @if($koreksi->status === 'menunggu')
        <div class="kp-banner-warning py-2 px-3 small mt-4">
            <i class="fa-solid fa-shield-halved me-1"></i>
            Sesuai pembagian kewenangan (<strong>Tabel 3.2</strong>), Admin Tata Usaha memverifikasi bukti foto dan meneruskan rekomendasi ke <strong>Pimpinan (Ketua)</strong>. Perubahan angka meter &amp; tagihan baru berlaku setelah disetujui Pimpinan.
        </div>
        @if(!empty($koreksi->nilai_sesudah['rekomendasi_admin']))
            <div class="kp-sub-box mt-3 small">
                <strong>Rekomendasi Admin Tercatat:</strong>
                <span class="kp-pill kp-pill-primary ms-1">{{ strtoupper($koreksi->nilai_sesudah['rekomendasi_admin']) }}</span>
                @if(isset($koreksi->nilai_sesudah['stan_kini_rekomendasi_admin']))
                    &middot; Usulan stan: <strong class="font-mono-tabular">{{ $koreksi->nilai_sesudah['stan_kini_rekomendasi_admin'] }} m³</strong>
                @endif
                <div class="mt-1" style="color: var(--kp-text-muted);">
                    Oleh {{ $koreksi->nilai_sesudah['diverifikasi_admin_oleh'] ?? 'Admin' }} &middot; {{ $koreksi->nilai_sesudah['catatan_admin'] ?? '-' }}
                    &mdash; <em>Menunggu keputusan final Pimpinan (Ketua)</em>.
                </div>
            </div>
        @endif
        <form method="POST" action="{{ route('admin.koreksi.resolve', $koreksi) }}" class="row g-2 align-items-end mt-3 pt-3 border-top" style="border-color: var(--kp-border) !important;">
            @csrf
            <div class="col-12 col-md-3">
                <label class="form-label small fw-semibold mb-1" for="stan_kini_baru">Rekomendasi Stan Kini (m³)</label>
                <input type="number" id="stan_kini_baru" name="stan_kini_baru" min="0" value="{{ $koreksi->nilai_sesudah['stan_kini_rekomendasi_admin'] ?? $usulan ?? ($reading?->stan_kini ?? 0) }}" class="form-control kp-input font-mono-tabular" required>
            </div>
            <div class="col-12 col-md-5">
                <label class="form-label small fw-semibold mb-1" for="catatan_admin">Catatan Verifikasi Admin</label>
                <input type="text" id="catatan_admin" name="catatan_admin" value="{{ $koreksi->nilai_sesudah['catatan_admin'] ?? '' }}" class="form-control kp-input" placeholder="Diverifikasi sesuai foto fisik meter...">
            </div>
            <div class="col-12 col-md-4 d-flex gap-2 justify-content-end">
                <button type="submit" name="aksi" value="tolak" class="btn btn-kp-outline">Rekomendasi Tolak</button>
                <button type="submit" name="aksi" value="koreksi" class="btn btn-kp-primary">Teruskan ke Pimpinan</button>
            </div>
        </form>
    @else
        <div class="small mt-4 pt-3 border-top" style="border-color: var(--kp-border) !important; color: var(--kp-text-muted);">
            Diproses oleh <strong>{{ $koreksi->penyetuju?->name ?? '-' }}</strong>
            ({{ $koreksi->disetujui_pada?->format('d M Y, H:i') }}) &middot;
            Catatan: {{ $koreksi->catatan_pimpinan ?? '-' }}
            @if(isset($koreksi->nilai_sesudah['stan_kini_final']))
                &middot; Stan final: <strong class="font-mono-tabular">{{ $koreksi->nilai_sesudah['stan_kini_final'] }} m³</strong>
            @endif
        </div>
    @endif
</div>
@endsection
