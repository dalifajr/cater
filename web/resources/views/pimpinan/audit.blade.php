@extends('pimpinan.layout')

@section('title', 'Koreksi & Jejak Audit')
@section('breadcrumb', 'Koreksi & Audit')
@section('page_heading', 'Persetujuan Koreksi & Jejak Audit')
@section('page_subtitle', 'Persetujuan pembatalan setoran Bendahara, koreksi baca meter & pembayaran, serta log aktivitas sistem')

@section('content')
{{-- Navigasi 3 Tab --}}
<div class="d-flex flex-wrap gap-2 mb-4">
    <a href="{{ route('pimpinan.audit.index', ['tab' => 'setoran']) }}" class="btn {{ $tab === 'setoran' ? 'btn-kp-primary' : 'btn-kp-outline' }} btn-sm">
        <i class="fa-solid fa-rotate-left me-1"></i>Pembatalan Setoran Bendahara
        @if($pendingSetoranCount > 0)
            <span class="badge bg-danger ms-1">{{ $pendingSetoranCount }}</span>
        @endif
    </a>
    <a href="{{ route('pimpinan.audit.index', ['tab' => 'koreksi']) }}" class="btn {{ $tab === 'koreksi' ? 'btn-kp-primary' : 'btn-kp-outline' }} btn-sm">
        <i class="fa-solid fa-pen-to-square me-1"></i>Koreksi Meter &amp; Bayar
        @if($pendingOpCount > 0)
            <span class="badge bg-danger ms-1">{{ $pendingOpCount }}</span>
        @endif
    </a>
    <a href="{{ route('pimpinan.audit.index', ['tab' => 'logs']) }}" class="btn {{ $tab === 'logs' ? 'btn-kp-primary' : 'btn-kp-outline' }} btn-sm">
        <i class="fa-solid fa-clipboard-list me-1"></i>Jejak Audit &amp; Login
    </a>
</div>

{{-- TAB 1: Permohonan Pembatalan Setoran Bendahara --}}
@if($tab === 'setoran')
    <div class="kp-card p-4">
        <h2 class="h6 fw-bold mb-1">Permohonan Pembatalan / Rollback Setoran Cater</h2>
        <p class="small mb-3" style="color: var(--kp-text-muted);">
            Apabila Bendahara melakukan kesalahan input nominal setoran, pembatalan hanya sah setelah disetujui Pimpinan (Ketua) dan tercatat permanen di jejak audit.
        </p>

        @forelse($setoranKoreksiList as $k)
            @php $setoran = $setoranMap->get($k->entitas_id); @endphp
            <div class="kp-sub-box mb-3 p-3">
                <div class="d-flex flex-wrap align-items-center justify-content-between gap-2 mb-2">
                    <div>
                        <span class="font-mono-tabular fw-bold" style="color: var(--kp-primary);">{{ $setoran?->kode_setoran ?? ('Setoran #' . $k->entitas_id) }}</span>
                        <span class="small ms-2" style="color: var(--kp-text-muted);">
                            Cater: <strong>{{ $setoran?->cater?->name ?? '-' }}</strong> &middot; Pemohon: {{ $k->pemohon?->name ?? 'Bendahara' }} &middot; {{ $k->created_at?->format('d M Y H:i') }}
                        </span>
                    </div>
                    <span class="kp-pill {{ $k->status === 'menunggu' ? 'kp-pill-warning' : ($k->status === 'disetujui' ? 'kp-pill-success' : 'kp-pill-danger') }}">
                        {{ strtoupper($k->status) }}
                    </span>
                </div>

                @if($setoran)
                    <div class="d-flex flex-wrap gap-3 small mb-2">
                        <span>Nominal Fisik: <strong class="font-mono-tabular">Rp {{ number_format($setoran->total_nominal_fisik, 0, ',', '.') }}</strong></span>
                        <span>Periode Utama: <strong class="font-mono-tabular">{{ $setoran->periode }}</strong></span>
                        <span>Status Setoran Saat Ini: <strong>{{ strtoupper($setoran->status) }}</strong></span>
                    </div>
                @endif

                <div class="small mb-3 p-2 rounded" style="background: var(--kp-surface);">
                    <strong>Alasan Bendahara:</strong> {{ $k->alasan_koreksi }}
                </div>

                @if($k->status === 'menunggu')
                    <form method="POST" action="{{ route('pimpinan.koreksi.resolve', $k) }}" class="row g-2 align-items-end">
                        @csrf
                        <div class="col-12 col-lg-7">
                            <label class="form-label small fw-semibold mb-1">Catatan Keputusan Pimpinan *</label>
                            <input type="text" name="catatan_pimpinan" class="form-control kp-input" placeholder="Alasan persetujuan / penolakan rollback setoran..." required minlength="5">
                        </div>
                        <div class="col-12 col-lg-5 d-flex gap-2 justify-content-lg-end">
                            <button type="submit" name="aksi" value="tolak" class="btn btn-kp-outline btn-sm">Tolak</button>
                            <button type="submit" name="aksi" value="setujui" class="btn btn-kp-danger-soft btn-sm">
                                <i class="fa-solid fa-rotate-left me-1"></i>Setujui &amp; Rollback Setoran
                            </button>
                        </div>
                    </form>
                @else
                    <div class="small" style="color: var(--kp-text-muted);">
                        Keputusan oleh <strong>{{ $k->penyetuju?->name ?? 'Pimpinan' }}</strong> ({{ $k->disetujui_pada?->format('d M Y H:i') }}): {{ $k->catatan_pimpinan }}
                    </div>
                @endif
            </div>
        @empty
            <div class="text-center py-4 small" style="color: var(--kp-text-muted);">
                Belum ada permohonan pembatalan setoran dari Bendahara.
            </div>
        @endforelse
    </div>

{{-- TAB 2: Persetujuan Koreksi Baca Meter & Pembayaran Tunai (dengan Lightbox Foto Meter) --}}
@elseif($tab === 'koreksi')
    <div class="kp-card p-4">
        <h2 class="h6 fw-bold mb-1">Persetujuan Koreksi Baca Meter &amp; Pembayaran Tunai</h2>
        <p class="small mb-3" style="color: var(--kp-text-muted);">
            Pimpinan dapat meninjau bukti foto meter serta menyetujui atau menolak seluruh koreksi transaksi yang masih berstatus <strong>Menunggu</strong>.
        </p>

        @forelse($opKoreksiList as $k)
            @php
                $isMeter = $k->entitas_tipe === 'pembacaan_meter';
                $reading = $isMeter ? $readingMap->get($k->entitas_id) : null;
                $payment = ! $isMeter ? $paymentMap->get($k->entitas_id) : null;
                $foto = $reading?->fotoMeter;
                $photoUrl = $foto && $foto->file_path ? url('/api/v1/media/meter-photos/' . $foto->id) : null;
            @endphp
            <div class="kp-sub-box mb-3 p-3">
                <div class="d-flex flex-wrap align-items-center justify-content-between gap-2 mb-2">
                    <div class="d-flex align-items-center gap-2 flex-wrap">
                        <span class="kp-pill {{ $isMeter ? 'kp-pill-primary' : 'kp-pill-danger' }}">
                            {{ $isMeter ? 'Koreksi Baca Meter' : 'Batal Bayar Tunai' }}
                        </span>
                        @if($isMeter && $reading)
                            <strong class="small">{{ $reading->pelanggan?->nomor_id_pelanggan }} &bull; {{ $reading->pelanggan?->nama_lengkap }} ({{ $reading->periode }})</strong>
                        @elseif($payment)
                            <strong class="small font-mono-tabular">{{ $payment->nomor_bukti }} &bull; Rp {{ number_format($payment->nominal_bayar, 0, ',', '.') }}</strong>
                        @endif
                    </div>
                    <div class="d-flex align-items-center gap-2">
                        @if($photoUrl)
                            <button type="button" class="btn btn-kp-outline btn-sm py-0.5 px-2"
                                onclick="openPimpinanPhotoModal('{{ $photoUrl }}', '{{ e(($reading->pelanggan?->nomor_id_pelanggan ?? '') . ' - ' . ($reading->periode ?? '')) }}')">
                                <i class="fa-regular fa-image me-1"></i>Foto Meter
                            </button>
                        @endif
                        <span class="kp-pill {{ $k->status === 'menunggu' ? 'kp-pill-warning' : ($k->status === 'disetujui' ? 'kp-pill-success' : 'kp-pill-danger') }}">
                            {{ strtoupper($k->status) }}
                        </span>
                    </div>
                </div>

                <div class="small mb-2" style="color: var(--kp-text-secondary);">
                    Pemohon: <strong>{{ $k->pemohon?->name ?? '-' }}</strong> ({{ $k->created_at?->format('d M Y H:i') }}) &middot;
                    Alasan: {{ $k->alasan_koreksi }}
                </div>

                @if($isMeter && $reading)
                    <div class="small font-mono-tabular mb-2" style="color: var(--kp-text-muted);">
                        Tercatat: {{ $reading->stan_lalu }} → {{ $reading->stan_kini }} m³ ({{ $reading->pemakaian_m3 }} m³)
                        @if(isset($k->nilai_sesudah['stan_kini_usulan']))
                            | Usulan Cater: <strong class="text-primary">{{ $k->nilai_sesudah['stan_kini_usulan'] }} m³</strong>
                        @endif
                    </div>
                @endif

                @if(!empty($k->nilai_sesudah['rekomendasi_admin']))
                    <div class="small mb-2 p-2 rounded" style="background: var(--kp-primary-soft); color: var(--kp-primary);">
                        <strong>Verifikasi Admin ({{ $k->nilai_sesudah['diverifikasi_admin_oleh'] ?? 'Admin TU' }}):</strong>
                        Rekomendasi <strong>{{ strtoupper($k->nilai_sesudah['rekomendasi_admin']) }}</strong>
                        @if(isset($k->nilai_sesudah['stan_kini_rekomendasi_admin']))
                            ({{ $k->nilai_sesudah['stan_kini_rekomendasi_admin'] }} m³)
                        @endif
                        &mdash; {{ $k->nilai_sesudah['catatan_admin'] ?? '-' }}
                    </div>
                @endif

                @if(!empty($k->nilai_sesudah['rekomendasi_bendahara']))
                    <div class="small mb-2 p-2 rounded" style="background: var(--kp-primary-soft); color: var(--kp-primary);">
                        <strong>Verifikasi Bendahara ({{ $k->nilai_sesudah['diverifikasi_bendahara_oleh'] ?? 'Bendahara' }}):</strong>
                        Rekomendasi <strong>{{ strtoupper($k->nilai_sesudah['rekomendasi_bendahara']) }}</strong>
                        &mdash; {{ $k->nilai_sesudah['catatan_bendahara'] ?? '-' }}
                    </div>
                @endif

                @if($k->status === 'menunggu')
                    <form method="POST" action="{{ route('pimpinan.koreksi.resolve', $k) }}" class="row g-2 align-items-end mt-2">
                        @csrf
                        @if($isMeter)
                            <div class="col-12 col-md-3">
                                <label class="form-label small fw-semibold mb-1">Stan Kini Benar (m³)</label>
                                <input type="number" name="stan_kini_baru" class="form-control kp-input font-mono-tabular"
                                    value="{{ $k->nilai_sesudah['stan_kini_rekomendasi_admin'] ?? $k->nilai_sesudah['stan_kini_usulan'] ?? $reading?->stan_kini }}" min="0">
                            </div>
                        @endif
                        <div class="col-12 {{ $isMeter ? 'col-md-5' : 'col-md-8' }}">
                            <label class="form-label small fw-semibold mb-1">Catatan Keputusan Pimpinan *</label>
                            <input type="text" name="catatan_pimpinan" class="form-control kp-input" placeholder="Wajib isi alasan persetujuan / penolakan..." required minlength="5">
                        </div>
                        <div class="col-12 col-md-4 d-flex gap-2 justify-content-md-end">
                            <button type="submit" name="aksi" value="tolak" class="btn btn-kp-outline btn-sm">Tolak</button>
                            <button type="submit" name="aksi" value="setujui" class="btn btn-kp-primary btn-sm">
                                <i class="fa-solid fa-check me-1"></i>Setujui
                            </button>
                        </div>
                    </form>
                @else
                    <div class="small" style="color: var(--kp-text-muted);">
                        Diputuskan oleh <strong>{{ $k->penyetuju?->name ?? '-' }}</strong> ({{ $k->disetujui_pada?->format('d M Y H:i') }}): {{ $k->catatan_pimpinan }}
                    </div>
                @endif
            </div>
        @empty
            <div class="text-center py-4 small" style="color: var(--kp-text-muted);">
                Belum ada riwayat koreksi pembacaan meter atau pembayaran.
            </div>
        @endforelse
    </div>

{{-- TAB 3: Jejak Audit & Riwayat Login --}}
@else
    <div class="kp-card p-4 mb-4">
        <div class="d-flex flex-wrap align-items-center justify-content-between gap-2 mb-3">
            <h2 class="h6 fw-bold mb-0">Log Aktivitas Sistem (`audit_logs`)</h2>
            <form method="GET" action="{{ route('pimpinan.audit.index') }}" class="d-flex gap-2">
                <input type="hidden" name="tab" value="logs">
                <input type="text" name="q" value="{{ $search }}" class="form-control kp-input form-control-sm" placeholder="Cari aksi / nama pengurus...">
                <button type="submit" class="btn btn-kp-primary btn-sm">Filter</button>
            </form>
        </div>

        <div class="table-responsive">
            <table class="kp-table">
                <thead>
                    <tr>
                        <th>Waktu</th>
                        <th>Aktor</th>
                        <th>Aksi</th>
                        <th>Entitas</th>
                        <th>IP</th>
                    </tr>
                </thead>
                <tbody>
                    @forelse($auditLogs as $log)
                        <tr>
                            <td class="font-mono-tabular small text-nowrap">{{ $log->created_at?->format('d M Y H:i:s') }}</td>
                            <td>
                                <div class="fw-semibold small">{{ $log->actor?->name ?? 'Publik / Webhook' }}</div>
                                <div style="font-size: 0.72rem; color: var(--kp-text-muted);">{{ $log->actor?->role?->label ?? 'Sistem' }}</div>
                            </td>
                            <td><span class="kp-pill kp-pill-neutral font-mono-tabular">{{ $log->action }}</span></td>
                            <td class="small font-mono-tabular">{{ $log->entity_type ?? '-' }}{{ $log->entity_id ? ' #' . $log->entity_id : '' }}</td>
                            <td class="small font-mono-tabular" style="color: var(--kp-text-muted);">{{ $log->ip_address ?? '-' }}</td>
                        </tr>
                    @empty
                        <tr><td colspan="5" class="text-center py-4 small" style="color: var(--kp-text-muted);">Belum ada catatan audit.</td></tr>
                    @endforelse
                </tbody>
            </table>
        </div>
        <div class="mt-3">{{ $auditLogs->links() }}</div>
    </div>

    <div class="kp-card p-4">
        <h2 class="h6 fw-bold mb-3">Riwayat Login Terbaru (Web &amp; Android Cater)</h2>
        <div class="table-responsive">
            <table class="kp-table">
                <thead>
                    <tr>
                        <th>Waktu</th>
                        <th>Username</th>
                        <th>Platform</th>
                        <th>Status</th>
                        <th>Keterangan / IP</th>
                    </tr>
                </thead>
                <tbody>
                    @forelse($loginHistories as $lh)
                        <tr>
                            <td class="font-mono-tabular small">{{ $lh->created_at?->format('d M Y H:i') }}</td>
                            <td class="fw-semibold small">{{ $lh->username_attempt }}</td>
                            <td><span class="kp-pill kp-pill-primary">{{ strtoupper($lh->platform) }}</span></td>
                            <td>
                                <span class="kp-pill {{ $lh->success ? 'kp-pill-success' : 'kp-pill-danger' }}">
                                    {{ $lh->success ? 'Berhasil' : 'Gagal' }}
                                </span>
                            </td>
                            <td class="small" style="color: var(--kp-text-muted);">{{ $lh->reason ?: '-' }} ({{ $lh->ip_address ?? '-' }})</td>
                        </tr>
                    @empty
                        <tr><td colspan="5" class="text-center py-4 small" style="color: var(--kp-text-muted);">Belum ada riwayat login.</td></tr>
                    @endforelse
                </tbody>
            </table>
        </div>
    </div>
@endif

{{-- Lightbox Foto Meter --}}
<div class="modal fade" id="pimpinanPhotoModal" tabindex="-1" aria-hidden="true">
    <div class="modal-dialog modal-dialog-centered modal-lg">
        <div class="modal-content p-3">
            <div class="modal-header border-0 pb-2">
                <h5 class="modal-title fw-bold small" id="pimpinanPhotoTitle">Bukti Foto Meter</h5>
                <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Tutup"></button>
            </div>
            <div class="modal-body text-center pt-0">
                <img id="pimpinanPhotoImg" src="" alt="Bukti Foto Meter" class="img-fluid rounded-3" style="max-height: 70vh;">
            </div>
        </div>
    </div>
</div>
@endsection

@push('scripts')
<script>
function openPimpinanPhotoModal(url, title) {
    document.getElementById('pimpinanPhotoImg').src = url;
    document.getElementById('pimpinanPhotoTitle').textContent = 'Bukti Foto Meter — ' + title;
    window.bootstrap.Modal.getOrCreateInstance(document.getElementById('pimpinanPhotoModal')).show();
}
</script>
@endpush
