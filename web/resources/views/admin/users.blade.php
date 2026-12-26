@extends('admin.layout')

@section('title', 'Akun Peran Tunggal')

@section('content')
<div class="mb-4">
    <h1 class="h4 fw-bold mb-1">Manajemen Akun Internal (1 Akun = 1 Peran Tunggal)</h1>
    <p class="small mb-0" style="color: var(--on-surface-variant);">Menegakkan pemisahan tugas (*segregation of duties*) tanpa peran ganda sesuai Proposal Skripsi KP-SPAMS Tirta Tama.</p>
</div>

<div class="row g-3">
    <div class="col-12 col-lg-4">
        <div class="m3-card p-4">
            <h2 class="h6 fw-bold mb-3">Buat Akun Internal Baru</h2>
            <form method="POST" action="{{ route('admin.users.store') }}">
                @csrf
                <div class="mb-3">
                    <label class="form-label small fw-semibold">Nama Lengkap</label>
                    <input type="text" name="name" class="form-control m3-input" required>
                </div>
                <div class="mb-3">
                    <label class="form-label small fw-semibold">Username</label>
                    <input type="text" name="username" class="form-control m3-input font-mono-tabular" required>
                </div>
                <div class="mb-3">
                    <label class="form-label small fw-semibold">Email</label>
                    <input type="email" name="email" class="form-control m3-input" required>
                </div>
                <div class="mb-3">
                    <label class="form-label small fw-semibold">Peran Tunggal (Pilih Tepat Satu)</label>
                    @foreach($roles as $role)
                        <div class="form-check">
                            <input class="form-check-input" type="radio" name="role_id" id="role_{{ $role->id }}" value="{{ $role->id }}" required>
                            <label class="form-check-label small" for="role_{{ $role->id }}">{{ $role->label }}</label>
                        </div>
                    @endforeach
                </div>
                <div class="mb-3">
                    <label class="form-label small fw-semibold">Kata Sandi Awal (min. 8 karakter)</label>
                    <input type="password" name="password" minlength="8" class="form-control m3-input" required>
                </div>
                <button type="submit" class="btn btn-m3-primary w-100">Buat Akun</button>
            </form>
        </div>
    </div>

    <div class="col-12 col-lg-8">
        <div class="m3-card p-0 overflow-hidden">
            <div class="table-responsive">
                <table class="table table-hover align-middle mb-0">
                    <thead>
                        <tr class="small" style="background: var(--surface-container-low); color: var(--on-surface-variant);">
                            <th class="ps-3">Username</th>
                            <th>Nama</th>
                            <th>Peran Tunggal</th>
                            <th>Status</th>
                            <th class="text-end pe-3">Aksi</th>
                        </tr>
                    </thead>
                    <tbody>
                        @foreach($users as $u)
                            <tr>
                                <td class="ps-3 font-mono-tabular fw-semibold">{{ '@' . $u->username }}</td>
                                <td>{{ $u->name }}</td>
                                <td><span class="m3-badge m3-badge-primary">{{ $u->role?->label }}</span></td>
                                <td>
                                    <span class="m3-badge {{ $u->is_active ? 'm3-badge-success' : 'm3-badge-error' }}">
                                        {{ $u->is_active ? 'Aktif' : 'Nonaktif' }}
                                    </span>
                                </td>
                                <td class="text-end pe-3">
                                    @if($u->id !== auth()->id())
                                        <form method="POST" action="{{ route('admin.users.toggle', $u) }}" class="d-inline">
                                            @csrf
                                            <button type="submit" class="btn btn-sm btn-m3-tonal">
                                                {{ $u->is_active ? 'Nonaktifkan' : 'Aktifkan' }}
                                            </button>
                                        </form>
                                    @else
                                        <span class="small opacity-50">Sesi Anda</span>
                                    @endif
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
