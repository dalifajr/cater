@extends('admin.layout')

@section('title', 'Periode Pencatatan Meter')
@section('breadcrumb', 'Periode Catat Meter')
@section('page_heading', 'Pengaturan Periode Pencatatan')

@section('page_cta')
    <button type="button" class="btn btn-kp-primary btn-sm" id="btnNewPeriode">
        <i class="fa-solid fa-plus me-1"></i>Buka Periode Baru
    </button>
@endsection

@section('content')
{{-- Kartu Status Periode Aktif --}}
<div class="kp-card p-4 mb-4">
    <div class="d-flex flex-column flex-md-row justify-content-between align-items-start align-items-md-center gap-3">
        <div>
            <div class="small fw-semibold mb-1" style="color: var(--kp-text-muted);">PERIODE PENCATATAN AKTIF SAAT INI</div>
            <div class="d-flex align-items-center gap-2 flex-wrap">
                <h2 class="h3 fw-bold font-mono-tabular mb-0">{{ $activePeriod->periode }}</h2>
                <span class="kp-pill {{ $activePeriod->isOpen() ? 'kp-pill-success' : 'kp-pill-danger' }}">
                    <i class="fa-solid {{ $activePeriod->isOpen() ? 'fa-lock-open' : 'fa-lock' }}"></i>
                    {{ $activePeriod->isOpen() ? 'DIBUKA UNTUK CATER' : 'DITUTUP / TERKUNCI' }}
                </span>
            </div>
            <div class="small mt-2" style="color: var(--kp-text-secondary);">
                Jadwal:
                <strong class="font-mono-tabular">
                    {{ $activePeriod->tanggal_mulai?->format('d/m/Y') ?? '-' }} s.d. {{ $activePeriod->tanggal_selesai?->format('d/m/Y') ?? '-' }}
                </strong>
                &middot; Jatuh Tempo: <strong>Tgl {{ $activePeriod->jatuh_tempo_hari }}</strong>
                @if($activePeriod->catatan)
                    &middot; {{ $activePeriod->catatan }}
                @endif
            </div>
        </div>
        <div class="d-flex align-items-center gap-2 flex-wrap">
            <button type="button"
                    class="btn btn-kp-outline px-3 py-2"
                    data-edit-periode="{{ json_encode([
                        'id' => $activePeriod->id,
                        'periode' => $activePeriod->periode,
                        'tanggal_mulai' => $activePeriod->tanggal_mulai?->toDateString() ?? '',
                        'tanggal_selesai' => $activePeriod->tanggal_selesai?->toDateString() ?? '',
                        'jatuh_tempo_hari' => $activePeriod->jatuh_tempo_hari,
                        'status' => $activePeriod->status,
                        'catatan' => $activePeriod->catatan ?? '',
                        'is_aktif' => true,
                        'can_delete' => false,
                    ]) }}">
                <i class="fa-regular fa-pen-to-square me-1"></i>Ubah Jadwal
            </button>
            <form method="POST" action="{{ route('admin.periode.toggle', $activePeriod) }}" class="m-0">
                @csrf
                <button type="submit" class="btn {{ $activePeriod->isOpen() ? 'btn-outline-danger' : 'btn-kp-primary' }} px-3 py-2 fw-semibold" style="border-radius: 9px;">
                    <i class="fa-solid {{ $activePeriod->isOpen() ? 'fa-lock' : 'fa-lock-open' }} me-1"></i>
                    {{ $activePeriod->isOpen() ? 'Tutup Pencatatan' : 'Buka Pencatatan' }}
                </button>
            </form>
        </div>
    </div>
</div>

{{-- Tabel Full-Width Daftar & Riwayat Periode (Klik Baris untuk Edit) --}}
<div class="kp-card overflow-hidden">
    <div class="px-4 py-3 d-flex justify-content-between align-items-center flex-wrap gap-2">
        <div>
            <h3 class="h6 fw-bold mb-0">Daftar &amp; Riwayat Periode</h3>
            <div class="small" style="color: var(--kp-text-muted);">Cater dapat memilih semua periode yang berstatus <strong>DIBUKA</strong>. Klik baris untuk mengubah pengaturan periode.</div>
        </div>
        <span class="kp-pill kp-pill-primary font-mono-tabular">{{ $periodes->count() }} Periode</span>
    </div>
    <div class="table-responsive">
        <table class="kp-table">
            <thead>
                <tr>
                    <th>Periode</th>
                    <th>Jadwal Pencatatan</th>
                    <th>Jatuh Tempo</th>
                    <th>Tercatat</th>
                    <th>Status</th>
                    <th class="text-end">Aksi Cepat</th>
                </tr>
            </thead>
            <tbody>
                @foreach($periodes as $p)
                    @php
                        $pJson = json_encode([
                            'id' => $p->id,
                            'periode' => $p->periode,
                            'tanggal_mulai' => $p->tanggal_mulai?->toDateString() ?? '',
                            'tanggal_selesai' => $p->tanggal_selesai?->toDateString() ?? '',
                            'jatuh_tempo_hari' => $p->jatuh_tempo_hari,
                            'status' => $p->status,
                            'catatan' => $p->catatan ?? '',
                            'is_aktif' => (bool) $p->is_aktif,
                            'can_delete' => !$p->is_aktif && (int) $p->recorded_count === 0,
                            'delete_url' => route('admin.periode.destroy', $p),
                        ]);
                    @endphp
                    <tr class="kp-row-clickable" data-edit-periode="{{ $pJson }}">
                        <td>
                            <span class="font-mono-tabular fw-bold">{{ $p->periode }}</span>
                            @if($p->is_aktif)
                                <span class="kp-pill kp-pill-primary ms-1">Aktif</span>
                            @endif
                        </td>
                        <td class="small font-mono-tabular" style="color: var(--kp-text-muted);">
                            {{ $p->tanggal_mulai?->format('d/m/Y') ?? '-' }} s.d. {{ $p->tanggal_selesai?->format('d/m/Y') ?? '-' }}
                        </td>
                        <td class="small font-mono-tabular">Tgl {{ $p->jatuh_tempo_hari }}</td>
                        <td class="font-mono-tabular fw-semibold">{{ number_format($p->recorded_count) }} / {{ number_format($totalPelangganAktif) }}</td>
                        <td>
                            <span class="kp-pill {{ $p->isOpen() ? 'kp-pill-success' : 'kp-pill-danger' }}">
                                {{ strtoupper($p->status) }}
                            </span>
                        </td>
                        <td class="text-end text-nowrap" data-no-row-click>
                            @unless($p->is_aktif)
                                <form method="POST" action="{{ route('admin.periode.activate', $p) }}" class="d-inline">
                                    @csrf
                                    <button type="submit" class="btn btn-kp-primary btn-sm py-1 px-2.5">Aktifkan</button>
                                </form>
                            @endunless
                            <form method="POST" action="{{ route('admin.periode.toggle', $p) }}" class="d-inline">
                                @csrf
                                <button type="submit" class="btn btn-kp-outline btn-sm py-1 px-2" title="{{ $p->isOpen() ? 'Tutup' : 'Buka' }}">
                                    <i class="fa-solid {{ $p->isOpen() ? 'fa-lock' : 'fa-lock-open' }}"></i>
                                </button>
                            </form>
                        </td>
                    </tr>
                @endforeach
            </tbody>
        </table>
    </div>
</div>

{{-- Modal Buka / Ubah Periode Pencatatan --}}
<div class="modal fade" id="periodeModal" tabindex="-1" aria-hidden="true">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content p-3">
            <form method="POST" action="{{ route('admin.periode.store') }}">
                @csrf
                <div class="modal-header border-0 pb-2">
                    <h5 class="modal-title fw-bold" id="periodeModalTitle">Buka / Ubah Periode Pencatatan</h5>
                    <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Tutup"></button>
                </div>
                <div class="modal-body pt-1">
                    <p class="small mb-3" style="color: var(--kp-text-muted);">
                        Cater dapat memilih semua periode yang berstatus <strong>DIBUKA</strong> (termasuk 1 bulan depan/belakang).
                    </p>
                    <div class="mb-3">
                        <label class="form-label small fw-semibold" for="m_periode">Periode Bulan (YYYY-MM)</label>
                        <input type="month" id="m_periode" name="periode" value="{{ now()->format('Y-m') }}" class="form-control kp-input font-mono-tabular" required>
                    </div>
                    <div class="row g-2 mb-3">
                        <div class="col-6">
                            <label class="form-label small fw-semibold" for="m_tanggal_mulai">Tanggal Mulai</label>
                            <input type="date" id="m_tanggal_mulai" name="tanggal_mulai" class="form-control kp-input">
                        </div>
                        <div class="col-6">
                            <label class="form-label small fw-semibold" for="m_tanggal_selesai">Tanggal Selesai</label>
                            <input type="date" id="m_tanggal_selesai" name="tanggal_selesai" class="form-control kp-input">
                        </div>
                    </div>
                    <div class="row g-2 mb-3">
                        <div class="col-6">
                            <label class="form-label small fw-semibold" for="m_jatuh_tempo_hari">Jatuh Tempo (Tgl)</label>
                            <input type="number" id="m_jatuh_tempo_hari" name="jatuh_tempo_hari" min="1" max="31" value="25" class="form-control kp-input font-mono-tabular" required>
                        </div>
                        <div class="col-6">
                            <label class="form-label small fw-semibold" for="m_status">Status</label>
                            <select id="m_status" name="status" class="form-select kp-select" required>
                                <option value="dibuka">Dibuka</option>
                                <option value="ditutup">Ditutup</option>
                            </select>
                        </div>
                    </div>
                    <div class="mb-3">
                        <label class="form-label small fw-semibold" for="m_catatan">Catatan untuk Petugas Cater</label>
                        <textarea id="m_catatan" name="catatan" rows="2" class="form-control kp-input" placeholder="Catatan opsional untuk petugas..."></textarea>
                    </div>
                    <div class="form-check">
                        <input class="form-check-input" type="checkbox" name="jadikan_aktif" value="1" id="m_jadikan_aktif" checked>
                        <label class="form-check-label small" for="m_jadikan_aktif">Jadikan Periode Aktif default</label>
                    </div>
                </div>
                <div class="modal-footer border-0 d-flex justify-content-between">
                    <button type="button" id="btnDeletePeriodeTrigger" class="btn btn-kp-danger-soft d-none">
                        <i class="fa-regular fa-trash-can me-1"></i>Hapus
                    </button>
                    <div class="ms-auto d-flex gap-2">
                        <button type="button" class="btn btn-kp-outline" data-bs-dismiss="modal">Batal</button>
                        <button type="submit" class="btn btn-kp-primary">Simpan Periode</button>
                    </div>
                </div>
            </form>
            <form method="POST" id="deletePeriodeForm" class="d-none">
                @csrf @method('DELETE')
            </form>
        </div>
    </div>
</div>
@endsection

@push('scripts')
<script>
(function () {
    var modalEl = document.getElementById('periodeModal');
    var titleEl = document.getElementById('periodeModalTitle');
    var fPeriode = document.getElementById('m_periode');
    var fMulai = document.getElementById('m_tanggal_mulai');
    var fSelesai = document.getElementById('m_tanggal_selesai');
    var fTempo = document.getElementById('m_jatuh_tempo_hari');
    var fStatus = document.getElementById('m_status');
    var fCatatan = document.getElementById('m_catatan');
    var fAktif = document.getElementById('m_jadikan_aktif');
    var btnDel = document.getElementById('btnDeletePeriodeTrigger');
    var formDel = document.getElementById('deletePeriodeForm');

    function openModal(data) {
        if (!modalEl || !window.bootstrap) return;
        if (data) {
            titleEl.textContent = 'Ubah Periode ' + data.periode;
            fPeriode.value = data.periode || '';
            fMulai.value = data.tanggal_mulai || '';
            fSelesai.value = data.tanggal_selesai || '';
            fTempo.value = data.jatuh_tempo_hari || 25;
            fStatus.value = data.status || 'dibuka';
            fCatatan.value = data.catatan || '';
            fAktif.checked = !!data.is_aktif;
            if (data.can_delete && data.delete_url) {
                formDel.action = data.delete_url;
                btnDel.classList.remove('d-none');
            } else {
                btnDel.classList.add('d-none');
            }
        } else {
            titleEl.textContent = 'Buka Periode Pencatatan Baru';
            fPeriode.value = '{{ now()->addMonth()->format("Y-m") }}';
            fMulai.value = '{{ now()->addMonth()->startOfMonth()->toDateString() }}';
            fSelesai.value = '{{ now()->addMonth()->endOfMonth()->toDateString() }}';
            fTempo.value = 25;
            fStatus.value = 'dibuka';
            fCatatan.value = '';
            fAktif.checked = false;
            btnDel.classList.add('d-none');
        }
        window.bootstrap.Modal.getOrCreateInstance(modalEl).show();
    }

    document.getElementById('btnNewPeriode')?.addEventListener('click', function () {
        openModal(null);
    });

    document.addEventListener('click', function (e) {
        var interactive = e.target.closest('a, button:not([data-edit-periode]), input, select, textarea, form, [data-no-row-click]');
        if (interactive) return;
        var row = e.target.closest('[data-edit-periode]');
        if (!row) return;
        try {
            openModal(JSON.parse(row.dataset.editPeriode));
        } catch (_) {}
    });

    btnDel?.addEventListener('click', function () {
        if (confirm('Hapus periode pencatatan ini secara permanen?')) {
            formDel.submit();
        }
    });
})();
</script>
@endpush
