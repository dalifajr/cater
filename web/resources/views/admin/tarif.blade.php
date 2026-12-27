@extends('admin.layout')

@section('title', 'Golongan & Versi Tarif')
@section('breadcrumb', 'Golongan & Tarif')
@section('page_heading', 'Golongan & Versi Tarif')

@section('content')
<div class="d-flex flex-wrap justify-content-between align-items-end gap-2 mb-4">
    <div>
        <h2 class="h4 fw-bold mb-1">Selamat Datang, {{ auth()->user()->name }}</h2>
        <p class="small mb-0" style="color: var(--kp-text-muted);">
            Kelola kategori golongan pelanggan, tarif per meter kubik, biaya tetap (abodemen Rp 5.000), serta pengajuan pembaruan versi tarif. Klik baris untuk mengajukan pembaruan.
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
                <div class="small" style="color: var(--kp-text-muted);">Klik baris golongan untuk langsung mengajukan usulan pembaruan tarif golongan tersebut</div>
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
                            @php
                                $aktif = $g->versiTarif->firstWhere('status', 'aktif');
                                $gData = json_encode([
                                    'golongan_id' => $g->id,
                                    'tarif_per_m3' => (int) ($aktif?->tarif_per_m3 ?? 2500),
                                    'biaya_abodemen' => (int) ($aktif?->biaya_abodemen ?? 5000),
                                    'biaya_admin' => (int) ($aktif?->biaya_admin ?? 0),
                                    'subsidi' => (int) ($aktif?->subsidi ?? 0),
                                ]);
                            @endphp
                            <tr class="kp-row-clickable" data-propose-golongan="{{ $gData }}">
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
                <p class="small mb-3" style="color: var(--kp-text-muted);">Klik kartu usulan yang masih menunggu untuk mengedit atau membatalkan</p>

                <div class="d-flex flex-column gap-2.5 mb-3">
                    @foreach($golongans->flatMap->versiTarif->sortByDesc('id')->take(6) as $v)
                        @php
                            $golObj = $golongans->firstWhere('id', $v->golongan_id);
                            $vData = json_encode([
                                'id' => $v->id,
                                'nomor_versi' => $v->nomor_versi,
                                'golongan_nama' => ($golObj?->nama_golongan ?? '-') . ' (' . ($golObj?->kode_golongan ?? '-') . ')',
                                'tarif_per_m3' => (int) $v->tarif_per_m3,
                                'biaya_abodemen' => (int) $v->biaya_abodemen,
                                'biaya_admin' => (int) $v->biaya_admin,
                                'subsidi' => (int) $v->subsidi,
                                'berlaku_mulai' => $v->berlaku_mulai?->toDateString() ?? '',
                                'status' => $v->status,
                                'catatan_persetujuan' => $v->catatan_persetujuan ?? '',
                                'update_url' => route('admin.tarif.update', $v),
                                'delete_url' => route('admin.tarif.destroy', $v),
                            ]);
                        @endphp
                        <div class="kp-sub-box kp-card-clickable" data-detail-tarif="{{ $vData }}">
                            <div class="d-flex justify-content-between align-items-center mb-1">
                                <span class="fw-bold small font-mono-tabular">Versi v{{ $v->nomor_versi }} &middot; {{ $golObj?->kode_golongan }}</span>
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
                    <div class="row g-2 mb-3">
                        <div class="col-6">
                            <label class="form-label small fw-semibold" for="pt_golongan">Golongan Pelanggan</label>
                            <select id="pt_golongan" name="golongan_id" class="form-select kp-select" required>
                                @foreach($golongans as $g)
                                    @php $aktG = $g->versiTarif->firstWhere('status', 'aktif'); @endphp
                                    <option value="{{ $g->id }}" data-current-tarif="{{ (int) ($aktG?->tarif_per_m3 ?? 0) }}" data-current-abodemen="{{ (int) ($aktG?->biaya_abodemen ?? 5000) }}">
                                        {{ $g->nama_golongan }} ({{ $g->kode_golongan }})
                                    </option>
                                @endforeach
                            </select>
                        </div>
                        <div class="col-6">
                            <label class="form-label small fw-semibold">Tanggal Mulai Berlaku</label>
                            <input type="date" name="berlaku_mulai" value="{{ now()->addMonth()->startOfMonth()->toDateString() }}" class="form-control kp-input" required>
                        </div>
                    </div>
                    <div class="row g-2 mb-3">
                        <div class="col-6">
                            <label class="form-label small fw-semibold" for="pt_tarif">Tarif Baru per m³ (Rp)</label>
                            <input type="number" id="pt_tarif" name="tarif_per_m3" min="0" value="2500" class="form-control kp-input font-mono-tabular" required>
                            <div class="small mt-1 font-mono-tabular" style="color: var(--kp-text-muted);" id="ptCurrentTarifHint">Tarif saat ini: Rp 2.500/m³</div>
                        </div>
                        <div class="col-6">
                            <label class="form-label small fw-semibold" for="pt_abodemen">Biaya Tetap / Abodemen (Rp)</label>
                            <input type="number" id="pt_abodemen" name="biaya_abodemen" min="0" value="5000" class="form-control kp-input font-mono-tabular" required>
                            <div class="small mt-1 font-mono-tabular" style="color: var(--kp-text-muted);" id="ptCurrentAbodemenHint">Saat ini: Rp 5.000</div>
                        </div>
                    </div>
                    <div class="row g-2 mb-3">
                        <div class="col-6">
                            <label class="form-label small fw-semibold" for="pt_admin">Biaya Admin (Rp)</label>
                            <input type="number" id="pt_admin" name="biaya_admin" min="0" value="0" class="form-control kp-input font-mono-tabular">
                        </div>
                        <div class="col-6">
                            <label class="form-label small fw-semibold" for="pt_subsidi">Subsidi (Rp)</label>
                            <input type="number" id="pt_subsidi" name="subsidi" min="0" value="0" class="form-control kp-input font-mono-tabular">
                        </div>
                    </div>
                    <div class="mb-3">
                        <label class="form-label small fw-semibold">Alasan Pengajuan Perubahan Tarif</label>
                        <textarea name="catatan_persetujuan" rows="2" class="form-control kp-input" placeholder="Penyesuaian biaya operasional pompa sesuai hasil musyawarah pengurus..." required></textarea>
                    </div>
                    <div class="kp-banner-warning py-2 px-3 small">
                        <i class="fa-solid fa-circle-info me-1"></i>
                        Riwayat tagihan periode lama tidak akan berubah dan seluruh persetujuan tercatat pada jejak audit.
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

{{-- Modal Detail / Edit Usulan Versi Tarif --}}
<div class="modal fade" id="detailTarifModal" tabindex="-1" aria-hidden="true">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content p-3">
            <form method="POST" id="editTarifForm">
                @csrf @method('PUT')
                <div class="modal-header border-0 pb-2">
                    <div>
                        <h5 class="modal-title fw-bold mb-0" id="dt_title">Detail Versi Tarif</h5>
                        <div class="small" style="color: var(--kp-text-muted);" id="dt_subtitle">—</div>
                    </div>
                    <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
                </div>
                <div class="modal-body pt-1">
                    <div class="row g-2 mb-3">
                        <div class="col-6">
                            <label class="form-label small fw-semibold" for="dt_tarif">Tarif per m³ (Rp)</label>
                            <input type="number" id="dt_tarif" name="tarif_per_m3" min="0" class="form-control kp-input font-mono-tabular" required>
                        </div>
                        <div class="col-6">
                            <label class="form-label small fw-semibold" for="dt_abodemen">Biaya Abodemen (Rp)</label>
                            <input type="number" id="dt_abodemen" name="biaya_abodemen" min="0" class="form-control kp-input font-mono-tabular" required>
                        </div>
                    </div>
                    <div class="row g-2 mb-3">
                        <div class="col-6">
                            <label class="form-label small fw-semibold" for="dt_admin">Biaya Admin (Rp)</label>
                            <input type="number" id="dt_admin" name="biaya_admin" min="0" class="form-control kp-input font-mono-tabular">
                        </div>
                        <div class="col-6">
                            <label class="form-label small fw-semibold" for="dt_subsidi">Subsidi (Rp)</label>
                            <input type="number" id="dt_subsidi" name="subsidi" min="0" class="form-control kp-input font-mono-tabular">
                        </div>
                    </div>
                    <div class="mb-3">
                        <label class="form-label small fw-semibold" for="dt_berlaku">Berlaku Mulai</label>
                        <input type="date" id="dt_berlaku" name="berlaku_mulai" class="form-control kp-input" required>
                    </div>
                    <div>
                        <label class="form-label small fw-semibold" for="dt_catatan">Catatan</label>
                        <textarea id="dt_catatan" name="catatan_persetujuan" rows="2" class="form-control kp-input"></textarea>
                    </div>
                    <div id="dt_readonly_hint" class="small mt-2 d-none" style="color: var(--kp-text-muted);">
                        <i class="fa-solid fa-lock me-1"></i>Versi tarif ini sudah diputuskan sehingga bersifat hanya-baca demi integritas audit.
                    </div>
                </div>
                <div class="modal-footer border-0 d-flex justify-content-between">
                    <button type="button" id="btnDeleteTarifTrigger" class="btn btn-kp-danger-soft d-none">
                        <i class="fa-regular fa-trash-can me-1"></i>Batalkan Usulan
                    </button>
                    <div class="ms-auto d-flex gap-2">
                        <button type="button" class="btn btn-kp-outline" data-bs-dismiss="modal">Tutup</button>
                        <button type="submit" id="btnSaveTarifTrigger" class="btn btn-kp-primary d-none">Simpan Usulan</button>
                    </div>
                </div>
            </form>
            <form method="POST" id="deleteTarifForm" class="d-none">
                @csrf @method('DELETE')
            </form>
        </div>
    </div>
</div>
@endsection

@push('scripts')
<script>
(function () {
    var proposeModalEl = document.getElementById('proposeTarifModal');
    var detailModalEl = document.getElementById('detailTarifModal');
    var editForm = document.getElementById('editTarifForm');
    var delForm = document.getElementById('deleteTarifForm');
    var btnSave = document.getElementById('btnSaveTarifTrigger');
    var btnDel = document.getElementById('btnDeleteTarifTrigger');
    var hint = document.getElementById('dt_readonly_hint');

    var ptGolSel = document.getElementById('pt_golongan');
    function syncTarifHint() {
        if (!ptGolSel) return;
        var opt = ptGolSel.options[ptGolSel.selectedIndex];
        if (!opt) return;
        var curT = Number(opt.dataset.currentTarif || 0).toLocaleString('id-ID');
        var curA = Number(opt.dataset.currentAbodemen || 5000).toLocaleString('id-ID');
        var h1 = document.getElementById('ptCurrentTarifHint');
        var h2 = document.getElementById('ptCurrentAbodemenHint');
        if (h1) h1.textContent = 'Tarif saat ini: Rp ' + curT + '/m³';
        if (h2) h2.textContent = 'Saat ini: Rp ' + curA;
    }
    ptGolSel?.addEventListener('change', syncTarifHint);
    syncTarifHint();

    document.addEventListener('click', function (e) {
        var row = e.target.closest('tr[data-propose-golongan]');
        if (row && proposeModalEl && window.bootstrap) {
            try {
                var g = JSON.parse(row.dataset.proposeGolongan);
                document.getElementById('pt_golongan').value = g.golongan_id;
                document.getElementById('pt_tarif').value = g.tarif_per_m3;
                document.getElementById('pt_abodemen').value = g.biaya_abodemen;
                document.getElementById('pt_admin').value = g.biaya_admin;
                document.getElementById('pt_subsidi').value = g.subsidi;
                syncTarifHint();
                window.bootstrap.Modal.getOrCreateInstance(proposeModalEl).show();
            } catch (_) {}
            return;
        }

        var card = e.target.closest('[data-detail-tarif]');
        if (card && detailModalEl && window.bootstrap) {
            try {
                var v = JSON.parse(card.dataset.detailTarif);
                var editable = v.status === 'menunggu_persetujuan';
                editForm.action = v.update_url;
                delForm.action = v.delete_url;
                document.getElementById('dt_title').textContent = 'Versi Tarif v' + v.nomor_versi;
                document.getElementById('dt_subtitle').textContent = v.golongan_nama + ' • Status: ' + v.status.replace(/_/g, ' ');
                ['dt_tarif', 'dt_abodemen', 'dt_admin', 'dt_subsidi', 'dt_berlaku', 'dt_catatan'].forEach(function (id) {
                    var el = document.getElementById(id);
                    el.readOnly = !editable;
                });
                document.getElementById('dt_tarif').value = v.tarif_per_m3;
                document.getElementById('dt_abodemen').value = v.biaya_abodemen;
                document.getElementById('dt_admin').value = v.biaya_admin;
                document.getElementById('dt_subsidi').value = v.subsidi;
                document.getElementById('dt_berlaku').value = v.berlaku_mulai;
                document.getElementById('dt_catatan').value = v.catatan_persetujuan;

                btnSave.classList.toggle('d-none', !editable);
                btnDel.classList.toggle('d-none', !editable);
                hint.classList.toggle('d-none', editable);
                window.bootstrap.Modal.getOrCreateInstance(detailModalEl).show();
            } catch (_) {}
        }
    });

    btnDel?.addEventListener('click', function () {
        if (confirm('Batalkan dan hapus usulan versi tarif ini?')) {
            delForm.submit();
        }
    });
})();
</script>
@endpush
