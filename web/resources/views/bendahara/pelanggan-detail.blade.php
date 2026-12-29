@extends('bendahara.layout')

@section('title', 'Detail Pelanggan ' . $pelanggan->nomor_id_pelanggan)
@section('breadcrumb', 'Pelanggan / ' . $pelanggan->nomor_id_pelanggan)
@section('page_heading', $pelanggan->nama_lengkap)

@section('page_cta')
    <a href="{{ route('bendahara.pelanggan.index') }}" class="btn btn-kp-outline btn-sm">
        <i class="fa-solid fa-arrow-left me-1"></i>Daftar Pelanggan
    </a>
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
                'pdf_url' => $lpBill ? route('bendahara.tagihan.pdf', $lpBill) : null,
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
@endphp

@if(session('receipt_pdf_url'))
    <div class="kp-banner-info mb-3 d-flex justify-content-between align-items-center flex-wrap gap-2">
        <span><i class="fa-solid fa-file-pdf me-1"></i>Pembayaran tersimpan <strong>LUNAS &amp; MASUK KAS</strong>. Kuitansi PDF siap diunduh.</span>
        <a href="{{ session('receipt_pdf_url') }}" class="btn btn-kp-primary btn-sm">Unduh Bukti PDF</a>
    </div>
@endif

{{-- Badge Identitas Singkat --}}
<div class="d-flex flex-wrap align-items-center gap-2 mb-3">
    <span class="kp-pill kp-pill-primary font-mono-tabular">ID: {{ $pelanggan->nomor_id_pelanggan }}</span>
    <span class="kp-pill kp-pill-neutral font-mono-tabular">No. Meter: {{ $pelanggan->nomor_meter ?: ('WM-' . $pelanggan->nomor_id_pelanggan) }}</span>
    <span class="kp-pill {{ $pelanggan->status === 'aktif' ? 'kp-pill-success' : 'kp-pill-neutral' }}">{{ ucfirst($pelanggan->status) }}</span>
    <span class="kp-pill kp-pill-neutral ms-auto" style="font-size: 0.72rem;">
        <i class="fa-solid fa-lock me-1"></i>Master data dikelola Admin Tata Usaha
    </span>
</div>

{{-- Profil Pelanggan & 3 Kartu Ringkasan --}}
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
                <span class="kp-kv-label">Golongan &amp; Tarif</span>
                <span class="kp-kv-value">
                    {{ $pelanggan->golongan?->nama_golongan ?? '-' }}
                    @if($tarifAktif)
                        &middot; <span class="font-mono-tabular">v{{ $tarifAktif->nomor_versi }} (Rp {{ number_format($tarifAktif->tarif_per_m3, 0, ',', '.') }}/m³ + Abodemen Rp {{ number_format($tarifAktif->biaya_abodemen, 0, ',', '.') }})</span>
                    @endif
                </span>
            </div>
            <div class="kp-kv-row">
                <span class="kp-kv-label">Jalur &amp; Petugas Cater</span>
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
                        <div class="kp-kpi-label">Total Belum Dibayar</div>
                        <div class="kp-kpi-value font-mono-tabular mt-1">Rp {{ number_format($totalTunggakan, 0, ',', '.') }}</div>
                        <div class="mt-1">
                            @if($totalTunggakan > 0)
                                <span class="kp-pill kp-pill-danger">{{ $jumlahTunggakan }} Tagihan Siap Dibayar</span>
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

{{-- Seksi Terima Pembayaran Bulanan (Muncul jika ada tagihan belum bayar — urut terlama ke terbaru) --}}
@if($unpaidBills->isNotEmpty())
<div class="kp-card overflow-hidden mb-4" style="border-color: var(--kp-primary) !important;">
    <div class="px-4 py-3 border-bottom d-flex justify-content-between align-items-center flex-wrap gap-2" style="border-color: var(--kp-border) !important; background: var(--kp-primary-soft);">
        <div>
            <h3 class="h6 fw-bold mb-0" style="color: var(--kp-primary);">
                <i class="fa-solid fa-cash-register me-1.5"></i>Terima Pembayaran Bulanan di Kantor Bendahara
            </h3>
            <div class="small" style="color: var(--kp-text-secondary);">
                Pilih periode tagihan yang akan dilunasi oleh pelanggan. Pembayaran langsung oleh Bendahara otomatis tercatat <strong>LUNAS &amp; MASUK KAS</strong>.
            </div>
        </div>
        <span class="kp-pill kp-pill-danger font-mono-tabular">
            {{ $unpaidBills->count() }} Tagihan &middot; Rp {{ number_format($totalTunggakan, 0, ',', '.') }}
        </span>
    </div>
    <div class="table-responsive">
        <table class="kp-table">
            <thead>
                <tr>
                    <th>Periode</th>
                    <th>Nomor Tagihan</th>
                    <th>Stan Meter</th>
                    <th>Pemakaian</th>
                    <th class="text-end">Biaya Pakai + Abodemen</th>
                    <th class="text-end">Total Tagihan</th>
                    <th class="text-end">Aksi</th>
                </tr>
            </thead>
            <tbody>
                @foreach($unpaidBills as $ub)
                    @php
                        $ubReading = $ub->pembacaanMeter;
                        $payModalJson = json_encode([
                            'id' => $ub->id,
                            'id_nama' => $pelanggan->nomor_id_pelanggan . ' • ' . $pelanggan->nama_lengkap . ' (' . ($pelanggan->jalur?->nama_jalur ?? 'Jalur ' . ($pelanggan->jalur?->kode_jalur ?? '-')) . ')',
                            'periode' => $ub->periode,
                            'rincian' => 'Pemakaian ' . $ub->pemakaian_m3 . ' m³ + Abodemen Rp ' . number_format($ub->biaya_abodemen, 0, ',', '.'),
                            'total' => (int) $ub->total_tagihan,
                            'pay_url' => route('bendahara.tunggakan.pay', $ub),
                        ]);
                    @endphp
                    <tr class="kp-row-clickable" data-open-direct-pay="{{ $payModalJson }}">
                        <td class="font-mono-tabular fw-bold" style="color: var(--kp-primary);">{{ $ub->periode }}</td>
                        <td class="font-mono-tabular small">{{ $ub->nomor_tagihan }}</td>
                        <td class="font-mono-tabular">
                            @if($ubReading)
                                {{ number_format($ubReading->stan_lalu) }} &rarr; {{ number_format($ubReading->stan_kini) }} m³
                            @else
                                -
                            @endif
                        </td>
                        <td class="font-mono-tabular fw-semibold">{{ number_format($ub->pemakaian_m3) }} m³</td>
                        <td class="text-end font-mono-tabular small">
                            Rp {{ number_format($ub->biaya_pemakaian, 0, ',', '.') }} + Rp {{ number_format($ub->biaya_abodemen, 0, ',', '.') }}
                        </td>
                        <td class="text-end font-mono-tabular fw-bold text-danger">Rp {{ number_format($ub->total_tagihan, 0, ',', '.') }}</td>
                        <td class="text-end text-nowrap" data-no-row-click>
                            <button type="button" class="btn btn-kp-primary btn-sm py-1 px-3" data-open-direct-pay="{{ $payModalJson }}">
                                <i class="fa-solid fa-money-bill-wave me-1"></i>Terima Tunai
                            </button>
                        </td>
                    </tr>
                @endforeach
            </tbody>
        </table>
    </div>
</div>
@endif

{{-- Tabel Riwayat Pembacaan Meter & Tagihan Bulanan --}}
<div class="kp-card overflow-hidden">
    <div class="p-4">
        <h3 class="h6 fw-bold mb-1">Riwayat Pembacaan Meter &amp; Pembayaran Bulanan</h3>
        <div class="small" style="color: var(--kp-text-muted);">Klik baris atau tombol Foto untuk melihat bukti foto meter, rincian tagihan, dan unduh kuitansi PDF.</div>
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
                    <th class="text-end">Bukti / Aksi</th>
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
                            'pdf_url' => $bill ? route('bendahara.tagihan.pdf', $bill) : null,
                        ]);
                        $rowPayJson = ($bill && $bill->status === 'belum_bayar')
                            ? json_encode([
                                'id' => $bill->id,
                                'id_nama' => $pelanggan->nomor_id_pelanggan . ' • ' . $pelanggan->nama_lengkap . ' (' . ($pelanggan->jalur?->nama_jalur ?? 'Jalur ' . ($pelanggan->jalur?->kode_jalur ?? '-')) . ')',
                                'periode' => $bill->periode,
                                'rincian' => 'Pemakaian ' . $bill->pemakaian_m3 . ' m³ + Abodemen Rp ' . number_format($bill->biaya_abodemen, 0, ',', '.'),
                                'total' => (int) $bill->total_tagihan,
                                'pay_url' => route('bendahara.tunggakan.pay', $bill),
                            ])
                            : null;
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
                        <td class="text-end text-nowrap" data-no-row-click>
                            <button type="button" class="btn btn-kp-outline btn-sm py-1 px-2" data-open-lightbox="{{ $lightboxJson }}" title="Lihat Foto Meter & Rincian">
                                <i class="fa-regular fa-image"></i>
                            </button>
                            @if($rowPayJson)
                                <button type="button" class="btn btn-kp-primary btn-sm py-1 px-2.5 ms-1" data-open-direct-pay="{{ $rowPayJson }}">
                                    Bayar
                                </button>
                            @elseif($bill)
                                <a href="{{ route('bendahara.tagihan.pdf', $bill) }}" class="btn btn-kp-outline btn-sm py-1 px-2 ms-1" title="Unduh Bukti PDF">
                                    <i class="fa-regular fa-file-pdf"></i>
                                </a>
                            @endif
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

{{-- Modal Lightbox Bukti Foto Meter & Rincian Tagihan --}}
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

@include('bendahara.partials.direct-pay-modal')
@endsection

@push('scripts')
<script>
(function () {
    var lbModal = document.getElementById('meterLightboxModal');
    function fmtRp(n) { return 'Rp ' + Number(n || 0).toLocaleString('id-ID'); }

    function openLightbox(d) {
        if (!lbModal || !window.bootstrap) return;
        var img = document.getElementById('lbPhotoImg');
        var noPhoto = document.getElementById('lbNoPhoto');
        var zoom = document.getElementById('lbZoomLink');
        if (d.photo_url) {
            img.src = d.photo_url;
            img.classList.remove('d-none');
            noPhoto.classList.add('d-none');
            zoom.href = d.photo_url;
            zoom.classList.remove('d-none');
        } else {
            img.src = '';
            img.classList.add('d-none');
            noPhoto.classList.remove('d-none');
            zoom.classList.add('d-none');
        }
        document.getElementById('lbPhotoMeta').textContent = (d.taken_at || '-') + ' • ' + (d.cater_name || 'Cater') + ' (Jalur ' + (d.jalur_kode || '-') + ')';
        document.getElementById('lbIdNama').textContent = d.id_nama || '-';
        document.getElementById('lbAlamat').textContent = d.alamat || '-';
        document.getElementById('lbPeriode').textContent = 'Periode: ' + (d.periode || '-');
        document.getElementById('lbStanLalu').textContent = Number(d.stan_lalu || 0).toLocaleString('id-ID') + ' m³';
        document.getElementById('lbStanKini').textContent = Number(d.stan_kini || 0).toLocaleString('id-ID') + ' m³';
        document.getElementById('lbPemakaian').textContent = Number(d.pemakaian_m3 || 0).toLocaleString('id-ID') + ' m³';
        document.getElementById('lbGolongan').textContent = d.golongan || '-';
        document.getElementById('lbBiayaPakai').textContent = fmtRp(d.biaya_pemakaian);
        document.getElementById('lbAbodemen').textContent = fmtRp(d.biaya_abodemen);
        document.getElementById('lbPaidAt').textContent = d.paid_at || 'Belum dibayar';
        document.getElementById('lbTotal').textContent = fmtRp(d.total_tagihan);

        var pill = document.getElementById('lbStatusPill');
        pill.className = 'kp-pill';
        if (d.status === 'lunas') {
            pill.classList.add('kp-pill-success');
            pill.textContent = 'Lunas' + (d.kanal ? ' (' + (d.kanal === 'midtrans' ? 'Cashless' : String(d.kanal).replace('_', ' ')) + ')' : '');
        } else if (d.status === 'menunggu_verifikasi_setoran') {
            pill.classList.add('kp-pill-warning');
            pill.textContent = 'Tunai Cater (Menunggu Setor)';
        } else {
            pill.classList.add('kp-pill-danger');
            pill.textContent = 'Belum Bayar';
        }
        document.getElementById('lbBuktiNo').textContent = d.nomor_bukti ? ('No. ' + d.nomor_bukti) : '';

        var pdfLink = document.getElementById('lbPdfLink');
        if (d.pdf_url) {
            pdfLink.href = d.pdf_url;
            pdfLink.classList.remove('d-none');
        } else {
            pdfLink.classList.add('d-none');
        }
        window.bootstrap.Modal.getOrCreateInstance(lbModal).show();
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
})();
</script>
@endpush
