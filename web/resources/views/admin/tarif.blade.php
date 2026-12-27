@extends('admin.layout')

@section('title', 'Golongan & Versi Tarif')
@section('breadcrumb', 'Golongan & Tarif')
@section('page_heading', 'Golongan & Versi Tarif')

@section('content')
<div class="d-flex flex-wrap justify-content-between align-items-end gap-2 mb-4">
    <div>
        <h2 class="h4 fw-bold mb-1">Selamat Datang, {{ auth()->user()->name }}</h2>
        <p class="small mb-0" style="color: var(--kp-text-muted);">
            Kelola kategori golongan pelanggan, tarif per meter kubik, biaya tetap (abodemen Rp 5.000), serta pengajuan pembaruan versi tarif.
        </p>
    </div>
    <button type="button" class="btn btn-kp-primary" data-bs-toggle="modal" data-bs-target="#proposeTarifModal">
        <i class="fa-solid fa-plus me-1"></i>Ajukan Versi Tarif
    </button>
</div>

{{-- Layout 2 Kolom Persis Mockup Golongan & Tarif --}}
<div class="row g-3">
    <div class="col-12 col-xl-8">
        <div class="kp-card overflow-hidden h-100 d-flex flex-column">
            <div class="p-4">
                <h3 class="h6 fw-bold mb-1">Daftar Golongan &amp; Tarif Aktif</h3>
                <div class="small" style="color: var(--kp-text-muted);">Kategori golongan dan rincian tarif dasar air yang berlaku saat ini</div>
            </div>
            <div class="table-responsive flex-grow-1">
                <table class="kp-table">
                    <thead>
                        <tr>
                            <th>No.</th>
                            <th>Golongan</th>
                            <th>Tarif per m³</th>
                            <th>Biaya Tetap (Abodemen)</th>
                            <th>Versi</th>
                            <th>Status</th>
                        </tr>
                    </thead>
                    <tbody>
                        @foreach($golongans as $idx => $g)
                            @php $aktif = $g->versiTarif->firstWhere('status', 'aktif'); @endphp
                            <tr>
                                <td class="font-mono-tabular" style="color: var(--kp-text-muted);">{{ $idx + 1 }}</td>
                                <td class="fw-semibold">{{ $g->nama_golongan }} <span class="small font-mono-tabular" style="color: var(--kp-text-muted);">({{ $g->kode_golongan }})</span></td>
                                <td class="font-mono-tabular fw-semibold">Rp {{ number_format($aktif?->tarif_per_m3 ?? 0, 0, ',', '.') }}/m³</td>
                                <td class="font-mono-tabular">Rp {{ number_format($aktif?->biaya_abodemen ?? 5000, 0, ',', '.') }}</td>
                                <td class="font-mono-tabular">v{{ $aktif?->nomor_versi ?? 1 }}</td>
                                <td><span class="kp-pill kp-pill-success">Aktif</span></td>
                            </tr>
                        @endforeach
                    </tbody>
                </table>
            </div>
            <div class="px-4 py-3 border-top small" style="border-color: var(--kp-border) !important; color: var(--kp-text-muted);">
                <i class="fa-solid fa-circle-info me-1" style="color: var(--kp-primary);"></i>
                Berlaku untuk seluruh pelanggan terdaftar; perubahan tarif baru menunggu persetujuan Pimpinan (Ketua).
            </div>
        </div>
    </div>

    <div class="col-12 col-xl-4">
        <div class="kp-card p-4 h-100 d-flex flex-column justify-content-between">
            <div>
                <h3 class="h6 fw-bold mb-1">Riwayat &amp; Usulan Versi Tarif</h3>
                <p class="small mb-3" style="color: var(--kp-text-muted);">Daftar usulan baru dan riwayat versi tarif terdaftar</p>

                <div class="d-flex flex-column gap-2.5 mb-3">
                    @foreach($golongans->flatMap->versiTarif->sortByDesc('id')->take(5) as $v)
                        <div class="kp-sub-box">
                            <div class="d-flex justify-content-between align-items-center mb-1">
                                <span class="fw-bold small font-mono-tabular">Versi v{{ $v->nomor_versi }} &middot; {{ $golongans->firstWhere('id', $v->golongan_id)?->kode_golongan }}</span>
                                <span class="kp-pill {{ $v->status === 'aktif' ? 'kp-pill-success' : ($v->status === 'menunggu_persetujuan' ? 'kp-pill-warning' : 'kp-pill-danger') }}" style="font-size: 0.68rem;">
                                    {{ $v->status === 'aktif' ? 'Disetujui Ketua' : ($v->status === 'menunggu_persetujuan' ? 'Menunggu Persetujuan' : ucfirst($v->status)) }}
                                </span>
                            </div>
                            <div class="small font-mono-tabular">
                                Tarif: Rp {{ number_format($v->tarif_per_m3, 0, ',', '.') }}/m³ &middot; Abodemen: Rp {{ number_format($v->biaya_abodemen, 0, ',', '.') }}
                            </div>
                            <div class="mt-1" style="font-size: 0.74rem; color: var(--kp-text-muted);">
                                Berlaku: {{ $v->berlaku_mulai->format('d M Y') }} &middot; {{ $v->pengaju?->name ?? 'Admin' }}
                            </div>
                        </div>
                    @endforeach
                </div>
            </div>

            <div class="kp-sub-box small" style="color: var(--kp-text-muted);">
                <i class="fa-solid fa-circle-info me-1" style="color: var(--kp-primary);"></i>
                Riwayat tagihan lama tetap menyimpan snapshot versi tarif saat diterbitkan.
            </div>
        </div>
    </div>
</div>

{{-- Modal Ajukan Versi Tarif --}}
<div class="modal fade" id="proposeTarifModal" tabindex="-1" aria-hidden="true">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content p-3">
            <form method="POST" action="{{ route('admin.tarif.propose') }}">
                @csrf
                <div class="modal-header border-0 pb-2">
                    <h5 class="modal-title fw-bold">Ajukan Pembaruan Versi Tarif</h5>
                    <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
                </div>
                <div class="modal-body pt-1">
                    <div class="mb-3">
                        <label class="form-label small fw-semibold">Golongan</label>
                        <select name="golongan_id" class="form-select kp-select" required>
                            @foreach($golongans as $g)
                                <option value="{{ $g->id }}">{{ $g->nama_golongan }} ({{ $g->kode_golongan }})</option>
                            @endforeach
                        </select>
                    </div>
                    <div class="row g-2 mb-3">
                        <div class="col-6">
                            <label class="form-label small fw-semibold">Tarif per m³ (Rp)</label>
                            <input type="number" name="tarif_per_m3" min="0" value="2500" class="form-control kp-input font-mono-tabular" required>
                        </div>
                        <div class="col-6">
                            <label class="form-label small fw-semibold">Biaya Abodemen (Rp)</label>
                            <input type="number" name="biaya_abodemen" min="0" value="5000" class="form-control kp-input font-mono-tabular" required>
                        </div>
                    </div>
                    <div class="row g-2 mb-3">
                        <div class="col-6">
                            <label class="form-label small fw-semibold">Biaya Admin (Rp)</label>
                            <input type="number" name="biaya_admin" min="0" value="0" class="form-control kp-input font-mono-tabular">
                        </div>
                        <div class="col-6">
                            <label class="form-label small fw-semibold">Subsidi (Rp)</label>
                            <input type="number" name="subsidi" min="0" value="0" class="form-control kp-input font-mono-tabular">
                        </div>
                    </div>
                    <div class="mb-3">
                        <label class="form-label small fw-semibold">Berlaku Mulai</label>
                        <input type="date" name="berlaku_mulai" value="{{ now()->addMonth()->startOfMonth()->toDateString() }}" class="form-control kp-input" required>
                    </div>
                    <div>
                        <label class="form-label small fw-semibold">Alasan Pengajuan</label>
                        <textarea name="catatan_persetujuan" rows="2" class="form-control kp-input" placeholder="Dasar keputusan musyawarah pengurus..."></textarea>
                    </div>
                </div>
                <div class="modal-footer border-0">
                    <button type="button" class="btn btn-kp-outline" data-bs-dismiss="modal">Batal</button>
                    <button type="submit" class="btn btn-kp-primary">Ajukan ke Pimpinan</button>
                </div>
            </form>
        </div>
    </div>
</div>
@endsection
