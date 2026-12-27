@extends('admin.layout')

@section('title', 'Laporan Salah Catat Cater')
@section('breadcrumb', 'Laporan Salah Catat')
@section('page_heading', 'Laporan Salah Catat & Koreksi')

@section('page_cta')
    <form method="POST" action="{{ route('admin.notifications.read-all') }}" class="m-0">
        @csrf
        <button type="submit" class="btn btn-kp-outline btn-sm">
            <i class="fa-solid fa-check-double me-1"></i>Tandai Notifikasi Dibaca
        </button>
    </form>
@endsection

@section('content')
@if($laporanList->isEmpty())
    <div class="kp-card p-5 text-center" style="color: var(--kp-text-muted);">
        <i class="fa-regular fa-circle-check fa-2x text-success mb-2"></i>
        <div class="fw-semibold">Belum ada laporan salah catat dari petugas Cater.</div>
    </div>
@else
    <div class="d-flex flex-column gap-3">
        @foreach($laporanList as $item)
            @php
                $reading = $item->pembacaanMeter;
                $pelanggan = $reading?->pelanggan;
                $bill = $reading?->tagihan;
                $foto = $reading?->fotoMeter;
                $usulan = $item->nilai_sesudah['stan_kini_usulan'] ?? null;
                $statusPill = match($item->status) {
                    'disetujui' => 'kp-pill-success',
                    'ditolak' => 'kp-pill-danger',
                    default => 'kp-pill-warning',
                };
            @endphp
            <div class="kp-card p-4">
                <div class="row g-3 align-items-start">
                    <div class="col-12 col-lg-8">
                        <div class="d-flex flex-wrap align-items-center gap-2 mb-1">
                            <h3 class="h6 fw-bold mb-0">
                                Permohonan Koreksi Meter &middot; ID <span class="font-mono-tabular" style="color: var(--kp-primary);">{{ $pelanggan?->nomor_id_pelanggan ?? '-' }}</span>
                            </h3>
                            <span class="kp-pill {{ $statusPill }}">{{ ucfirst($item->status) }}</span>
                        </div>
                        <div class="small mb-3" style="color: var(--kp-text-muted);">
                            Diajukan oleh <strong>{{ $item->pemohon?->name ?? '-' }}</strong> &middot;
                            {{ $pelanggan?->nama_lengkap ?? '-' }} &middot;
                            Periode <span class="font-mono-tabular">{{ $reading?->periode ?? '-' }}</span> &middot;
                            {{ $item->created_at?->format('d M Y, H:i') }} WIB
                        </div>

                        <div class="row g-2 mb-3">
                            <div class="col-12 col-sm-6">
                                <div class="kp-sub-box h-100">
                                    <div class="small" style="color: var(--kp-text-muted);">Angka Meter</div>
                                    <div class="fw-bold font-mono-tabular mt-1">
                                        {{ $item->nilai_sebelum['stan_kini'] ?? ($reading?->stan_kini ?? 0) }} m³
                                        &rarr;
                                        <span style="color: var(--kp-primary);">{{ $usulan !== null ? $usulan . ' m³' : 'Menunggu verifikasi' }}</span>
                                    </div>
                                </div>
                            </div>
                            <div class="col-12 col-sm-6">
                                <div class="kp-sub-box h-100">
                                    <div class="small" style="color: var(--kp-text-muted);">Tagihan Saat Ini</div>
                                    <div class="fw-bold font-mono-tabular mt-1">
                                        Rp {{ number_format($bill?->total_tagihan ?? 0, 0, ',', '.') }}
                                        <span class="kp-pill kp-pill-neutral ms-1" style="font-size: 0.68rem;">{{ $bill?->status ?? '-' }}</span>
                                    </div>
                                </div>
                            </div>
                        </div>

                        <div class="kp-sub-box">
                            <div class="small fw-semibold mb-1">Alasan Laporan Cater</div>
                            <div class="small" style="color: var(--kp-text-secondary);">{{ $item->alasan_koreksi }}</div>
                        </div>
                    </div>

                    <div class="col-12 col-lg-4">
                        @if($foto && $foto->file_path)
                            <div class="kp-sub-box p-2 text-center">
                                <img src="{{ \Illuminate\Support\Facades\Storage::disk('public')->url($foto->file_path) }}" alt="Bukti Foto Meter" class="img-fluid rounded mb-2" style="max-height: 170px; object-fit: cover; width: 100%;">
                                <div class="small fw-semibold">Bukti Foto Meter</div>
                                <a href="{{ \Illuminate\Support\Facades\Storage::disk('public')->url($foto->file_path) }}" target="_blank" class="small text-decoration-none" style="color: var(--kp-primary);">Buka ukuran penuh &rarr;</a>
                            </div>
                        @else
                            <div class="kp-sub-box text-center py-4 small" style="color: var(--kp-text-muted);">
                                <i class="fa-regular fa-image fa-2x mb-1 d-block"></i>
                                Foto meter belum tersedia
                            </div>
                        @endif
                    </div>
                </div>

                @if($item->status === 'menunggu')
                    <form method="POST" action="{{ route('admin.koreksi.resolve', $item) }}" class="row g-2 align-items-end mt-3 pt-3 border-top" style="border-color: var(--kp-border) !important;">
                        @csrf
                        <div class="col-12 col-md-3">
                            <label class="form-label small fw-semibold mb-1">Stan Kini Benar (m³)</label>
                            <input type="number" name="stan_kini_baru" min="0" value="{{ $usulan ?? ($reading?->stan_kini ?? 0) }}" class="form-control kp-input font-mono-tabular" required>
                        </div>
                        <div class="col-12 col-md-5">
                            <label class="form-label small fw-semibold mb-1">Catatan Verifikasi Admin</label>
                            <input type="text" name="catatan_admin" class="form-control kp-input" placeholder="Diverifikasi sesuai foto fisik meter...">
                        </div>
                        <div class="col-12 col-md-4 d-flex gap-2 justify-content-end">
                            <button type="submit" name="aksi" value="tolak" class="btn btn-kp-outline">Tolak</button>
                            <button type="submit" name="aksi" value="koreksi" class="btn btn-kp-primary">Setujui Koreksi</button>
                        </div>
                    </form>
                @else
                    <div class="small mt-3 pt-2 border-top" style="border-color: var(--kp-border) !important; color: var(--kp-text-muted);">
                        Diproses oleh <strong>{{ $item->penyetuju?->name ?? '-' }}</strong>
                        ({{ $item->disetujui_pada?->format('d M Y, H:i') }}) &middot;
                        Catatan: {{ $item->catatan_pimpinan ?? '-' }}
                        @if(isset($item->nilai_sesudah['stan_kini_final']))
                            &middot; Stan final: <strong class="font-mono-tabular">{{ $item->nilai_sesudah['stan_kini_final'] }} m³</strong>
                        @endif
                    </div>
                @endif
            </div>
        @endforeach
    </div>

    <div class="mt-3">{{ $laporanList->links('pagination::bootstrap-5') }}</div>
@endif
@endsection
