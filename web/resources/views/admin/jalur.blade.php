@extends('admin.layout')

@section('title', 'Jalur & Penugasan Cater')

@section('content')
<div class="mb-4">
    <h1 class="h4 fw-bold mb-1">Jalur Operasional &amp; Penugasan 3 Cater Unit Teknis</h1>
    <p class="small mb-0" style="color: var(--on-surface-variant);">Setiap petugas Cater hanya dapat melihat dan mencatat pelanggan pada jalur yang ditugaskan kepadanya.</p>
</div>

<div class="row g-3">
    @foreach($jalurs as $j)
        @php $activeCater = $j->activePenugasan->first()?->cater; @endphp
        <div class="col-12 col-lg-4">
            <div class="m3-card p-4 h-100 d-flex flex-column justify-content-between">
                <div>
                    <div class="d-flex justify-content-between align-items-center mb-2">
                        <span class="m3-badge m3-badge-primary font-mono-tabular">Jalur {{ $j->kode_jalur }}</span>
                        <span class="font-mono-tabular small fw-semibold">{{ $j->pelanggan_count }} Pelanggan</span>
                    </div>
                    <h2 class="h6 fw-bold mb-1">{{ $j->nama_jalur }}</h2>
                    <p class="small mb-3" style="color: var(--on-surface-variant);">{{ $j->deskripsi }}</p>
                </div>

                <form method="POST" action="{{ route('admin.jalur.assign', $j) }}" class="mt-2">
                    @csrf
                    <label class="form-label small fw-semibold">Petugas Cater Ditugaskan</label>
                    <div class="d-flex gap-2">
                        <select name="user_id" class="form-select m3-input" required>
                            @foreach($caters as $c)
                                <option value="{{ $c->id }}" @selected($activeCater && $activeCater->id === $c->id)>
                                    {{ $c->name }} ({{ $c->username }})
                                </option>
                            @endforeach
                        </select>
                        <button type="submit" class="btn btn-m3-primary px-3">Simpan</button>
                    </div>
                </form>
            </div>
        </div>
    @endforeach
</div>
@endsection
