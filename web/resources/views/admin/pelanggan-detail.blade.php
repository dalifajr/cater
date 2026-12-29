@extends('admin.layout')

@section('title', 'Detail Pelanggan ' . $pelanggan->nomor_id_pelanggan)
@section('breadcrumb', 'Data Pelanggan / Detail ' . $pelanggan->nomor_id_pelanggan)
@section('page_heading', $pelanggan->nama_lengkap)

@section('page_cta')
    <a href="{{ route('admin.pelanggan.index') }}" class="btn btn-kp-outline btn-sm">
        <i class="fa-solid fa-arrow-left me-1"></i>Daftar
    </a>
    <button type="button" class="btn btn-kp-outline btn-sm" data-bs-toggle="modal" data-bs-target="#editPelangganDetailModal">
        <i class="fa-regular fa-pen-to-square me-1"></i>Edit Pelanggan
    </button>
    @if($latestPhotoReading && $latestPhotoReading->fotoMeter)
        @php
            $lpBill = $latestPhotoReading->tagihan;
            $lpPay = $lpBill?->pembayaran?->firstWhere('status_dana', '!=', 'dibatalkan');
            $latestLightboxJson = json_encode([
                'photo_url' => \Illuminate\Support\Facades\Storage::disk('public')->url($latestPhotoReading->fotoMeter->file_path),
                'taken_at' => $latestPhotoReading->tanggal_baca?->format('d M Y, H:i') . ' WIB',
                'cater_name' => $latestPhotoReading->cater?->name ?? 'Cater',
                'jalur_kode' => $pelanggan->jalur?->kode_jalur ?? '-',
                'id_nama' => $pelanggan->nomor_id_pelanggan . ' • ' . $pelanggan->nama_lengkap,
                'alamat' => $pelanggan->alamat,
                'periode' => $latestPhotoReading->periode,
                'stan_lalu' => (int) $latestPhotoReading->stan_lalu,
                'stan_kini' => (int) $latestPhotoReading->stan_kini,
                'pemakaian_m3' => (int) $latestPhotoReading->pemakaian_m3,
                'golongan' => ($pelanggan->golongan?->nama_golongan ?? '-') . ' (v' . ($lpBill?->versiTarif?->nomor_versi ?? 1) . ')',
                'biaya_pemakaian' => (int) ($lpBill?->biaya_pemakaian ?? 0),
                'biaya_abodemen' => (int) ($lpBill?->biaya_abodemen ?? 5000),
                'total_tagihan' => (int) ($lpBill?->total_tagihan ?? 0),
                'status' => $lpBill?->status ?? 'belum_bayar',
                'kanal' => $lpPay?->kanal_bayar ?? null,
                'paid_at' => $lpPay?->tanggal_bayar ? ($lpPay->tanggal_bayar->format('d M Y, H:i') . ' WIB') : null,
                'nomor_bukti' => $lpPay?->nomor_bukti ?? ($lpBill?->nomor_tagihan ?? '-'),
                'pdf_url' => $lpBill ? route('admin.tagihan.pdf', $lpBill) : null,
            ]);
        @endphp
        <button type="button" class="btn btn-kp-primary btn-sm" data-open-lightbox="{{ $latestLightboxJson }}">
            <i class="fa-regular fa-image me-1"></i>Lihat Foto Meter Terakhir
        </button>
    @endif
@endsection

@section('content')
@php
    $caterJalur = $pelanggan->jalur?->activePenugasan->first()?->cater;
    $tarifAktif = $pelanggan->golongan?->activeTarif;
    $curBill = $currentReading?->tagihan;
    $curPay = $curBill?->pembayaran?->firstWhere('status_dana', '!=', 'dibatalkan');
    $hasHistory = ((int) ($pelanggan->pembacaan_meter_count ?? 0) + (int) ($pelanggan->tagihan_count ?? 0)) > 0;
@endphp

{{-- Badge Identitas Singkat --}}
<div class="d-flex flex-wrap align-items-center gap-2 mb-3">
    <span class="kp-pill kp-pill-primary font-mono-tabular">ID: {{ $pelanggan->nomor_id_pelanggan }}</span>
    <span class="kp-pill kp-pill-neutral font-mono-tabular">No. Meter: {{ $pelanggan->nomor_meter ?: ('WM-' . $pelanggan->nomor_id_pelanggan) }}</span>
    <span class="kp-pill {{ $pelanggan->status === 'aktif' ? 'kp-pill-success' : 'kp-pill-neutral' }}">{{ ucfirst($pelanggan->status) }}</span>
</div>

{{-- Hierarki Dua Tingkat Persis Mockup Laman Detail Pelanggan --}}
<div class="row g-3 mb-4">
    <div class="col-12 col-xl-8">
        <div class="kp-card p-4 h-100">
            <h2 class="h6 fw-bold mb-3">Informasi Pelanggan &amp; Sambungan</h2>
            <div class="kp-kv-row">
                <span class="kp-kv-label">ID Pelanggan</span>
                <span class="kp-kv-value font-mono-tabular fw-bold" style="color: var(--kp-primary);">{{ $pelanggan->nomor_id_pelanggan }}</span>
            </div>
            <div class="kp-kv-row">
                <span class="kp-kv-label">No. Meter Air</span>
                <span class="kp-kv-value font-mono-tabular">{{ $pelanggan->nomor_meter ?: ('WM-' . $pelanggan->nomor_id_pelanggan) }}</span>
            </div>
            <div class="kp-kv-row">
                <span class="kp-kv-label">Alamat</span>
                <span class="kp-kv-value">{{ $pelanggan->alamat }}</span>
            </div>
            <div class="kp-kv-row">
                <span class="kp-kv-label">No. Telepon</span>
                <span class="kp-kv-value font-mono-tabular">{{ $pelanggan->nomor_telepon ?: '-' }}</span>
            </div>
            <div class="kp-kv-row">
                <span class="kp-kv-label">Golongan</span>
                <span class="kp-kv-value">
                    {{ $pelanggan->golongan?->nama_golongan ?? '-' }}
                    @if($tarifAktif)
                        &middot; <span class="font-mono-tabular">Tarif v{{ $tarifAktif->nomor_versi }} (Rp {{ number_format($tarifAktif->tarif_per_m3, 0, ',', '.') }}/m³ + Abodemen Rp {{ number_format($tarifAktif->biaya_abodemen, 0, ',', '.') }})</span>
                    @endif
                </span>
            </div>
            <div class="kp-kv-row">
                <span class="kp-kv-label">Jalur &amp; Cater</span>
                <span class="kp-kv-value">
                    {{ $pelanggan->jalur?->nama_jalur ?? '-' }} (Jalur {{ $pelanggan->jalur?->kode_jalur }}) &middot; {{ $caterJalur?->name ?? 'Belum ditugaskan' }}
                </span>
            </div>
            <div class="kp-kv-row">
                <span class="kp-kv-label">Tanggal Bergabung</span>
                <span class="kp-kv-value font-mono-tabular">
                    {{ ($pelanggan->tanggal_bergabung ?? $pelanggan->created_at)?->format('d M Y') ?? '-' }}
                </span>
            </div>
        </div>
    </div>

    {{-- 3 Kartu Ringkasan Operasional Bertumpuk (Persis Mockup) --}}
    <div class="col-12 col-xl-4">
        <div class="d-flex flex-column gap-3 h-100">
            <div class="kp-kpi-card">
                <div class="d-flex align-items-start gap-3">
                    <span class="kp-kpi-icon is-blue"><i class="fa-solid fa-droplet"></i></span>
                    <div>
                        <div class="kp-kpi-label">Pemakaian {{ $currentReading?->periode ?? $activePeriod->periode }}</div>
                        <div class="kp-kpi-value font-mono-tabular mt-1">{{ $currentReading ? $currentReading->pemakaian_m3 : 0 }} m³</div>
                        <div class="kp-kpi-meta mt-1">
                            @if($currentReading)
                                Stan {{ $currentReading->stan_lalu }} &rarr; {{ $currentReading->stan_kini }} m³
                            @else
                                Belum tercatat periode berjalan
                            @endif
                        </div>
                    </div>
                </div>
            </div>

            <div class="kp-kpi-card">
                <div class="d-flex align-items-start gap-3">
                    <span class="kp-kpi-icon is-green"><i class="fa-solid fa-file-invoice-dollar"></i></span>
                    <div>
                        <div class="kp-kpi-label">Tagihan Periode Terakhir</div>
                        <div class="kp-kpi-value font-mono-tabular mt-1">Rp {{ number_format($curBill?->total_tagihan ?? 0, 0, ',', '.') }}</div>
                        <div class="mt-1">
                            @if(!$curBill)
                                <span class="kp-pill kp-pill-neutral">Belum Terbit</span>
                            @elseif($curBill->status === 'lunas')
                                <span class="kp-pill kp-pill-success">
                                    <i class="fa-solid fa-check"></i> Lunas ({{ $curPay?->kanal_bayar === 'midtrans' ? 'CASHLESS' : strtoupper(str_replace('_', ' ', $curPay?->kanal_bayar ?? 'KAS')) }})
                                </span>
                                @if($curPay?->tanggal_bayar)
                                    <div class="kp-kpi-meta mt-1">Dibayar {{ $curPay->tanggal_bayar->format('d M Y, H:i') }} WIB</div>
                                @endif
                            @elseif($curBill->status === 'menunggu_verifikasi_setoran')
                                <span class="kp-pill kp-pill-warning">Tunai Cater (Menunggu Setor)</span>
                                @if($curPay?->tanggal_bayar)
                                    <div class="kp-kpi-meta mt-1">Dibayar {{ $curPay->tanggal_bayar->format('d M Y, H:i') }} WIB</div>
                                @endif
                            @else
                                <span class="kp-pill kp-pill-danger">Belum Bayar</span>
                            @endif
                        </div>
                    </div>
                </div>
            </div>

            <div class="kp-kpi-card">
                <div class="d-flex align-items-start gap-3">
                    <span class="kp-kpi-icon {{ $totalTunggakan > 0 ? 'is-red' : 'is-green' }}">
                        <i class="fa-regular {{ $totalTunggakan > 0 ? 'fa-circle-xmark' : 'fa-circle-check' }}"></i>
                    </span>
                    <div>
                        <div class="kp-kpi-label">Total Tunggakan</div>
                        <div class="kp-kpi-value font-mono-tabular mt-1">Rp {{ number_format($totalTunggakan, 0, ',', '.') }}</div>
                        <div class="mt-1">
                            @if($totalTunggakan > 0)
                                <span class="kp-pill kp-pill-danger">{{ $jumlahTunggakan }} Periode Belum Bayar</span>
                            @else
                                <span class="kp-pill kp-pill-success">Tidak Ada Tunggakan</span>
                            @endif
                        </div>
                    </div>
                </div>
            </div>
        </div>
    </div>
</div>

{{-- Grafik Pemakaian Air Pelanggan --}}
@include('partials.customer-usage-chart', ['usageChart' => $usageChart])

{{-- Tabel Riwayat Pembacaan Meter & Tagihan (Klik Baris / Tombol Foto -> Buka Lightbox) --}}
<div class="kp-card overflow-hidden">
    <div class="p-4">
        <h3 class="h6 fw-bold mb-1">Riwayat Pembacaan Meter &amp; Tagihan</h3>
        <div class="small" style="color: var(--kp-text-muted);">Daftar riwayat pembacaan meter bulanan, pemakaian air, dan status pembayaran. Klik baris atau tombol Foto untuk pratinjau.</div>
    </div>
    <div class="table-responsive">
        <table class="kp-table">
            <thead>
                <tr>
                    <th>Periode</th>
                    <th>Meter Awal</th>
                    <th>Meter Akhir</th>
                    <th>Pemakaian</th>
                    <th>Total Tagihan</th>
                    <th>Pembayaran &amp; Tanggal</th>
                    <th>Status</th>
                    <th class="text-end">Bukti</th>
                </tr>
            </thead>
            <tbody>
                @forelse($riwayat as $row)
                    @php
                        $bill = $row->tagihan;
                        $pay = $bill?->pembayaran?->firstWhere('status_dana', '!=', 'dibatalkan');
                        $foto = $row->fotoMeter;
                        $kanalLabel = match($pay?->kanal_bayar) {
                            'midtrans' => 'Cashless',
                            'tunai_bendahara' => 'Tunai Bendahara',
                            'tunai_cater' => 'Tunai Cater',
                            default => '-',
                        };
                        $statusBadge = match($bill?->status) {
                            'lunas' => ['kp-pill-success', 'Lunas'],
                            'menunggu_verifikasi_setoran' => ['kp-pill-warning', 'Di Cater'],
                            default => ['kp-pill-danger', 'Belum Bayar'],
                        };
                        $lightboxJson = json_encode([
                            'photo_url' => ($foto && $foto->file_path) ? \Illuminate\Support\Facades\Storage::disk('public')->url($foto->file_path) : null,
                            'taken_at' => $row->tanggal_baca?->format('d M Y, H:i') . ' WIB',
                            'cater_name' => $row->cater?->name ?? 'Cater',
                            'jalur_kode' => $pelanggan->jalur?->kode_jalur ?? '-',
                            'id_nama' => $pelanggan->nomor_id_pelanggan . ' • ' . $pelanggan->nama_lengkap,
                            'alamat' => $pelanggan->alamat,
                            'periode' => $row->periode,
                            'stan_lalu' => (int) $row->stan_lalu,
                            'stan_kini' => (int) $row->stan_kini,
                            'pemakaian_m3' => (int) $row->pemakaian_m3,
                            'golongan' => ($pelanggan->golongan?->nama_golongan ?? '-') . ' (v' . ($bill?->versiTarif?->nomor_versi ?? 1) . ')',
                            'biaya_pemakaian' => (int) ($bill?->biaya_pemakaian ?? 0),
                            'biaya_abodemen' => (int) ($bill?->biaya_abodemen ?? 5000),
                            'total_tagihan' => (int) ($bill?->total_tagihan ?? 0),
                            'status' => $bill?->status ?? 'belum_bayar',
                            'kanal' => $pay?->kanal_bayar ?? null,
                            'paid_at' => $pay?->tanggal_bayar ? ($pay->tanggal_bayar->format('d M Y, H:i') . ' WIB') : null,
                            'nomor_bukti' => $pay?->nomor_bukti ?? ($bill?->nomor_tagihan ?? '-'),
                            'pdf_url' => $bill ? route('admin.tagihan.pdf', $bill) : null,
                        ]);
                    @endphp
                    <tr class="kp-row-clickable" data-open-lightbox="{{ $lightboxJson }}">
                        <td>
                            <div class="font-mono-tabular fw-bold">{{ $row->periode }}</div>
                            @if($row->tanggal_baca)
                                <div style="font-size: 0.72rem; color: var(--kp-text-muted);">Catat {{ $row->tanggal_baca->format('d M Y') }}</div>
                            @endif
                        </td>
                        <td class="font-mono-tabular">{{ number_format($row->stan_lalu) }} m³</td>
                        <td class="font-mono-tabular">{{ number_format($row->stan_kini) }} m³</td>
                        <td class="font-mono-tabular fw-semibold" style="color: var(--kp-primary);">{{ number_format($row->pemakaian_m3) }} m³</td>
                        <td class="font-mono-tabular fw-semibold">Rp {{ number_format($bill?->total_tagihan ?? 0, 0, ',', '.') }}</td>
                        <td>
                            <div>{{ $kanalLabel }}</div>
                            @if($pay?->tanggal_bayar)
                                <div class="font-mono-tabular" style="font-size: 0.72rem; color: var(--kp-text-muted);">{{ $pay->tanggal_bayar->format('d M Y, H:i') }} WIB</div>
                            @endif
                        </td>
                        <td><span class="kp-pill {{ $statusBadge[0] }}">{{ $statusBadge[1] }}</span></td>
                        <td class="text-end" data-no-row-click>
                            <button type="button" class="btn btn-kp-outline btn-sm py-1 px-2.5" data-open-lightbox="{{ $lightboxJson }}">
                                <i class="fa-regular fa-image me-1"></i>Foto
                            </button>
                        </td>
                    </tr>
                @empty
                    <tr>
                        <td colspan="8" class="text-center py-4" style="color: var(--kp-text-muted);">
                            Belum ada riwayat pembacaan meter untuk pelanggan ini.
                        </td>
                    </tr>
                @endforelse
            </tbody>
        </table>
    </div>
    <div class="px-4 py-3 border-top d-flex justify-content-between align-items-center flex-wrap gap-2" style="border-color: var(--kp-border) !important;">
        <div class="small" style="color: var(--kp-text-muted);">
            Menampilkan {{ $riwayat->count() }} dari {{ $riwayat->total() }} riwayat pembacaan
        </div>
        {{ $riwayat->links('pagination::bootstrap-5') }}
    </div>
</div>

{{-- Modal Lightbox Bukti Foto Meter & Rincian Tagihan (100% Persis Mockup 6) --}}
<div class="modal fade" id="meterLightboxModal" tabindex="-1" aria-hidden="true">
    <div class="modal-dialog modal-lg modal-dialog-centered">
        <div class="modal-content p-3">
            <div class="modal-header border-0 pb-2">
                <h5 class="modal-title fw-bold">Bukti Foto Meter &amp; Rincian Tagihan</h5>
                <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Tutup"></button>
            </div>
            <div class="modal-body pt-1">
                <div class="row g-4 align-items-start">
                    <div class="col-12 col-md-6">
                        <div class="position-relative rounded-3 overflow-hidden border" style="border-color: var(--kp-border) !important; background: var(--kp-surface-subtle);">
                            <img id="lbPhotoImg" src="" alt="Bukti Foto Meter" class="img-fluid w-100 d-none" style="max-height: 290px; object-fit: cover;">
                            <div id="lbNoPhoto" class="text-center py-5 px-3 small d-none" style="color: var(--kp-text-muted);">
                                <i class="fa-regular fa-image fa-2x mb-2 d-block"></i>
                                Foto meter belum diunggah untuk periode ini.
                            </div>
                            <a id="lbZoomLink" href="#" target="_blank" rel="noopener" class="btn btn-dark btn-sm position-absolute d-none" style="right: 10px; bottom: 42px; font-size: 0.72rem; opacity: 0.88;">
                                <i class="fa-solid fa-expand me-1"></i>Perbesar Foto
                            </a>
                            <div class="px-3 py-2 small text-white" style="background: rgba(15,23,42,0.82); font-size: 0.73rem;">
                                <i class="fa-solid fa-camera me-1"></i>
                                <span id="lbPhotoMeta">—</span>
                            </div>
                        </div>
                    </div>
                    <div class="col-12 col-md-6">
                        <div class="fw-bold fs-6" id="lbIdNama">—</div>
                        <div class="small mb-2" style="color: var(--kp-text-muted);" id="lbAlamat">—</div>
                        <span class="kp-pill kp-pill-primary mb-3 font-mono-tabular" id="lbPeriode">Periode: —</span>

                        <div class="kp-kv-row py-2"><span class="kp-kv-label">Meter Bulan Lalu</span><span class="kp-kv-value text-end font-mono-tabular" id="lbStanLalu">—</span></div>
                        <div class="kp-kv-row py-2"><span class="kp-kv-label">Meter Bulan Ini</span><span class="kp-kv-value text-end font-mono-tabular" id="lbStanKini">—</span></div>
                        <div class="kp-kv-row py-2"><span class="kp-kv-label" style="color: var(--kp-primary); font-weight: 600;">Total Pemakaian</span><span class="kp-kv-value text-end font-mono-tabular fw-bold" style="color: var(--kp-primary);" id="lbPemakaian">—</span></div>
                        <div class="kp-kv-row py-2"><span class="kp-kv-label">Golongan &amp; Tarif</span><span class="kp-kv-value text-end" id="lbGolongan">—</span></div>
                        <div class="kp-kv-row py-2"><span class="kp-kv-label">Biaya Pemakaian</span><span class="kp-kv-value text-end font-mono-tabular" id="lbBiayaPakai">—</span></div>
                        <div class="kp-kv-row py-2"><span class="kp-kv-label">Biaya Abodemen</span><span class="kp-kv-value text-end font-mono-tabular" id="lbAbodemen">—</span></div>
                        <div class="kp-kv-row py-2"><span class="kp-kv-label">Tanggal Bayar</span><span class="kp-kv-value text-end font-mono-tabular" id="lbPaidAt">—</span></div>

                        <div class="d-flex justify-content-between align-items-center pt-3 mt-2 border-top" style="border-color: var(--kp-border) !important;">
                            <span class="fw-bold">Total Tagihan</span>
                            <span class="fw-bold fs-5 font-mono-tabular" id="lbTotal">—</span>
                        </div>
                        <div class="mt-2 d-flex flex-wrap align-items-center gap-2">
                            <span id="lbStatusPill" class="kp-pill kp-pill-neutral">—</span>
                            <span class="small font-mono-tabular" style="color: var(--kp-text-muted);" id="lbBuktiNo">—</span>
                        </div>
                    </div>
                </div>
            </div>
            <div class="modal-footer border-0">
                <button type="button" class="btn btn-kp-outline" data-bs-dismiss="modal">Tutup</button>
                <a id="lbPdfLink" href="#" class="btn btn-kp-primary d-none">
                    <i class="fa-solid fa-download me-1"></i>Unduh Bukti PDF
                </a>
            </div>
        </div>
    </div>
</div>

{{-- Modal Edit Pelanggan (Dari Halaman Detail) --}}
<div class="modal fade" id="editPelangganDetailModal" tabindex="-1" aria-hidden="true">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content p-3">
            <form method="POST" action="{{ route('admin.pelanggan.update', $pelanggan) }}">
                @csrf @method('PUT')
                <div class="modal-header border-0 pb-2">
                    <div>
                        <h5 class="modal-title fw-bold mb-0">Edit Data Pelanggan</h5>
                        <div class="small" style="color: var(--kp-text-muted);">Perbarui identitas sambungan air bersih KP-SPAMS Tirta Tama</div>
                    </div>
                    <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
                </div>
                <div class="modal-body pt-1">
                    <div class="row g-2 mb-3">
                        <div class="col-6">
                            <label class="form-label small fw-semibold">ID Pelanggan</label>
                            <input type="text" class="form-control kp-input font-mono-tabular" value="{{ $pelanggan->nomor_id_pelanggan }} (Terkunci)" readonly>
                        </div>
                        <div class="col-6">
                            <label class="form-label small fw-semibold">Nomor Meter Air</label>
                            <input type="text" name="nomor_meter" class="form-control kp-input font-mono-tabular" value="{{ $pelanggan->nomor_meter ?: ('WM-' . $pelanggan->nomor_id_pelanggan) }}">
                        </div>
                    </div>
                    <div class="row g-2 mb-3">
                        <div class="col-6">
                            <label class="form-label small fw-semibold">Nama Lengkap</label>
                            <input type="text" name="nama_lengkap" class="form-control kp-input" value="{{ $pelanggan->nama_lengkap }}" required>
                        </div>
                        <div class="col-6">
                            <label class="form-label small fw-semibold">Nomor Telepon</label>
                            <input type="text" name="nomor_telepon" class="form-control kp-input" value="{{ $pelanggan->nomor_telepon }}">
                        </div>
                    </div>
                    <div class="mb-3">
                        <label class="form-label small fw-semibold">Alamat Lengkap (Blok / RT / RW)</label>
                        <textarea name="alamat" rows="2" class="form-control kp-input" required>{{ $pelanggan->alamat }}</textarea>
                    </div>
                    <div class="row g-2 mb-3">
                        <div class="col-6">
                            <label class="form-label small fw-semibold">Golongan Tarif</label>
                            <select name="golongan_id" class="form-select kp-select" required>
                                @foreach($golongans as $g)
                                    <option value="{{ $g->id }}" @selected($pelanggan->golongan_id === $g->id)>{{ $g->nama_golongan }}</option>
                                @endforeach
                            </select>
                        </div>
                        <div class="col-6">
                            <label class="form-label small fw-semibold">Stan Awal (m³)</label>
                            <input type="number" name="stan_awal" min="0" value="{{ $pelanggan->stan_awal }}" class="form-control kp-input font-mono-tabular" @readonly($hasHistory)>
                        </div>
                    </div>
                    <div class="mb-3">
                        <label class="form-label small fw-semibold">Tanggal Bergabung</label>
                        <input type="date" name="tanggal_bergabung" value="{{ ($pelanggan->tanggal_bergabung ?? $pelanggan->created_at)?->format('Y-m-d') }}" class="form-control kp-input font-mono-tabular">
                    </div>
                    <div class="d-flex align-items-center justify-content-between kp-sub-box">
                        <span class="small fw-semibold">Status Sambungan</span>
                        <select name="status" class="form-select kp-select form-select-sm" style="width: auto;">
                            <option value="aktif" @selected($pelanggan->status === 'aktif')>Aktif</option>
                            <option value="nonaktif" @selected($pelanggan->status === 'nonaktif')>Nonaktif</option>
                        </select>
                    </div>
                </div>
                <div class="modal-footer border-0 d-flex justify-content-between">
                    @unless($hasHistory)
                        <button type="button" id="btnDelCustDetail" class="btn btn-kp-danger-soft">
                            <i class="fa-regular fa-trash-can me-1"></i>Hapus
                        </button>
                    @endunless
                    <div class="ms-auto d-flex gap-2">
                        <button type="button" class="btn btn-kp-outline" data-bs-dismiss="modal">Batal</button>
                        <button type="submit" class="btn btn-kp-primary">Simpan Perubahan</button>
                    </div>
                </div>
            </form>
            @unless($hasHistory)
                <form method="POST" id="delCustDetailForm" action="{{ route('admin.pelanggan.destroy', $pelanggan) }}" class="d-none">
                    @csrf @method('DELETE')
                </form>
            @endunless
        </div>
    </div>
</div>
@endsection

@push('scripts')
<script>
(function () {
    function rp(n) { return 'Rp ' + Number(n || 0).toLocaleString('id-ID'); }
    var modalEl = document.getElementById('meterLightboxModal');

    function openLightbox(d) {
        if (!modalEl || !window.bootstrap) return;
        var img = document.getElementById('lbPhotoImg');
        var noPhoto = document.getElementById('lbNoPhoto');
        var zoom = document.getElementById('lbZoomLink');

        if (d.photo_url) {
            img.src = d.photo_url;
            img.classList.remove('d-none');
            zoom.href = d.photo_url;
            zoom.classList.remove('d-none');
            noPhoto.classList.add('d-none');
        } else {
            img.classList.add('d-none');
            zoom.classList.add('d-none');
            noPhoto.classList.remove('d-none');
        }

        document.getElementById('lbPhotoMeta').textContent = 'Diambil: ' + (d.taken_at || '-') + ' • Oleh: ' + (d.cater_name || '-') + ' (Jalur ' + (d.jalur_kode || '-') + ')';
        document.getElementById('lbIdNama').textContent = d.id_nama || '-';
        document.getElementById('lbAlamat').textContent = d.alamat || '-';
        document.getElementById('lbPeriode').textContent = 'Periode: ' + (d.periode || '-');
        document.getElementById('lbStanLalu').textContent = Number(d.stan_lalu || 0).toLocaleString('id-ID') + ' m³';
        document.getElementById('lbStanKini').textContent = Number(d.stan_kini || 0).toLocaleString('id-ID') + ' m³';
        document.getElementById('lbPemakaian').textContent = Number(d.pemakaian_m3 || 0).toLocaleString('id-ID') + ' m³';
        document.getElementById('lbGolongan').textContent = d.golongan || '-';
        document.getElementById('lbBiayaPakai').textContent = rp(d.biaya_pemakaian);
        document.getElementById('lbAbodemen').textContent = rp(d.biaya_abodemen);
        document.getElementById('lbPaidAt').textContent = d.paid_at || 'Belum dibayar';
        document.getElementById('lbTotal').textContent = rp(d.total_tagihan);
        document.getElementById('lbBuktiNo').textContent = 'Ref: ' + (d.nomor_bukti || '-');

        var pill = document.getElementById('lbStatusPill');
        pill.className = 'kp-pill ' + (d.status === 'lunas' ? 'kp-pill-success' : (d.status === 'menunggu_verifikasi_setoran' ? 'kp-pill-warning' : 'kp-pill-danger'));
        pill.textContent = d.status === 'lunas'
            ? 'Lunas' + (d.kanal ? ' • ' + (d.kanal === 'midtrans' ? 'CASHLESS' : d.kanal.replace(/_/g, ' ').toUpperCase()) : '')
            : (d.status === 'menunggu_verifikasi_setoran' ? 'Diterima Cater (Belum Disetor)' : 'Belum Bayar');

        var pdfLink = document.getElementById('lbPdfLink');
        if (d.pdf_url) {
            pdfLink.href = d.pdf_url;
            pdfLink.classList.remove('d-none');
        } else {
            pdfLink.classList.add('d-none');
        }

        window.bootstrap.Modal.getOrCreateInstance(modalEl).show();
    }

    document.addEventListener('click', function (e) {
        var btn = e.target.closest('button[data-open-lightbox]');
        if (btn) {
            try { openLightbox(JSON.parse(btn.dataset.openLightbox)); } catch (_) {}
            return;
        }
        var interactive = e.target.closest('a, button, input, select, textarea, form, [data-no-row-click]');
        if (interactive) return;
        var row = e.target.closest('tr[data-open-lightbox]');
        if (row) {
            try { openLightbox(JSON.parse(row.dataset.openLightbox)); } catch (_) {}
        }
    });

    document.getElementById('btnDelCustDetail')?.addEventListener('click', function () {
        if (confirm('Hapus pelanggan ini secara permanen?')) {
            document.getElementById('delCustDetailForm')?.submit();
        }
    });
})();
</script>
@endpush
