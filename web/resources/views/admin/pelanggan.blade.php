@extends('admin.layout')

@section('title', 'Manajemen Pelanggan')

@section('content')
<div class="d-flex flex-wrap justify-content-between align-items-center gap-2 mb-3">
    <div>
        <h1 class="h4 fw-bold mb-1">Data Master Pelanggan</h1>
        <p class="small mb-0" style="color: var(--on-surface-variant);">ID Pelanggan 6 digit otomatis: <span class="font-mono-tabular">2 digit jalur + 4 digit urutan</span> (contoh <span class="font-mono-tabular fw-semibold">010001</span>).</p>
    </div>
    <button type="button" class="btn btn-m3-primary" data-bs-toggle="modal" data-bs-target="#addCustomerModal">
        <i class="fa-solid fa-plus me-2"></i>Tambah Pelanggan
    </button>
</div>

{{-- Filter Bar M3 --}}
<div class="m3-card p-3 mb-3">
    <form method="GET" action="{{ route('admin.pelanggan.index') }}" class="row g-2 align-items-center">
        <div class="col-12 col-md-4">
            <input type="text" name="q" value="{{ $search }}" class="form-control m3-input m3-pill-search" placeholder="Cari ID (010001), nama, atau alamat...">
        </div>
        <div class="col-6 col-md-2">
            <select name="jalur_id" class="form-select m3-input">
                <option value="">Semua Jalur</option>
                @foreach($jalurs as $j)
                    <option value="{{ $j->id }}" @selected($jalurId == $j->id)>Jalur {{ $j->kode_jalur }}</option>
                @endforeach
            </select>
        </div>
        <div class="col-6 col-md-2">
            <select name="golongan_id" class="form-select m3-input">
                <option value="">Semua Golongan</option>
                @foreach($golongans as $g)
                    <option value="{{ $g->id }}" @selected($golonganId == $g->id)>{{ $g->nama_golongan }}</option>
                @endforeach
            </select>
        </div>
        <div class="col-6 col-md-2">
            <select name="status" class="form-select m3-input">
                <option value="">Semua Status</option>
                <option value="aktif" @selected($status === 'aktif')>Aktif</option>
                <option value="nonaktif" @selected($status === 'nonaktif')>Nonaktif</option>
            </select>
        </div>
        <div class="col-6 col-md-2 d-grid">
            <button type="submit" class="btn btn-m3-tonal">Filter</button>
        </div>
    </form>
</div>

{{-- Tabel Data Pelanggan --}}
<div class="m3-card p-0 overflow-hidden">
    <div class="table-responsive">
        <table class="table table-hover align-middle mb-0">
            <thead>
                <tr class="small" style="background: var(--surface-container-low); color: var(--on-surface-variant);">
                    <th class="ps-3">ID Pelanggan</th>
                    <th>Nama &amp; Alamat</th>
                    <th>Jalur</th>
                    <th>Golongan</th>
                    <th>Stan Terakhir</th>
                    <th>Status</th>
                    <th class="text-end pe-3">Aksi</th>
                </tr>
            </thead>
            <tbody>
                @forelse($pelanggan as $p)
                    <tr>
                        <td class="ps-3 font-mono-tabular fw-bold" style="color: var(--primary);">{{ $p->nomor_id_pelanggan }}</td>
                        <td>
                            <div class="fw-semibold">{{ $p->nama_lengkap }}</div>
                            <div class="small" style="color: var(--on-surface-variant);">{{ $p->alamat }}</div>
                        </td>
                        <td><span class="m3-badge m3-badge-primary font-mono-tabular">{{ $p->jalur?->kode_jalur }}</span></td>
                        <td>{{ $p->golongan?->nama_golongan }}</td>
                        <td class="font-mono-tabular">{{ $p->latestReading ? $p->latestReading->stan_kini : $p->stan_awal }} m³</td>
                        <td>
                            <span class="m3-badge {{ $p->status === 'aktif' ? 'm3-badge-success' : 'm3-badge-error' }}">
                                {{ ucfirst($p->status) }}
                            </span>
                        </td>
                        <td class="text-end pe-3">
                            <form method="POST" action="{{ route('admin.pelanggan.update', $p) }}" class="d-inline">
                                @csrf @method('PUT')
                                <input type="hidden" name="golongan_id" value="{{ $p->golongan_id }}">
                                <input type="hidden" name="nama_lengkap" value="{{ $p->nama_lengkap }}">
                                <input type="hidden" name="alamat" value="{{ $p->alamat }}">
                                <input type="hidden" name="nomor_telepon" value="{{ $p->nomor_telepon }}">
                                <input type="hidden" name="status" value="{{ $p->status === 'aktif' ? 'nonaktif' : 'aktif' }}">
                                <button type="submit" class="btn btn-sm btn-m3-tonal">
                                    {{ $p->status === 'aktif' ? 'Nonaktifkan' : 'Aktifkan' }}
                                </button>
                            </form>
                        </td>
                    </tr>
                @empty
                    <tr><td colspan="7" class="text-center py-4" style="color: var(--on-surface-variant);">Tidak ada data pelanggan.</td></tr>
                @endforelse
            </tbody>
        </table>
    </div>
    <div class="p-3 border-top d-flex justify-content-between align-items-center flex-wrap gap-2">
        <div class="small" style="color: var(--on-surface-variant);">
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
                <div class="modal-header border-0">
                    <h5 class="modal-title fw-bold">Tambah Pelanggan Baru</h5>
                    <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
                </div>
                <div class="modal-body">
                    <div class="m3-tonal-block mb-3 d-flex justify-content-between align-items-center">
                        <span class="small">Estimasi Nomor ID Pelanggan:</span>
                        <span id="previewNomorId" class="font-mono-tabular fw-bold fs-5" style="color: var(--primary);">—</span>
                    </div>
                    <div class="row g-2 mb-3">
                        <div class="col-6">
                            <label class="form-label small fw-semibold">Jalur</label>
                            <select name="jalur_id" id="modalJalurSelect" class="form-select m3-input" required>
                                @foreach($jalurs as $j)
                                    <option value="{{ $j->id }}">Jalur {{ $j->kode_jalur }} — {{ $j->nama_jalur }}</option>
                                @endforeach
                            </select>
                        </div>
                        <div class="col-6">
                            <label class="form-label small fw-semibold">Golongan</label>
                            <select name="golongan_id" class="form-select m3-input" required>
                                @foreach($golongans as $g)
                                    <option value="{{ $g->id }}">{{ $g->nama_golongan }}</option>
                                @endforeach
                            </select>
                        </div>
                    </div>
                    <div class="mb-3">
                        <label class="form-label small fw-semibold">Nama Lengkap</label>
                        <input type="text" name="nama_lengkap" class="form-control m3-input" required>
                    </div>
                    <div class="mb-3">
                        <label class="form-label small fw-semibold">Alamat Lengkap</label>
                        <textarea name="alamat" rows="2" class="form-control m3-input" required></textarea>
                    </div>
                    <div class="row g-2">
                        <div class="col-7">
                            <label class="form-label small fw-semibold">No. Telepon (Privat)</label>
                            <input type="text" name="nomor_telepon" class="form-control m3-input" placeholder="08xxxxxxxxxx">
                        </div>
                        <div class="col-5">
                            <label class="form-label small fw-semibold">Stan Awal (m³)</label>
                            <input type="number" name="stan_awal" min="0" value="0" class="form-control m3-input font-mono-tabular">
                        </div>
                    </div>
                </div>
                <div class="modal-footer border-0">
                    <button type="button" class="btn btn-m3-tonal" data-bs-dismiss="modal">Batal</button>
                    <button type="submit" class="btn btn-m3-primary">Simpan Pelanggan</button>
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
