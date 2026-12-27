@extends('admin.layout')

@section('title', 'Laporan Salah Catat Cater')

@section('content')
<div class="d-flex flex-wrap justify-content-between align-items-center gap-2 mb-4">
    <div>
        <h1 class="h4 fw-bold mb-1">Laporan Salah Catat Petugas Cater</h1>
        <p class="small mb-0 text-muted">
            Daftar laporan kekeliruan pencatatan meter dari aplikasi Cater untuk diverifikasi &amp; dikoreksi secara berjejak audit.
        </p>
    </div>
    <form method="POST" action="{{ route('admin.notifications.read-all') }}">
        @csrf
        <button type="submit" class="btn btn-sm btn-tonal rounded-pill px-3 fw-semibold">
            <i class="fa-solid fa-check-double me-1"></i>Tandai Notifikasi Dibaca
        </button>
    </form>
</div>

@if($laporanList->isEmpty())
    <div class="card border">
        <div class="card-body p-5 text-center text-muted">
            <i class="fa-solid fa-circle-check fa-2x text-success mb-2"></i>
            <div class="fw-semibold">Belum ada laporan salah catat dari petugas Cater.</div>
        </div>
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
                $statusBadge = match($item->status) {
                    'disetujui' => 'm3-badge-success',
                    'ditolak' => 'm3-badge-danger',
                    default => 'm3-badge-warning',
                };
            @endphp
            <div class="card border">
                <div class="card-body p-4">
                    <div class="d-flex flex-wrap justify-content-between align-items-start gap-2 mb-3">
                        <div>
                            <div class="d-flex align-items-center gap-2 flex-wrap">
                                <span class="m3-badge m3-badge-primary font-mono-tabular">{{ $pelanggan?->nomor_id_pelanggan ?? '-' }}</span>
                                <strong>{{ $pelanggan?->nama_lengkap ?? 'Pelanggan' }}</strong>
                                <span class="m3-badge {{ $statusBadge }}">{{ strtoupper($item->status) }}</span>
                                <span class="small font-mono-tabular text-muted">Periode {{ $reading?->periode ?? '-' }}</span>
                            </div>
                            <div class="small text-muted mt-1">
                                Dilaporkan oleh <strong>{{ $item->pemohon?->name ?? '-' }}</strong> &middot;
                                {{ $item->created_at?->format('d/m/Y H:i') }} WIB
                            </div>
                        </div>
                        @if($foto && $foto->file_path)
                            <a href="{{ \Illuminate\Support\Facades\Storage::disk('public')->url($foto->file_path) }}" target="_blank" class="btn btn-sm btn-tonal rounded-pill px-3">
                                <i class="fa-solid fa-image me-1"></i>Lihat Foto Meter
                            </a>
                        @endif
                    </div>

                    <div class="row g-3 mb-3">
                        <div class="col-12 col-md-6">
                            <div class="m3-tonal-block h-100">
                                <div class="small fw-bold mb-1">Alasan Laporan Cater</div>
                                <div class="small">{{ $item->alasan_koreksi }}</div>
                            </div>
                        </div>
                        <div class="col-12 col-md-6">
                            <div class="m3-tonal-block h-100 font-mono-tabular small">
                                <div>Stan Lalu: <strong>{{ $reading?->stan_lalu ?? 0 }} m³</strong></div>
                                <div>Stan Tercatat Awal: <strong>{{ $item->nilai_sebelum['stan_kini'] ?? ($reading?->stan_kini ?? 0) }} m³</strong></div>
                                <div>Usulan Cater: <strong class="text-primary">{{ $usulan !== null ? $usulan . ' m³' : 'Tidak diisi' }}</strong></div>
                                <div>Tagihan Saat Ini: <strong>Rp {{ number_format($bill?->total_tagihan ?? 0, 0, ',', '.') }}</strong> ({{ $bill?->status ?? '-' }})</div>
                            </div>
                        </div>
                    </div>

                    @if($item->status === 'menunggu')
                        <form method="POST" action="{{ route('admin.koreksi.resolve', $item) }}" class="row g-2 align-items-end pt-2 border-top">
                            @csrf
                            <div class="col-12 col-md-3">
                                <label class="form-label small fw-semibold mb-1">Stan Kini Benar (m³)</label>
                                <input type="number" name="stan_kini_baru" min="0" value="{{ $usulan ?? ($reading?->stan_kini ?? 0) }}" class="form-control m3-input font-mono-tabular" required>
                            </div>
                            <div class="col-12 col-md-5">
                                <label class="form-label small fw-semibold mb-1">Catatan Admin (opsional)</label>
                                <input type="text" name="catatan_admin" class="form-control m3-input" placeholder="Catatan hasil verifikasi foto meter...">
                            </div>
                            <div class="col-12 col-md-4 d-flex gap-2">
                                <button type="submit" name="aksi" value="koreksi" class="btn btn-primary rounded-pill px-3 fw-semibold flex-grow-1">
                                    <i class="fa-solid fa-check me-1"></i>Koreksi Stan
                                </button>
                                <button type="submit" name="aksi" value="tolak" class="btn btn-outline-danger rounded-pill px-3 fw-semibold">
                                    Tolak
                                </button>
                            </div>
                        </form>
                    @else
                        <div class="small text-muted pt-2 border-top">
                            Diproses oleh <strong>{{ $item->penyetuju?->name ?? '-' }}</strong>
                            ({{ $item->disetujui_pada?->format('d/m/Y H:i') }}) &middot;
                            Catatan: {{ $item->catatan_pimpinan ?? '-' }}
                            @if(isset($item->nilai_sesudah['stan_kini_final']))
                                &middot; Stan final: <strong class="font-mono-tabular">{{ $item->nilai_sesudah['stan_kini_final'] }} m³</strong>
                            @endif
                        </div>
                    @endif
                </div>
            </div>
        @endforeach
    </div>

    <div class="mt-3">
        {{ $laporanList->links() }}
    </div>
@endif
@endsection
