@extends('admin.layout')

@section('title', 'Golongan & Versi Tarif')

@section('content')
<div class="mb-4">
    <h1 class="h4 fw-bold mb-1">Golongan Pelanggan &amp; Versi Tarif</h1>
    <p class="small mb-0" style="color: var(--on-surface-variant);">
        Biaya tetap (abodemen) default <span class="font-mono-tabular fw-semibold">Rp 5.000</span>. Setiap pengajuan perubahan tarif disimpan sebagai versi baru dan wajib disetujui <strong>Pimpinan (Ketua)</strong> agar riwayat tagihan lama tetap utuh.
    </p>
</div>

<div class="row g-3">
    <div class="col-12 col-lg-5">
        <div class="m3-card p-4">
            <h2 class="h6 fw-bold mb-3">Ajukan Pembaruan Versi Tarif</h2>
            <form method="POST" action="{{ route('admin.tarif.propose') }}">
                @csrf
                <div class="mb-3">
                    <label class="form-label small fw-semibold">Golongan</label>
                    <select name="golongan_id" class="form-select m3-input" required>
                        @foreach($golongans as $g)
                            <option value="{{ $g->id }}">{{ $g->nama_golongan }} ({{ $g->kode_golongan }})</option>
                        @endforeach
                    </select>
                </div>
                <div class="row g-2 mb-3">
                    <div class="col-6">
                        <label class="form-label small fw-semibold">Tarif per m³ (Rp)</label>
                        <input type="number" name="tarif_per_m3" min="0" value="2500" class="form-control m3-input font-mono-tabular" required>
                    </div>
                    <div class="col-6">
                        <label class="form-label small fw-semibold">Biaya Abodemen (Rp)</label>
                        <input type="number" name="biaya_abodemen" min="0" value="5000" class="form-control m3-input font-mono-tabular" required>
                    </div>
                </div>
                <div class="row g-2 mb-3">
                    <div class="col-6">
                        <label class="form-label small fw-semibold">Biaya Admin (Rp)</label>
                        <input type="number" name="biaya_admin" min="0" value="0" class="form-control m3-input font-mono-tabular">
                    </div>
                    <div class="col-6">
                        <label class="form-label small fw-semibold">Subsidi (Rp)</label>
                        <input type="number" name="subsidi" min="0" value="0" class="form-control m3-input font-mono-tabular">
                    </div>
                </div>
                <div class="mb-3">
                    <label class="form-label small fw-semibold">Berlaku Mulai</label>
                    <input type="date" name="berlaku_mulai" value="{{ now()->addMonth()->startOfMonth()->toDateString() }}" class="form-control m3-input" required>
                </div>
                <div class="mb-3">
                    <label class="form-label small fw-semibold">Catatan / Alasan Perubahan</label>
                    <textarea name="catatan_persetujuan" rows="2" class="form-control m3-input" placeholder="Dasar keputusan musyawarah pengurus..."></textarea>
                </div>
                <button type="submit" class="btn btn-m3-primary w-100">
                    <i class="fa-solid fa-paper-plane me-2"></i>Ajukan ke Pimpinan
                </button>
            </form>
        </div>
    </div>

    <div class="col-12 col-lg-7">
        @foreach($golongans as $g)
            <div class="m3-card p-3 p-lg-4 mb-3">
                <h3 class="h6 fw-bold mb-3">{{ $g->nama_golongan }} <span class="font-mono-tabular small opacity-75">({{ $g->kode_golongan }})</span></h3>
                @foreach($g->versiTarif as $v)
                    <div class="m3-tonal-block mb-2 d-flex flex-wrap justify-content-between align-items-center gap-2">
                        <div>
                            <span class="font-mono-tabular fw-bold me-2">v{{ $v->nomor_versi }}</span>
                            <span class="font-mono-tabular">Rp {{ number_format($v->tarif_per_m3, 0, ',', '.') }}/m³</span>
                            <span class="mx-1">+</span>
                            <span class="font-mono-tabular">Abodemen Rp {{ number_format($v->biaya_abodemen, 0, ',', '.') }}</span>
                            <div class="small mt-1" style="color: var(--on-surface-variant);">
                                Berlaku: {{ $v->berlaku_mulai->format('d M Y') }} • {{ $v->catatan_persetujuan ?? '-' }}
                            </div>
                        </div>
                        <span class="m3-badge {{ $v->status === 'aktif' ? 'm3-badge-success' : ($v->status === 'menunggu_persetujuan' ? 'm3-badge-warning' : 'm3-badge-error') }}">
                            {{ str_replace('_', ' ', ucfirst($v->status)) }}
                        </span>
                    </div>
                @endforeach
            </div>
        @endforeach
    </div>
</div>
@endsection
