@extends('admin.layout')

@section('title', 'Data Pelanggan')
@section('breadcrumb', 'Data Pelanggan')
@section('page_heading', 'Data Pelanggan')

@section('page_cta')
    <button type="button" class="btn btn-kp-primary btn-sm" data-bs-toggle="modal" data-bs-target="#addCustomerModal">
        <i class="fa-solid fa-plus me-1"></i>Tambah Pelanggan
    </button>
@endsection

@section('content')
{{-- Filter Bar Horizontal (100% Persis Mockup Data Pelanggan) --}}
<div class="kp-card p-3 mb-3">
    <form method="GET" action="{{ route('admin.pelanggan.index') }}" class="d-flex flex-wrap align-items-center gap-2">
        <div class="flex-grow-1" style="min-width: 210px;">
            <input type="text" name="q" value="{{ $search }}" class="form-control kp-input" placeholder="Cari ID (010001), nama, atau alamat...">
        </div>
        <select name="jalur_id" class="form-select kp-select" style="width: auto; min-width: 140px;" onchange="this.form.submit()">
            <option value="">Semua Jalur</option>
            @foreach($jalurs as $j)
                <option value="{{ $j->id }}" @selected($jalurId == $j->id)>Jalur {{ $j->kode_jalur }}</option>
            @endforeach
        </select>
        <select name="golongan_id" class="form-select kp-select" style="width: auto; min-width: 155px;" onchange="this.form.submit()">
            <option value="">Semua Golongan</option>
            @foreach($golongans as $g)
                <option value="{{ $g->id }}" @selected($golonganId == $g->id)>{{ $g->nama_golongan }}</option>
            @endforeach
        </select>
        <select name="status" class="form-select kp-select" style="width: auto; min-width: 135px;" onchange="this.form.submit()">
            <option value="">Status: Semua</option>
            <option value="aktif" @selected($status === 'aktif')>Status: Aktif</option>
            <option value="nonaktif" @selected($status === 'nonaktif')>Status: Nonaktif</option>
        </select>
        <button type="submit" class="btn btn-kp-outline">Filter</button>
        <span class="kp-pill kp-pill-primary ms-auto py-1.5 px-3 font-mono-tabular">
            {{ number_format($pelanggan->total()) }} Pelanggan
        </span>
    </form>
</div>

{{-- Tabel Data Pelanggan (Persis Mockup) --}}
<div class="kp-card overflow-hidden">
    <div class="table-responsive">
        <table class="kp-table">
            <thead>
                <tr>
                    <th>ID Pelanggan</th>
                    <th>Nama Pelanggan</th>
                    <th>Alamat / RT-RW</th>
                    <th>Jalur</th>
                    <th>Golongan</th>
                    <th>Stan Akhir</th>
                    <th>Status</th>
                    <th class="text-end">Aksi</th>
                </tr>
            </thead>
            <tbody>
                @forelse($pelanggan as $p)
                    <tr>
                        <td class="font-mono-tabular fw-bold" style="color: var(--kp-primary);">{{ $p->nomor_id_pelanggan }}</td>
                        <td class="fw-semibold">{{ $p->nama_lengkap }}</td>
                        <td style="color: var(--kp-text-secondary);">{{ $p->alamat }}</td>
                        <td>Jalur {{ $p->jalur?->kode_jalur }}</td>
                        <td>{{ $p->golongan?->nama_golongan }}</td>
                        <td class="font-mono-tabular">{{ $p->latestReading ? $p->latestReading->stan_kini : $p->stan_awal }} m³</td>
                        <td>
                            <span class="kp-pill {{ $p->status === 'aktif' ? 'kp-pill-success' : 'kp-pill-neutral' }}">
                                {{ ucfirst($p->status) }}
                            </span>
                        </td>
                        <td class="text-end text-nowrap">
                            <form method="POST" action="{{ route('admin.pelanggan.update', $p) }}" class="d-inline">
                                @csrf @method('PUT')
                                <input type="hidden" name="golongan_id" value="{{ $p->golongan_id }}">
                                <input type="hidden" name="nama_lengkap" value="{{ $p->nama_lengkap }}">
                                <input type="hidden" name="alamat" value="{{ $p->alamat }}">
                                <input type="hidden" name="nomor_telepon" value="{{ $p->nomor_telepon }}">
                                <input type="hidden" name="status" value="{{ $p->status === 'aktif' ? 'nonaktif' : 'aktif' }}">
                                <button type="submit" class="btn btn-kp-outline btn-sm py-1 px-2.5">
                                    {{ $p->status === 'aktif' ? 'Nonaktifkan' : 'Aktifkan' }}
                                </button>
                            </form>
                        </td>
                    </tr>
                @empty
                    <tr><td colspan="8" class="text-center py-4" style="color: var(--kp-text-muted);">Tidak ada data pelanggan cocok.</td></tr>
                @endforelse
            </tbody>
        </table>
    </div>
    <div class="px-4 py-3 border-top d-flex justify-content-between align-items-center flex-wrap gap-2" style="border-color: var(--kp-border) !important;">
        <div class="small" style="color: var(--kp-text-muted);">
            Menampilkan {{ $pelanggan->firstItem() ?? 0 }}–{{ $pelanggan->lastItem() ?? 0 }} dari {{ $pelanggan->total() }} pelanggan
        </div>
        {{ $pelanggan->links('pagination::bootstrap-5') }}
    </div>
</div>

{{-- Modal Tambah Pelanggan + Auto-Preview 6 Digit ID --}}
<div class="modal fade" id="addCustomerModal" tabindex="-1" aria-hidden="true">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content p-3">
            <form method="POST" action="{{ route('admin.pelanggan.store') }}">
                @csrf
                <div class="modal-header border-0 pb-2">
                    <h5 class="modal-title fw-bold">Tambah Pelanggan Baru</h5>
                    <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
                </div>
                <div class="modal-body pt-1">
                    <div class="kp-banner-info mb-3 d-flex justify-content-between align-items-center">
                        <span class="small">Estimasi Nomor ID Pelanggan (6 digit):</span>
                        <span id="previewNomorId" class="font-mono-tabular fw-bold fs-5">—</span>
                    </div>
                    <div class="row g-2 mb-3">
                        <div class="col-6">
                            <label class="form-label small fw-semibold">Jalur</label>
                            <select name="jalur_id" id="modalJalurSelect" class="form-select kp-select" required>
                                @foreach($jalurs as $j)
                                    <option value="{{ $j->id }}">Jalur {{ $j->kode_jalur }} — {{ $j->nama_jalur }}</option>
                                @endforeach
                            </select>
                        </div>
                        <div class="col-6">
                            <label class="form-label small fw-semibold">Golongan</label>
                            <select name="golongan_id" class="form-select kp-select" required>
                                @foreach($golongans as $g)
                                    <option value="{{ $g->id }}">{{ $g->nama_golongan }}</option>
                                @endforeach
                            </select>
                        </div>
                    </div>
                    <div class="mb-3">
                        <label class="form-label small fw-semibold">Nama Lengkap</label>
                        <input type="text" name="nama_lengkap" class="form-control kp-input" required>
                    </div>
                    <div class="mb-3">
                        <label class="form-label small fw-semibold">Alamat Lengkap</label>
                        <textarea name="alamat" rows="2" class="form-control kp-input" required></textarea>
                    </div>
                    <div class="row g-2">
                        <div class="col-7">
                            <label class="form-label small fw-semibold">No. Telepon (Privat)</label>
                            <input type="text" name="nomor_telepon" class="form-control kp-input" placeholder="08xxxxxxxxxx">
                        </div>
                        <div class="col-5">
                            <label class="form-label small fw-semibold">Stan Awal (m³)</label>
                            <input type="number" name="stan_awal" min="0" value="0" class="form-control kp-input font-mono-tabular">
                        </div>
                    </div>
                </div>
                <div class="modal-footer border-0">
                    <button type="button" class="btn btn-kp-outline" data-bs-dismiss="modal">Batal</button>
                    <button type="submit" class="btn btn-kp-primary">Simpan Pelanggan</button>
                </div>
            </form>
        </div>
    </div>
</div>
@endsection

@push('scripts')
<script>
(function () {
    var sel = document.getElementById('modalJalurSelect');
    var out = document.getElementById('previewNomorId');
    function loadNext() {
        if (!sel || !out || !sel.value) return;
        fetch('{{ route("panel.pelanggan.next-number") }}?jalur_id=' + encodeURIComponent(sel.value), { headers: { 'Accept': 'application/json' } })
            .then(function (r) { return r.json(); })
            .then(function (res) { if (res.data) out.textContent = res.data.nomor_id_pelanggan; });
    }
    if (sel) {
        sel.addEventListener('change', loadNext);
        loadNext();
    }
})();
</script>
@endpush
