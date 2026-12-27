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
        <div class="small mt-1">Jika petugas melaporkan kesalahan input meter dari aplikasi Android, daftar akan tampil di sini.</div>
    </div>
@else
    <div class="kp-card overflow-hidden">
        <div class="px-4 py-3 d-flex justify-content-between align-items-center flex-wrap gap-2">
            <div>
                <h2 class="h6 fw-bold mb-0">Daftar Laporan Salah Catat</h2>
                <div class="small" style="color: var(--kp-text-muted);">Klik salah satu baris untuk membuka detail foto meter &amp; memproses koreksi.</div>
            </div>
            <span class="kp-pill kp-pill-primary font-mono-tabular">{{ number_format($laporanList->total()) }} Laporan</span>
        </div>

        <div class="table-responsive">
            <table class="kp-table">
                <thead>
                    <tr>
                        <th>ID &amp; Pelanggan</th>
                        <th>Periode</th>
                        <th>Pelapor (Cater)</th>
                        <th>Stan Meter</th>
                        <th>Alasan Singkat</th>
                        <th>Status</th>
                        <th>Waktu</th>
                        <th class="text-end"></th>
                    </tr>
                </thead>
                <tbody>
                    @foreach($laporanList as $item)
                        @php
                            $reading = $item->pembacaanMeter;
                            $pelanggan = $reading?->pelanggan;
                            $usulan = $item->nilai_sesudah['stan_kini_usulan'] ?? null;
                            $stanFinal = $item->nilai_sesudah['stan_kini_final'] ?? null;
                            $stanLama = $item->nilai_sebelum['stan_kini'] ?? ($reading?->stan_kini ?? 0);
                            $statusPill = match($item->status) {
                                'disetujui' => 'kp-pill-success',
                                'ditolak' => 'kp-pill-danger',
                                default => 'kp-pill-warning',
                            };
                        @endphp
                        <tr class="kp-row-clickable" data-href="{{ route('admin.koreksi.show', $item) }}">
                            <td>
                                <div class="font-mono-tabular fw-bold" style="color: var(--kp-primary);">{{ $pelanggan?->nomor_id_pelanggan ?? '-' }}</div>
                                <div class="small fw-semibold">{{ $pelanggan?->nama_lengkap ?? '-' }}</div>
                            </td>
                            <td class="font-mono-tabular fw-semibold">{{ $reading?->periode ?? '-' }}</td>
                            <td class="small">{{ $item->pemohon?->name ?? '-' }}</td>
                            <td class="font-mono-tabular text-nowrap">
                                {{ $stanLama }} m³ &rarr;
                                <strong style="color: var(--kp-primary);">
                                    {{ $stanFinal !== null ? $stanFinal . ' m³' : ($usulan !== null ? $usulan . ' m³' : '?') }}
                                </strong>
                            </td>
                            <td class="small" style="color: var(--kp-text-secondary); max-width: 240px;">
                                <div class="text-truncate">{{ $item->alasan_koreksi }}</div>
                            </td>
                            <td>
                                <span class="kp-pill {{ $statusPill }}">{{ ucfirst($item->status) }}</span>
                            </td>
                            <td class="small font-mono-tabular text-nowrap" style="color: var(--kp-text-muted);">
                                {{ $item->created_at?->format('d/m/Y H:i') }}
                            </td>
                            <td class="text-end" style="color: var(--kp-text-muted);">
                                <i class="fa-solid fa-chevron-right small"></i>
                            </td>
                        </tr>
                    @endforeach
                </tbody>
            </table>
        </div>

        <div class="px-4 py-3 border-top d-flex justify-content-between align-items-center flex-wrap gap-2" style="border-color: var(--kp-border) !important;">
            <div class="small" style="color: var(--kp-text-muted);">
                Menampilkan {{ $laporanList->firstItem() ?? 0 }}–{{ $laporanList->lastItem() ?? 0 }} dari {{ $laporanList->total() }} laporan
            </div>
            {{ $laporanList->links('pagination::bootstrap-5') }}
        </div>
    </div>
@endif
@endsection
