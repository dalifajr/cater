@extends('admin.layout')

@section('title', 'Jalur & Penugasan Cater')
@section('breadcrumb', 'Jalur & Penugasan')
@section('page_heading', 'Jalur Operasional & Penugasan Cater')

@section('page_cta')
    <button type="button" class="btn btn-kp-primary btn-sm" data-bs-toggle="modal" data-bs-target="#addJalurModal">
        <i class="fa-solid fa-plus me-1"></i>Tambah Jalur
    </button>
@endsection

@section('content')
<p class="small mb-3" style="color: var(--kp-text-muted);">
    Kelola wilayah operasional, penugasan petugas cater, dan sinkronisasi rute pencatatan meter air.
</p>

{{-- 3 Kartu Jalur Sejajar (100% Persis Mockup Jalur & Penugasan) --}}
<div class="row g-3 mb-4">
    @foreach($jalurs as $j)
        @php
            $activeCater = $j->activePenugasan->first()?->cater;
            $cInit = $activeCater ? strtoupper(mb_substr($activeCater->name, 0, 1)) : '?';
        @endphp
        <div class="col-12 col-lg-4">
            <div class="kp-card p-4 h-100 d-flex flex-column justify-content-between">
                <div>
                    <span class="kp-pill kp-pill-primary font-mono-tabular mb-2">Jalur {{ $j->kode_jalur }}</span>
                    <h2 class="h6 fw-bold mb-3">{{ $j->nama_jalur }}</h2>

                    <div class="kp-sub-box d-flex align-items-center gap-2.5 mb-3">
                        <div class="kp-avatar">{{ $cInit }}</div>
                        <div class="min-w-0">
                            <div class="fw-semibold small text-truncate">{{ $activeCater?->name ?? 'Belum ditugaskan' }}</div>
                            <div style="font-size: 0.74rem; color: var(--kp-text-muted);">Cater &middot; Unit Teknis</div>
                        </div>
                    </div>

                    <div class="small fw-semibold mb-3 font-mono-tabular">{{ $j->pelanggan_count }} Pelanggan Aktif</div>
                </div>

                <form method="POST" action="{{ route('admin.jalur.assign', $j) }}">
                    @csrf
                    <div class="d-flex align-items-center justify-content-between gap-2">
                        <select name="user_id" class="form-select kp-select form-select-sm" required>
                            @foreach($caters as $c)
                                <option value="{{ $c->id }}" @selected($activeCater && $activeCater->id === $c->id)>
                                    {{ $c->name }} ({{ '@' . $c->username }})
                                </option>
                            @endforeach
                        </select>
                        <button type="submit" class="btn btn-kp-outline btn-sm text-nowrap">Ubah Penugasan</button>
                    </div>
                </form>
            </div>
        </div>
    @endforeach
</div>

{{-- Tabel Ringkasan Pembagian Wilayah (Persis Mockup) --}}
<div class="kp-card overflow-hidden">
    <div class="p-4">
        <h3 class="h6 fw-bold mb-0">Ringkasan Pembagian Wilayah &amp; Urutan Pencatatan</h3>
    </div>
    <div class="table-responsive">
        <table class="kp-table">
            <thead>
                <tr>
                    <th>No.</th>
                    <th>Jalur</th>
                    <th>Deskripsi Wilayah</th>
                    <th>Petugas Cater</th>
                    <th>Jumlah Pelanggan</th>
                    <th>Status Akses Android</th>
                </tr>
            </thead>
            <tbody>
                @foreach($jalurs as $idx => $j)
                    @php $activeCater = $j->activePenugasan->first()?->cater; @endphp
                    <tr>
                        <td class="font-mono-tabular" style="color: var(--kp-text-muted);">{{ $idx + 1 }}</td>
                        <td class="fw-semibold">Jalur {{ $j->kode_jalur }} &middot; {{ $j->nama_jalur }}</td>
                        <td style="color: var(--kp-text-secondary);">{{ $j->deskripsi ?? '-' }}</td>
                        <td>
                            <div class="fw-semibold small">{{ $activeCater?->name ?? '-' }}</div>
                            <div style="font-size: 0.74rem; color: var(--kp-text-muted);">Cater &middot; Unit Teknis</div>
                        </td>
                        <td class="font-mono-tabular fw-semibold">{{ $j->pelanggan_count }} Pelanggan</td>
                        <td>
                            <span class="kp-pill kp-pill-neutral">
                                <i class="fa-solid fa-lock" style="font-size: 0.68rem;"></i> Terkunci per Jalur
                            </span>
                        </td>
                    </tr>
                @endforeach
            </tbody>
        </table>
    </div>
    <div class="px-4 py-3 border-top small" style="border-color: var(--kp-border) !important; color: var(--kp-text-muted);">
        Total: {{ $jalurs->count() }} Jalur Operasional &middot; {{ $jalurs->sum('pelanggan_count') }} Pelanggan
    </div>
</div>

{{-- Modal Tambah Jalur --}}
<div class="modal fade" id="addJalurModal" tabindex="-1" aria-hidden="true">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content p-3">
            <form method="POST" action="{{ route('admin.jalur.store') }}">
                @csrf
                <div class="modal-header border-0 pb-2">
                    <h5 class="modal-title fw-bold">Tambah Jalur Operasional</h5>
                    <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
                </div>
                <div class="modal-body pt-1">
                    <div class="mb-3">
                        <label class="form-label small fw-semibold">Kode Jalur (2 Digit Angka)</label>
                        <input type="text" name="kode_jalur" maxlength="2" pattern="[0-9]{2}" class="form-control kp-input font-mono-tabular" placeholder="contoh: 04" required>
                    </div>
                    <div class="mb-3">
                        <label class="form-label small fw-semibold">Nama Jalur</label>
                        <input type="text" name="nama_jalur" class="form-control kp-input" placeholder="Jalur 04 — Dusun ..." required>
                    </div>
                    <div>
                        <label class="form-label small fw-semibold">Deskripsi Wilayah</label>
                        <textarea name="deskripsi" rows="2" class="form-control kp-input"></textarea>
                    </div>
                </div>
                <div class="modal-footer border-0">
                    <button type="button" class="btn btn-kp-outline" data-bs-dismiss="modal">Batal</button>
                    <button type="submit" class="btn btn-kp-primary">Simpan Jalur</button>
                </div>
            </form>
        </div>
    </div>
</div>
@endsection
