@extends('admin.layout')

@section('title', 'Periode Pencatatan Meter')
@section('breadcrumb', 'Periode Catat Meter')
@section('page_heading', 'Pengaturan Periode Pencatatan')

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
        <form method="POST" action="{{ route('admin.periode.toggle', $activePeriod) }}">
            @csrf
            <button type="submit" class="btn {{ $activePeriod->isOpen() ? 'btn-outline-danger' : 'btn-kp-primary' }} px-3 py-2 fw-semibold" style="border-radius: 9px;">
                <i class="fa-solid {{ $activePeriod->isOpen() ? 'fa-lock' : 'fa-lock-open' }} me-1"></i>
                {{ $activePeriod->isOpen() ? 'Tutup Pencatatan' : 'Buka Pencatatan' }}
            </button>
        </form>
    </div>
</div>

<div class="row g-3">
    <div class="col-12 col-lg-5">
        <div class="kp-card p-4 h-100">
            <h3 class="h6 fw-bold mb-1">Buka / Ubah Periode Pencatatan</h3>
            <p class="small mb-3" style="color: var(--kp-text-muted);">Cater dapat memilih semua periode yang berstatus <strong>DIBUKA</strong> (termasuk 1 bulan depan/belakang).</p>
            <form method="POST" action="{{ route('admin.periode.store') }}">
                @csrf
                <div class="mb-3">
                    <label class="form-label small fw-semibold" for="periode">Periode Bulan (YYYY-MM)</label>
                    <input type="month" id="periode" name="periode" value="{{ old('periode', $activePeriod->periode) }}" class="form-control kp-input font-mono-tabular" required>
                </div>
                <div class="row g-2 mb-3">
                    <div class="col-6">
                        <label class="form-label small fw-semibold" for="tanggal_mulai">Tanggal Mulai</label>
                        <input type="date" id="tanggal_mulai" name="tanggal_mulai" value="{{ old('tanggal_mulai', $activePeriod->tanggal_mulai?->toDateString()) }}" class="form-control kp-input">
                    </div>
                    <div class="col-6">
                        <label class="form-label small fw-semibold" for="tanggal_selesai">Tanggal Selesai</label>
                        <input type="date" id="tanggal_selesai" name="tanggal_selesai" value="{{ old('tanggal_selesai', $activePeriod->tanggal_selesai?->toDateString()) }}" class="form-control kp-input">
                    </div>
                </div>
                <div class="row g-2 mb-3">
                    <div class="col-6">
                        <label class="form-label small fw-semibold" for="jatuh_tempo_hari">Jatuh Tempo (Tgl)</label>
                        <input type="number" id="jatuh_tempo_hari" name="jatuh_tempo_hari" min="1" max="31" value="{{ old('jatuh_tempo_hari', $activePeriod->jatuh_tempo_hari) }}" class="form-control kp-input font-mono-tabular" required>
                    </div>
                    <div class="col-6">
                        <label class="form-label small fw-semibold" for="status">Status</label>
                        <select id="status" name="status" class="form-select kp-select" required>
                            <option value="dibuka" @selected(old('status', $activePeriod->status) === 'dibuka')>Dibuka</option>
                            <option value="ditutup" @selected(old('status', $activePeriod->status) === 'ditutup')>Ditutup</option>
                        </select>
                    </div>
                </div>
                <div class="mb-3">
                    <label class="form-label small fw-semibold" for="catatan">Catatan untuk Petugas Cater</label>
                    <textarea id="catatan" name="catatan" rows="2" class="form-control kp-input">{{ old('catatan', $activePeriod->catatan) }}</textarea>
                </div>
                <div class="form-check mb-3">
                    <input class="form-check-input" type="checkbox" name="jadikan_aktif" value="1" id="jadikan_aktif" checked>
                    <label class="form-check-label small" for="jadikan_aktif">Jadikan Periode Aktif default</label>
                </div>
                <div class="d-grid">
                    <button type="submit" class="btn btn-kp-primary">Simpan Pengaturan Periode</button>
                </div>
            </form>
        </div>
    </div>

    <div class="col-12 col-lg-7">
        <div class="kp-card overflow-hidden h-100">
            <div class="p-4">
                <h3 class="h6 fw-bold mb-0">Daftar &amp; Riwayat Periode</h3>
            </div>
            <div class="table-responsive">
                <table class="kp-table">
                    <thead>
                        <tr>
                            <th>Periode</th>
                            <th>Jadwal</th>
                            <th>Tercatat</th>
                            <th>Status</th>
                            <th class="text-end">Aksi</th>
                        </tr>
                    </thead>
                    <tbody>
                        @foreach($periodes as $p)
                            <tr>
                                <td>
                                    <span class="font-mono-tabular fw-bold">{{ $p->periode }}</span>
                                    @if($p->is_aktif)
                                        <span class="kp-pill kp-pill-primary ms-1">Aktif</span>
                                    @endif
                                </td>
                                <td class="small font-mono-tabular" style="color: var(--kp-text-muted);">
                                    {{ $p->tanggal_mulai?->format('d/m') ?? '-' }}–{{ $p->tanggal_selesai?->format('d/m/Y') ?? '-' }}
                                </td>
                                <td class="font-mono-tabular fw-semibold">{{ number_format($p->recorded_count) }} / {{ number_format($totalPelangganAktif) }}</td>
                                <td>
                                    <span class="kp-pill {{ $p->isOpen() ? 'kp-pill-success' : 'kp-pill-danger' }}">
                                        {{ strtoupper($p->status) }}
                                    </span>
                                </td>
                                <td class="text-end text-nowrap">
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
    </div>
</div>
@endsection
