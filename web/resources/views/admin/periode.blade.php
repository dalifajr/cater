@extends('admin.layout')

@section('title', 'Periode Pencatatan Meter')

@section('content')
<div class="d-flex flex-wrap justify-content-between align-items-center gap-2 mb-4">
    <div>
        <h1 class="h4 fw-bold mb-1">Pengaturan Periode Pencatatan Meter</h1>
        <p class="small mb-0 text-muted">
            Atur bulan pencatatan aktif, status buka/tutup pencatatan petugas Cater, jadwal, &amp; jatuh tempo tagihan.
        </p>
    </div>
    <span class="m3-badge {{ $activePeriod->isOpen() ? 'm3-badge-success' : 'm3-badge-danger' }} px-3 py-2">
        <i class="fa-solid {{ $activePeriod->isOpen() ? 'fa-lock-open' : 'fa-lock' }}"></i>
        Aktif: <strong class="font-mono-tabular">{{ $activePeriod->periode }}</strong> ({{ strtoupper($activePeriod->status) }})
    </span>
</div>

{{-- Kartu Ringkasan Periode Aktif --}}
<div class="card border mb-4" style="background: var(--primary-container); color: var(--on-primary-container);">
    <div class="card-body p-4 d-flex flex-column flex-md-row justify-content-between align-items-start align-items-md-center gap-3">
        <div>
            <div class="small fw-semibold text-uppercase opacity-85 mb-1">Periode Pencatatan Aktif Saat Ini</div>
            <div class="d-flex align-items-center gap-2 flex-wrap">
                <h2 class="h3 fw-bold font-mono-tabular mb-0">{{ $activePeriod->periode }}</h2>
                <span class="badge rounded-pill {{ $activePeriod->isOpen() ? 'bg-success' : 'bg-danger' }} px-3 py-1.5">
                    {{ $activePeriod->isOpen() ? 'DIBUKA UNTUK CATER' : 'DITUTUP / TERKUNCI' }}
                </span>
            </div>
            <div class="small mt-2 opacity-90">
                Jadwal:
                <strong class="font-mono-tabular">
                    {{ $activePeriod->tanggal_mulai?->format('d/m/Y') ?? '-' }} s.d. {{ $activePeriod->tanggal_selesai?->format('d/m/Y') ?? '-' }}
                </strong>
                &middot; Jatuh Tempo Tagihan: <strong>Tgl {{ $activePeriod->jatuh_tempo_hari }}</strong>
                @if($activePeriod->catatan)
                    <div class="mt-1">Catatan: {{ $activePeriod->catatan }}</div>
                @endif
            </div>
        </div>
        <div class="d-flex gap-2 flex-shrink-0">
            <form method="POST" action="{{ route('admin.periode.toggle', $activePeriod) }}">
                @csrf
                <button type="submit" class="btn {{ $activePeriod->isOpen() ? 'btn-danger' : 'btn-success' }} rounded-pill px-4 fw-semibold">
                    <i class="fa-solid {{ $activePeriod->isOpen() ? 'fa-lock' : 'fa-lock-open' }} me-2"></i>
                    {{ $activePeriod->isOpen() ? 'Tutup Pencatatan' : 'Buka Pencatatan' }}
                </button>
            </form>
        </div>
    </div>
</div>

<div class="row g-3">
    {{-- Form Buat / Perbarui Periode --}}
    <div class="col-12 col-lg-5">
        <div class="card border h-100">
            <div class="card-body p-4">
                <h2 class="h6 fw-bold mb-3"><i class="fa-solid fa-calendar-plus me-2 text-primary"></i>Buka / Ubah Periode Pencatatan</h2>
                <form method="POST" action="{{ route('admin.periode.store') }}">
                    @csrf
                    <div class="mb-3">
                        <label class="form-label small fw-semibold" for="periode">Periode Bulan (YYYY-MM)</label>
                        <input type="month" id="periode" name="periode" value="{{ old('periode', $activePeriod->periode) }}" class="form-control m3-input font-mono-tabular" required>
                        <div class="form-text small">Jika bulan sudah ada, data jadwal &amp; statusnya akan diperbarui.</div>
                    </div>

                    <div class="row g-2 mb-3">
                        <div class="col-6">
                            <label class="form-label small fw-semibold" for="tanggal_mulai">Tanggal Mulai</label>
                            <input type="date" id="tanggal_mulai" name="tanggal_mulai" value="{{ old('tanggal_mulai', $activePeriod->tanggal_mulai?->toDateString()) }}" class="form-control m3-input">
                        </div>
                        <div class="col-6">
                            <label class="form-label small fw-semibold" for="tanggal_selesai">Tanggal Selesai</label>
                            <input type="date" id="tanggal_selesai" name="tanggal_selesai" value="{{ old('tanggal_selesai', $activePeriod->tanggal_selesai?->toDateString()) }}" class="form-control m3-input">
                        </div>
                    </div>

                    <div class="row g-2 mb-3">
                        <div class="col-6">
                            <label class="form-label small fw-semibold" for="jatuh_tempo_hari">Jatuh Tempo (Tgl/bln)</label>
                            <input type="number" id="jatuh_tempo_hari" name="jatuh_tempo_hari" min="1" max="31" value="{{ old('jatuh_tempo_hari', $activePeriod->jatuh_tempo_hari) }}" class="form-control m3-input font-mono-tabular" required>
                        </div>
                        <div class="col-6">
                            <label class="form-label small fw-semibold" for="status">Status Pencatatan</label>
                            <select id="status" name="status" class="form-select m3-input" required>
                                <option value="dibuka" @selected(old('status', $activePeriod->status) === 'dibuka')>Dibuka (Cater bisa input)</option>
                                <option value="ditutup" @selected(old('status', $activePeriod->status) === 'ditutup')>Ditutup (Terkunci)</option>
                            </select>
                        </div>
                    </div>

                    <div class="mb-3">
                        <label class="form-label small fw-semibold" for="catatan">Catatan untuk Petugas Cater</label>
                        <textarea id="catatan" name="catatan" rows="2" class="form-control m3-input" placeholder="Contoh: Pencatatan bulan Desember 2026 dibuka sampai tgl 28.">{{ old('catatan', $activePeriod->catatan) }}</textarea>
                    </div>

                    <div class="form-check mb-4">
                        <input class="form-check-input" type="checkbox" name="jadikan_aktif" value="1" id="jadikan_aktif" checked>
                        <label class="form-check-label small fw-semibold" for="jadikan_aktif">
                            Tetapkan langsung sebagai Periode Pencatatan Aktif (sinkron ke semua Cater)
                        </label>
                    </div>

                    <div class="d-grid">
                        <button type="submit" class="btn btn-primary rounded-pill py-2 fw-semibold">
                            <i class="fa-solid fa-floppy-disk me-2"></i>Simpan Pengaturan Periode
                        </button>
                    </div>
                </form>
            </div>
        </div>
    </div>

    {{-- Riwayat Periode Pencatatan --}}
    <div class="col-12 col-lg-7">
        <div class="card border h-100">
            <div class="card-body p-4">
                <h2 class="h6 fw-bold mb-3"><i class="fa-solid fa-clock-rotate-left me-2 text-primary"></i>Daftar &amp; Riwayat Periode</h2>
                <div class="table-responsive">
                    <table class="table m3-table align-middle">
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
                                            <span class="m3-badge m3-badge-primary ms-1">AKTIF</span>
                                        @endif
                                    </td>
                                    <td class="small font-mono-tabular text-muted">
                                        {{ $p->tanggal_mulai?->format('d/m') ?? '-' }} – {{ $p->tanggal_selesai?->format('d/m/Y') ?? '-' }}
                                    </td>
                                    <td class="font-mono-tabular fw-semibold">
                                        {{ number_format($p->recorded_count) }} / {{ number_format($totalPelangganAktif) }}
                                    </td>
                                    <td>
                                        <span class="m3-badge {{ $p->isOpen() ? 'm3-badge-success' : 'm3-badge-danger' }}">
                                            {{ strtoupper($p->status) }}
                                        </span>
                                    </td>
                                    <td class="text-end">
                                        <div class="d-inline-flex gap-1">
                                            @unless($p->is_aktif)
                                                <form method="POST" action="{{ route('admin.periode.activate', $p) }}">
                                                    @csrf
                                                    <button type="submit" class="btn btn-sm btn-primary rounded-pill px-2.5" title="Aktifkan periode ini">
                                                        Aktifkan
                                                    </button>
                                                </form>
                                            @endunless
                                            <form method="POST" action="{{ route('admin.periode.toggle', $p) }}">
                                                @csrf
                                                <button type="submit" class="btn btn-sm btn-tonal rounded-pill px-2.5" title="{{ $p->isOpen() ? 'Tutup pencatatan' : 'Buka pencatatan' }}">
                                                    <i class="fa-solid {{ $p->isOpen() ? 'fa-lock' : 'fa-lock-open' }}"></i>
                                                </button>
                                            </form>
                                        </div>
                                    </td>
                                </tr>
                            @endforeach
                        </tbody>
                    </table>
                </div>
            </div>
        </div>
    </div>
</div>
@endsection
