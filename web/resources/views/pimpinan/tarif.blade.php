@extends('pimpinan.layout')

@section('title', 'Persetujuan Tarif')
@section('breadcrumb', 'Persetujuan Tarif')
@section('page_heading', 'Persetujuan Perubahan Versi Tarif')
@section('page_subtitle', 'Tinjau perbandingan tarif aktif vs usulan baru dari Admin Tata Usaha sebelum diaktifkan')

@section('content')
<div class="kp-banner-info mb-4 d-flex align-items-center gap-2">
    <i class="fa-solid fa-shield-halved"></i>
    <span>
        <strong>Jaminan Integritas Riwayat:</strong> Persetujuan versi tarif baru hanya berlaku untuk penerbitan tagihan periode berikutnya. Seluruh riwayat tagihan lama tetap terkunci menggunakan snapshot tarif saat diterbitkan.
    </span>
</div>

{{-- Antrean Usulan Versi Tarif Baru --}}
<div class="kp-card p-4 mb-4">
    <div class="d-flex align-items-center justify-content-between mb-3">
        <div>
            <h2 class="h6 fw-bold mb-0">Antrean Usulan Menunggu Persetujuan</h2>
            <div class="small" style="color: var(--kp-text-muted);">Wajib mencantumkan catatan keputusan Pimpinan untuk jejak audit</div>
        </div>
        <span class="kp-pill {{ $pendingTarifs->isNotEmpty() ? 'kp-pill-warning' : 'kp-pill-success' }}">
            {{ $pendingTarifs->count() }} Menunggu
        </span>
    </div>

    @forelse($pendingTarifs as $usulan)
        @php
            $aktif = $usulan->golongan?->activeTarif;
            $deltaM3 = $aktif ? ($usulan->tarif_per_m3 - $aktif->tarif_per_m3) : $usulan->tarif_per_m3;
            $deltaAbo = $aktif ? ($usulan->biaya_abodemen - $aktif->biaya_abodemen) : $usulan->biaya_abodemen;
        @endphp
        <div class="kp-sub-box mb-3 p-3">
            <div class="d-flex flex-wrap align-items-center justify-content-between gap-2 mb-3">
                <div>
                    <span class="kp-pill kp-pill-primary me-1">{{ $usulan->golongan?->nama_golongan }}</span>
                    <strong class="font-mono-tabular">Versi v{{ $usulan->nomor_versi }}</strong>
                    <span class="small ms-2" style="color: var(--kp-text-muted);">
                        Berlaku mulai {{ $usulan->berlaku_mulai?->format('d M Y') ?? '-' }} &middot; Diajukan oleh {{ $usulan->pengaju?->name ?? 'Admin' }}
                    </span>
                </div>
                <span class="kp-pill kp-pill-warning">Menunggu Persetujuan</span>
            </div>

            <div class="row g-3 mb-3">
                <div class="col-12 col-md-5">
                    <div class="p-3 rounded-3 border" style="background: var(--kp-surface); border-color: var(--kp-border) !important;">
                        <div class="small fw-semibold mb-1" style="color: var(--kp-text-muted);">Tarif Aktif Saat Ini ({{ $aktif ? 'v' . $aktif->nomor_versi : 'Belum ada' }})</div>
                        <div class="h5 fw-bold font-mono-tabular mb-1">Rp {{ number_format($aktif?->tarif_per_m3 ?? 0, 0, ',', '.') }} / m³</div>
                        <div class="small" style="color: var(--kp-text-muted);">Abodemen: Rp {{ number_format($aktif?->biaya_abodemen ?? 5000, 0, ',', '.') }}</div>
                    </div>
                </div>
                <div class="col-12 col-md-2 d-flex align-items-center justify-content-center">
                    <div class="text-center">
                        <i class="fa-solid fa-arrow-right fa-lg d-none d-md-inline" style="color: var(--kp-primary);"></i>
                        <div class="small font-mono-tabular fw-bold mt-1 {{ $deltaM3 >= 0 ? 'text-primary' : 'text-success' }}">
                            {{ $deltaM3 >= 0 ? '+' : '' }}Rp {{ number_format($deltaM3, 0, ',', '.') }}
                        </div>
                    </div>
                </div>
                <div class="col-12 col-md-5">
                    <div class="p-3 rounded-3 border" style="background: var(--kp-primary-soft); border-color: var(--kp-primary-border) !important;">
                        <div class="small fw-semibold mb-1" style="color: var(--kp-primary-text);">Usulan Tarif Baru (v{{ $usulan->nomor_versi }})</div>
                        <div class="h5 fw-bold font-mono-tabular mb-1" style="color: var(--kp-primary-text);">Rp {{ number_format($usulan->tarif_per_m3, 0, ',', '.') }} / m³</div>
                        <div class="small" style="color: var(--kp-primary-text);">
                            Abodemen: Rp {{ number_format($usulan->biaya_abodemen, 0, ',', '.') }}
                            @if($deltaAbo !== 0)
                                ({{ $deltaAbo > 0 ? '+' : '' }}Rp {{ number_format($deltaAbo, 0, ',', '.') }})
                            @endif
                        </div>
                    </div>
                </div>
            </div>

            @if($usulan->catatan_persetujuan)
                <div class="small mb-3 p-2 rounded" style="background: var(--kp-surface); color: var(--kp-text-secondary);">
                    <strong>Alasan Pengajuan Admin:</strong> {{ $usulan->catatan_persetujuan }}
                </div>
            @endif

            <form method="POST" action="{{ route('pimpinan.tarif.decide', $usulan) }}" class="row g-2 align-items-end">
                @csrf
                <div class="col-12 col-lg-7">
                    <label class="form-label small fw-semibold mb-1">Catatan Keputusan Pimpinan (Wajib untuk Jejak Audit)</label>
                    <input type="text" name="catatan_persetujuan" class="form-control kp-input" placeholder="Contoh: Disetujui berdasarkan rapat pengurus desa..." required minlength="5">
                </div>
                <div class="col-12 col-lg-5 d-flex gap-2 justify-content-lg-end">
                    <button type="submit" name="aksi" value="tolak" class="btn btn-kp-danger-soft">
                        <i class="fa-solid fa-xmark me-1"></i>Tolak Usulan
                    </button>
                    <button type="submit" name="aksi" value="setujui" class="btn btn-kp-primary">
                        <i class="fa-solid fa-check me-1"></i>Setujui &amp; Aktifkan
                    </button>
                </div>
            </form>
        </div>
    @empty
        <div class="text-center py-4 small" style="color: var(--kp-text-muted);">
            <i class="fa-regular fa-circle-check fa-2x text-success d-block mb-2"></i>
            Tidak ada usulan perubahan tarif yang menunggu persetujuan saat ini.
        </div>
    @endforelse
</div>

{{-- Riwayat Seluruh Versi Tarif --}}
<div class="kp-card overflow-hidden">
    <div class="p-4">
        <h2 class="h6 fw-bold mb-0">Riwayat &amp; Versi Tarif Aktif</h2>
    </div>
    <div class="table-responsive">
        <table class="kp-table">
            <thead>
                <tr>
                    <th>Golongan</th>
                    <th>Versi</th>
                    <th class="text-end">Tarif / m³</th>
                    <th class="text-end">Abodemen</th>
                    <th>Berlaku Mulai</th>
                    <th>Status</th>
                    <th>Disetujui / Catatan</th>
                </tr>
            </thead>
            <tbody>
                @foreach($historyTarifs as $h)
                    <tr>
                        <td class="fw-semibold">{{ $h->golongan?->nama_golongan }}</td>
                        <td class="font-mono-tabular">v{{ $h->nomor_versi }}</td>
                        <td class="text-end font-mono-tabular fw-bold">Rp {{ number_format($h->tarif_per_m3, 0, ',', '.') }}</td>
                        <td class="text-end font-mono-tabular">Rp {{ number_format($h->biaya_abodemen, 0, ',', '.') }}</td>
                        <td class="font-mono-tabular small">{{ $h->berlaku_mulai?->format('d M Y') ?? '-' }}</td>
                        <td>
                            @if($h->status === 'aktif')
                                <span class="kp-pill kp-pill-success">Aktif</span>
                            @elseif($h->status === 'ditolak')
                                <span class="kp-pill kp-pill-danger">Ditolak</span>
                            @else
                                <span class="kp-pill kp-pill-neutral">Nonaktif</span>
                            @endif
                        </td>
                        <td class="small" style="color: var(--kp-text-secondary);">
                            {{ $h->penyetuju?->name ?? 'Sistem Awal' }}
                            @if($h->catatan_persetujuan)
                                <div style="color: var(--kp-text-muted);">{{ $h->catatan_persetujuan }}</div>
                            @endif
                        </td>
                    </tr>
                @endforeach
            </tbody>
        </table>
    </div>
</div>
@endsection
