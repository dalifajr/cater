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
    Kelola wilayah operasional, penugasan petugas cater, dan sinkronisasi rute pencatatan meter air. Klik kartu atau baris jalur untuk mengubah detail jalur.
</p>

{{-- 3 Kartu Jalur Sejajar (Klik Kartu untuk Edit Detail Jalur) --}}
<div class="row g-3 mb-4">
    @foreach($jalurs as $j)
        @php
            $activeCater = $j->activePenugasan->first()?->cater;
            $cInit = $activeCater ? strtoupper(mb_substr($activeCater->name, 0, 1)) : '?';
            $jData = json_encode([
                'id' => $j->id,
                'kode_jalur' => $j->kode_jalur,
                'nama_jalur' => $j->nama_jalur,
                'deskripsi' => $j->deskripsi ?? '',
                'is_active' => (bool) $j->is_active,
                'pelanggan_count' => (int) $j->pelanggan_count,
                'cater_id' => $activeCater?->id,
                'update_url' => route('admin.jalur.update', $j),
                'delete_url' => route('admin.jalur.destroy', $j),
            ]);
        @endphp
        <div class="col-12 col-lg-4">
            <div class="kp-card kp-card-clickable p-4 h-100 d-flex flex-column justify-content-between" data-edit-jalur="{{ $jData }}">
                <div>
                    <div class="d-flex justify-content-between align-items-center mb-2">
                        <span class="kp-pill kp-pill-primary font-mono-tabular">Jalur {{ $j->kode_jalur }}</span>
                        <span class="kp-pill {{ $j->is_active ? 'kp-pill-success' : 'kp-pill-neutral' }}">{{ $j->is_active ? 'Aktif' : 'Nonaktif' }}</span>
                    </div>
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

                <form method="POST" action="{{ route('admin.jalur.assign', $j) }}" data-no-row-click>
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

{{-- Tabel Ringkasan Pembagian Wilayah (Klik Baris untuk Edit) --}}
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
                    @php
                        $activeCater = $j->activePenugasan->first()?->cater;
                        $jData = json_encode([
                            'id' => $j->id,
                            'kode_jalur' => $j->kode_jalur,
                            'nama_jalur' => $j->nama_jalur,
                            'deskripsi' => $j->deskripsi ?? '',
                            'is_active' => (bool) $j->is_active,
                            'pelanggan_count' => (int) $j->pelanggan_count,
                            'cater_id' => $activeCater?->id,
                            'update_url' => route('admin.jalur.update', $j),
                            'delete_url' => route('admin.jalur.destroy', $j),
                        ]);
                    @endphp
                    <tr class="kp-row-clickable" data-edit-jalur="{{ $jData }}">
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

{{-- Modal Edit & Hapus Jalur --}}
<div class="modal fade" id="editJalurModal" tabindex="-1" aria-hidden="true">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content p-3">
            <form method="POST" id="editJalurForm">
                @csrf @method('PUT')
                <div class="modal-header border-0 pb-2">
                    <div>
                        <h5 class="modal-title fw-bold mb-0">Edit Jalur Operasional</h5>
                        <div class="small font-mono-tabular" style="color: var(--kp-primary);" id="ej_kode_badge">Jalur —</div>
                    </div>
                    <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
                </div>
                <div class="modal-body pt-1">
                    <div class="mb-3">
                        <label class="form-label small fw-semibold" for="ej_nama">Nama Jalur</label>
                        <input type="text" id="ej_nama" name="nama_jalur" class="form-control kp-input" required>
                    </div>
                    <div class="mb-3">
                        <label class="form-label small fw-semibold" for="ej_deskripsi">Deskripsi Wilayah</label>
                        <textarea id="ej_deskripsi" name="deskripsi" rows="2" class="form-control kp-input"></textarea>
                    </div>
                    <div>
                        <label class="form-label small fw-semibold" for="ej_active">Status Jalur</label>
                        <select id="ej_active" name="is_active" class="form-select kp-select">
                            <option value="1">Aktif</option>
                            <option value="0">Nonaktif</option>
                        </select>
                    </div>
                </div>
                <div class="modal-footer border-0 d-flex justify-content-between">
                    <button type="button" id="btnDeleteJalurTrigger" class="btn btn-kp-danger-soft d-none">
                        <i class="fa-regular fa-trash-can me-1"></i>Hapus
                    </button>
                    <div class="ms-auto d-flex gap-2">
                        <button type="button" class="btn btn-kp-outline" data-bs-dismiss="modal">Batal</button>
                        <button type="submit" class="btn btn-kp-primary">Simpan Perubahan</button>
                    </div>
                </div>
            </form>
            <form method="POST" id="deleteJalurForm" class="d-none">
                @csrf @method('DELETE')
            </form>
        </div>
    </div>
</div>
@endsection

@push('scripts')
<script>
(function () {
    var modalEl = document.getElementById('editJalurModal');
    var formEl = document.getElementById('editJalurForm');
    var delForm = document.getElementById('deleteJalurForm');
    var btnDel = document.getElementById('btnDeleteJalurTrigger');

    function openEdit(d) {
        if (!modalEl || !window.bootstrap) return;
        formEl.action = d.update_url;
        delForm.action = d.delete_url;
        document.getElementById('ej_kode_badge').textContent = 'Kode Jalur ' + d.kode_jalur + ' • ' + d.pelanggan_count + ' Pelanggan';
        document.getElementById('ej_nama').value = d.nama_jalur || '';
        document.getElementById('ej_deskripsi').value = d.deskripsi || '';
        document.getElementById('ej_active').value = d.is_active ? '1' : '0';
        if ((d.pelanggan_count || 0) === 0) {
            btnDel.classList.remove('d-none');
        } else {
            btnDel.classList.add('d-none');
        }
        window.bootstrap.Modal.getOrCreateInstance(modalEl).show();
    }

    document.addEventListener('click', function (e) {
        var interactive = e.target.closest('a, button, input, select, textarea, form, [data-no-row-click]');
        if (interactive) return;
        var el = e.target.closest('[data-edit-jalur]');
        if (!el) return;
        try { openEdit(JSON.parse(el.dataset.editJalur)); } catch (_) {}
    });

    btnDel?.addEventListener('click', function () {
        if (confirm('Hapus jalur operasional ini secara permanen?')) {
            delForm.submit();
        }
    });
})();
</script>
@endpush
