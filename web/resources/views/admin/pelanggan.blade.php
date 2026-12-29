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
        <select name="jalur_id" class="form-select kp-select" style="width: auto; min-width: 150px;" onchange="this.form.submit()">
            <option value="">Semua Jalur</option>
            @foreach($jalurs as $j)
                <option value="{{ $j->id }}" @selected($jalurId == $j->id)>{{ $j->nama_jalur }} (Jalur {{ $j->kode_jalur }})</option>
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
        <div class="d-flex align-items-center gap-1.5 flex-wrap">
            <span class="small fw-semibold" style="color: var(--kp-text-muted);">Bergabung:</span>
            <input type="date" name="bergabung_dari" value="{{ $bergabungDari }}" class="form-control kp-input font-mono-tabular" style="width: auto;" title="Bergabung dari tanggal">
            <span class="small" style="color: var(--kp-text-muted);">s/d</span>
            <input type="date" name="bergabung_sampai" value="{{ $bergabungSampai }}" class="form-control kp-input font-mono-tabular" style="width: auto;" title="Bergabung sampai tanggal">
        </div>
        <button type="submit" class="btn btn-kp-outline">Filter</button>
        @if($search !== '' || $jalurId || $golonganId || $status || $bergabungDari !== '' || $bergabungSampai !== '')
            <a href="{{ route('admin.pelanggan.index') }}" class="btn btn-kp-outline">Reset</a>
        @endif
        <span class="kp-pill kp-pill-primary ms-auto py-1.5 px-3 font-mono-tabular">
            {{ number_format($pelanggan->total()) }} Pelanggan
        </span>
    </form>
</div>

{{-- Tabel Data Pelanggan (Klik Baris Langsung Buka Detail & Edit) --}}
<div class="kp-card overflow-hidden">
    <div class="px-4 py-2.5 border-bottom small" style="border-color: var(--kp-border) !important; color: var(--kp-text-muted);">
        <i class="fa-regular fa-hand-pointer me-1" style="color: var(--kp-primary);"></i>
        Klik baris pelanggan untuk membuka <strong>Laman Detail &amp; Riwayat Meter</strong>, atau klik tombol Edit untuk mengubah data langsung.
    </div>
    <div class="table-responsive">
        <table class="kp-table">
            <thead>
                <tr>
                    <th>ID Pelanggan</th>
                    <th>Nama Pelanggan</th>
                    <th>Alamat / RT-RW</th>
                    <th>Jalur</th>
                    <th>Golongan</th>
                    <th>Bergabung</th>
                    <th>Stan Akhir</th>
                    <th>Status</th>
                    <th class="text-end">Aksi</th>
                </tr>
            </thead>
            <tbody>
                @forelse($pelanggan as $p)
                    @php
                        $tglBergabung = $p->tanggal_bergabung ?? $p->created_at;
                        $pData = json_encode([
                            'id' => $p->id,
                            'nomor_id_pelanggan' => $p->nomor_id_pelanggan,
                            'nomor_meter' => $p->nomor_meter ?: ('WM-' . $p->nomor_id_pelanggan),
                            'nama_lengkap' => $p->nama_lengkap,
                            'alamat' => $p->alamat,
                            'nomor_telepon' => $p->nomor_telepon ?? '',
                            'jalur_label' => 'Jalur ' . ($p->jalur?->kode_jalur ?? '-') . ' — ' . ($p->jalur?->nama_jalur ?? ''),
                            'golongan_id' => $p->golongan_id,
                            'stan_awal' => (int) $p->stan_awal,
                            'stan_akhir' => $p->latestReading ? (int) $p->latestReading->stan_kini : (int) $p->stan_awal,
                            'status' => $p->status,
                            'tanggal_bergabung' => $tglBergabung?->format('Y-m-d') ?? now()->toDateString(),
                            'has_history' => ((int) ($p->pembacaan_meter_count ?? 0) + (int) ($p->tagihan_count ?? 0)) > 0,
                            'update_url' => route('admin.pelanggan.update', $p),
                            'delete_url' => route('admin.pelanggan.destroy', $p),
                        ]);
                    @endphp
                    <tr class="kp-row-clickable" data-href="{{ route('admin.pelanggan.show', $p) }}" data-edit-customer="{{ $pData }}" data-customer-id="{{ $p->id }}">
                        <td class="font-mono-tabular fw-bold" style="color: var(--kp-primary);">{{ $p->nomor_id_pelanggan }}</td>
                        <td class="fw-semibold">{{ $p->nama_lengkap }}</td>
                        <td style="color: var(--kp-text-secondary);">{{ $p->alamat }}</td>
                        <td>{{ $p->jalur?->nama_jalur ?? ('Jalur ' . ($p->jalur?->kode_jalur ?? '-')) }}</td>
                        <td>{{ $p->golongan?->nama_golongan }}</td>
                        <td class="font-mono-tabular text-nowrap" style="color: var(--kp-text-secondary); font-size: 0.8rem;">{{ $tglBergabung?->format('d M Y') ?? '-' }}</td>
                        <td class="font-mono-tabular">{{ $p->latestReading ? $p->latestReading->stan_kini : $p->stan_awal }} m³</td>
                        <td>
                            <span class="kp-pill {{ $p->status === 'aktif' ? 'kp-pill-success' : 'kp-pill-neutral' }}">
                                {{ ucfirst($p->status) }}
                            </span>
                        </td>
                        <td class="text-end text-nowrap" data-no-row-click>
                            <button type="button" class="btn btn-kp-outline btn-sm py-1 px-2 me-1" data-edit-customer="{{ $pData }}" title="Edit Pelanggan">
                                <i class="fa-regular fa-pen-to-square"></i>
                            </button>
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
                    <tr><td colspan="9" class="text-center py-4" style="color: var(--kp-text-muted);">Tidak ada data pelanggan cocok.</td></tr>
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
                    <div class="row g-2 mb-3">
                        <div class="col-6">
                            <label class="form-label small fw-semibold">ID Pelanggan (Otomatis)</label>
                            <div class="input-group">
                                <span class="input-group-text kp-input border-end-0"><i class="fa-solid fa-lock small" style="color: var(--kp-text-muted);"></i></span>
                                <input type="text" id="previewNomorId" class="form-control kp-input font-mono-tabular fw-bold border-start-0" value="—" readonly>
                            </div>
                        </div>
                        <div class="col-6">
                            <label class="form-label small fw-semibold">Nomor Meter Air</label>
                            <input type="text" name="nomor_meter" id="previewNomorMeter" class="form-control kp-input font-mono-tabular" placeholder="WM-010154">
                        </div>
                    </div>
                    <div class="row g-2 mb-3">
                        <div class="col-6">
                            <label class="form-label small fw-semibold">Nama Lengkap</label>
                            <input type="text" name="nama_lengkap" class="form-control kp-input" required>
                        </div>
                        <div class="col-6">
                            <label class="form-label small fw-semibold">No. Telepon (Privat)</label>
                            <input type="text" name="nomor_telepon" class="form-control kp-input" placeholder="08xxxxxxxxxx">
                        </div>
                    </div>
                    <div class="mb-3">
                        <label class="form-label small fw-semibold">Alamat Lengkap (Blok / RT / RW)</label>
                        <textarea name="alamat" rows="2" class="form-control kp-input" required></textarea>
                    </div>
                    <div class="row g-2 mb-3">
                        <div class="col-6">
                            <label class="form-label small fw-semibold">Jalur Penugasan Cater</label>
                            <select name="jalur_id" id="modalJalurSelect" class="form-select kp-select" required>
                                @foreach($jalurs as $j)
                                    <option value="{{ $j->id }}">Jalur {{ $j->kode_jalur }} — {{ $j->nama_jalur }}</option>
                                @endforeach
                            </select>
                        </div>
                        <div class="col-6">
                            <label class="form-label small fw-semibold">Golongan Tarif</label>
                            <select name="golongan_id" class="form-select kp-select" required>
                                @foreach($golongans as $g)
                                    <option value="{{ $g->id }}">{{ $g->nama_golongan }}</option>
                                @endforeach
                            </select>
                        </div>
                    </div>
                    <div class="row g-2 align-items-center mb-3">
                        <div class="col-6">
                            <label class="form-label small fw-semibold">Stan Awal (m³)</label>
                            <input type="number" name="stan_awal" min="0" value="0" class="form-control kp-input font-mono-tabular">
                        </div>
                        <div class="col-6">
                            <label class="form-label small fw-semibold">Tanggal Bergabung</label>
                            <input type="date" name="tanggal_bergabung" value="{{ now()->toDateString() }}" class="form-control kp-input font-mono-tabular">
                        </div>
                    </div>
                    <div class="form-check form-switch">
                        <input class="form-check-input" type="checkbox" role="switch" id="addCustStatusSwitch" checked onchange="document.getElementById('addCustStatusVal').value = this.checked ? 'aktif' : 'nonaktif';">
                        <label class="form-check-label small fw-semibold" for="addCustStatusSwitch">Status Sambungan Aktif</label>
                    </div>
                    <input type="hidden" name="status" id="addCustStatusVal" value="aktif">
                </div>
                <div class="modal-footer border-0">
                    <button type="button" class="btn btn-kp-outline" data-bs-dismiss="modal">Batal</button>
                    <button type="submit" class="btn btn-kp-primary">Simpan Pelanggan</button>
                </div>
            </form>
        </div>
    </div>
</div>

{{-- Modal Detail & Edit Pelanggan + Hapus Aman --}}
<div class="modal fade" id="editCustomerModal" tabindex="-1" aria-hidden="true">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content p-3">
            <form method="POST" id="editCustomerForm">
                @csrf @method('PUT')
                <div class="modal-header border-0 pb-2">
                    <div>
                        <h5 class="modal-title fw-bold mb-0">Detail &amp; Edit Pelanggan</h5>
                        <div class="small font-mono-tabular" style="color: var(--kp-primary);" id="editCustIdBadge">—</div>
                    </div>
                    <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Tutup"></button>
                </div>
                <div class="modal-body pt-1">
                    <div class="kp-sub-box mb-3 d-flex justify-content-between align-items-center small">
                        <span id="editCustJalurLabel" class="fw-semibold">—</span>
                        <span class="font-mono-tabular" style="color: var(--kp-text-muted);">Stan Terakhir: <strong id="editCustStanAkhir">0 m³</strong></span>
                    </div>
                    <div class="row g-2 mb-3">
                        <div class="col-7">
                            <label class="form-label small fw-semibold" for="ec_nama">Nama Lengkap</label>
                            <input type="text" id="ec_nama" name="nama_lengkap" class="form-control kp-input" required>
                        </div>
                        <div class="col-5">
                            <label class="form-label small fw-semibold" for="ec_meter">Nomor Meter Air</label>
                            <input type="text" id="ec_meter" name="nomor_meter" class="form-control kp-input font-mono-tabular" placeholder="WM-010001">
                        </div>
                    </div>
                    <div class="mb-3">
                        <label class="form-label small fw-semibold" for="ec_alamat">Alamat Lengkap / RT-RW</label>
                        <textarea id="ec_alamat" name="alamat" rows="2" class="form-control kp-input" required></textarea>
                    </div>
                    <div class="row g-2 mb-3">
                        <div class="col-6">
                            <label class="form-label small fw-semibold" for="ec_golongan">Golongan</label>
                            <select id="ec_golongan" name="golongan_id" class="form-select kp-select" required>
                                @foreach($golongans as $g)
                                    <option value="{{ $g->id }}">{{ $g->nama_golongan }}</option>
                                @endforeach
                            </select>
                        </div>
                        <div class="col-6">
                            <label class="form-label small fw-semibold" for="ec_status">Status</label>
                            <select id="ec_status" name="status" class="form-select kp-select" required>
                                <option value="aktif">Aktif</option>
                                <option value="nonaktif">Nonaktif</option>
                            </select>
                        </div>
                    </div>
                    <div class="row g-2 mb-3">
                        <div class="col-7">
                            <label class="form-label small fw-semibold" for="ec_telp">No. Telepon (Privat)</label>
                            <input type="text" id="ec_telp" name="nomor_telepon" class="form-control kp-input" placeholder="08xxxxxxxxxx">
                        </div>
                        <div class="col-5">
                            <label class="form-label small fw-semibold" for="ec_stan_awal">Stan Awal (m³)</label>
                            <input type="number" id="ec_stan_awal" name="stan_awal" min="0" class="form-control kp-input font-mono-tabular">
                        </div>
                    </div>
                    <div>
                        <label class="form-label small fw-semibold" for="ec_bergabung">Tanggal Bergabung</label>
                        <input type="date" id="ec_bergabung" name="tanggal_bergabung" class="form-control kp-input font-mono-tabular">
                    </div>
                    <div id="editCustHistoryHint" class="small mt-2 d-none" style="color: var(--kp-text-muted);">
                        <i class="fa-solid fa-lock me-1"></i>Pelanggan sudah memiliki riwayat pembacaan/tagihan sehingga stan awal &amp; hapus permanen dikunci (gunakan status Nonaktif).
                    </div>
                </div>
                <div class="modal-footer border-0 d-flex justify-content-between">
                    <button type="button" id="btnDeleteCustomerTrigger" class="btn btn-kp-danger-soft d-none">
                        <i class="fa-regular fa-trash-can me-1"></i>Hapus
                    </button>
                    <div class="ms-auto d-flex gap-2">
                        <button type="button" class="btn btn-kp-outline" data-bs-dismiss="modal">Batal</button>
                        <button type="submit" class="btn btn-kp-primary">Simpan Perubahan</button>
                    </div>
                </div>
            </form>
            <form method="POST" id="deleteCustomerForm" class="d-none">
                @csrf @method('DELETE')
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
    var meterOut = document.getElementById('previewNomorMeter');
    function loadNext() {
        if (!sel || !out || !sel.value) return;
        fetch('{{ route("panel.pelanggan.next-number") }}?jalur_id=' + encodeURIComponent(sel.value), { headers: { 'Accept': 'application/json' } })
            .then(function (r) { return r.json(); })
            .then(function (res) {
                if (res.data) {
                    out.value = res.data.nomor_id_pelanggan + ' (Otomatis)';
                    if (meterOut && !meterOut.dataset.touched) {
                        meterOut.value = 'WM-' + res.data.nomor_id_pelanggan;
                    }
                }
            });
    }
    if (meterOut) {
        meterOut.addEventListener('input', function () { meterOut.dataset.touched = '1'; });
    }
    if (sel) {
        sel.addEventListener('change', loadNext);
        loadNext();
    }

    var editModalEl = document.getElementById('editCustomerModal');
    var editForm = document.getElementById('editCustomerForm');
    var delForm = document.getElementById('deleteCustomerForm');
    var btnDel = document.getElementById('btnDeleteCustomerTrigger');
    var hintEl = document.getElementById('editCustHistoryHint');
    var stanAwalEl = document.getElementById('ec_stan_awal');

    function openEditCustomer(d) {
        if (!editModalEl || !window.bootstrap) return;
        editForm.action = d.update_url;
        delForm.action = d.delete_url;
        document.getElementById('editCustIdBadge').textContent = 'ID ' + d.nomor_id_pelanggan;
        document.getElementById('editCustJalurLabel').textContent = d.jalur_label || '-';
        document.getElementById('editCustStanAkhir').textContent = (d.stan_akhir ?? 0) + ' m³';
        document.getElementById('ec_nama').value = d.nama_lengkap || '';
        document.getElementById('ec_meter').value = d.nomor_meter || '';
        document.getElementById('ec_alamat').value = d.alamat || '';
        document.getElementById('ec_golongan').value = d.golongan_id;
        document.getElementById('ec_status').value = d.status || 'aktif';
        document.getElementById('ec_telp').value = d.nomor_telepon || '';
        document.getElementById('ec_bergabung').value = d.tanggal_bergabung || '';
        stanAwalEl.value = d.stan_awal ?? 0;

        if (d.has_history) {
            stanAwalEl.readOnly = true;
            btnDel.classList.add('d-none');
            hintEl.classList.remove('d-none');
        } else {
            stanAwalEl.readOnly = false;
            btnDel.classList.remove('d-none');
            hintEl.classList.add('d-none');
        }

        window.bootstrap.Modal.getOrCreateInstance(editModalEl).show();
    }

    document.addEventListener('click', function (e) {
        var btnTrigger = e.target.closest('button[data-edit-customer]');
        if (btnTrigger) {
            try { openEditCustomer(JSON.parse(btnTrigger.dataset.editCustomer)); } catch (_) {}
            return;
        }
    });

    btnDel?.addEventListener('click', function () {
        if (confirm('Hapus pelanggan ini secara permanen? Tindakan ini tidak dapat dibatalkan.')) {
            delForm.submit();
        }
    });

    // Auto-buka modal jika dibuka lewat klik baris di Dashboard (?open={id})
    var params = new URLSearchParams(window.location.search);
    var openId = params.get('open');
    if (openId) {
        var matchRow = document.querySelector('tr[data-customer-id="' + openId + '"]');
        if (matchRow && matchRow.dataset.editCustomer) {
            try { openEditCustomer(JSON.parse(matchRow.dataset.editCustomer)); } catch (_) {}
        }
    }
})();
</script>
@endpush
