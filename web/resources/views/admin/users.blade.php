@extends('admin.layout')

@section('title', 'Akun & Peran Tunggal')
@section('breadcrumb', 'Akun & Peran')
@section('page_heading', 'Manajemen Akun & Peran Tunggal')

@section('page_cta')
    <button type="button" class="btn btn-kp-primary btn-sm" data-bs-toggle="modal" data-bs-target="#addUserModal">
        <i class="fa-solid fa-plus me-1"></i>Tambah Akun
    </button>
@endsection

@section('content')
{{-- Banner Kebijakan Segregation of Duties (100% Persis Mockup Akun & Peran) --}}
<div class="kp-banner-info mb-3 d-flex align-items-center gap-2">
    <i class="fa-solid fa-shield-halved"></i>
    <span><strong>Kebijakan Segregation of Duties Aktif:</strong> Setiap personel internal hanya dapat memiliki 1 akun dengan 1 peran tunggal tanpa peran ganda (Total {{ $users->count() }} Akun Internal).</span>
</div>

{{-- Tabel Daftar Akun Pengguna Internal (Persis Mockup) --}}
<div class="kp-card overflow-hidden">
    <div class="p-4">
        <h2 class="h6 fw-bold mb-1">Daftar Akun Pengguna Internal</h2>
        <div class="small" style="color: var(--kp-text-muted);">Daftar lengkap akun pengguna internal dengan pemisahan peran dan platform akses</div>
    </div>
    <div class="table-responsive">
        <table class="kp-table">
            <thead>
                <tr>
                    <th>No.</th>
                    <th>Nama Lengkap</th>
                    <th>Username</th>
                    <th>Peran Tunggal</th>
                    <th>Platform Akses</th>
                    <th>Status</th>
                    <th class="text-end">Aksi</th>
                </tr>
            </thead>
            <tbody>
                @foreach($users as $idx => $u)
                    @php
                        $roleName = $u->role?->name;
                        $rolePill = match($roleName) {
                            'pimpinan' => 'kp-pill-primary',
                            'bendahara' => 'kp-pill-warning',
                            'cater' => 'kp-pill-success',
                            default => 'kp-pill-primary',
                        };
                        $platform = $roleName === 'cater' ? 'Android' : 'Website';
                        $init = strtoupper(mb_substr($u->name, 0, 1));
                    @endphp
                    <tr>
                        <td class="font-mono-tabular" style="color: var(--kp-text-muted);">{{ $idx + 1 }}</td>
                        <td>
                            <div class="d-flex align-items-center gap-2.5">
                                <div class="kp-avatar">{{ $init }}</div>
                                <div>
                                    <div class="fw-semibold">{{ $u->name }}</div>
                                    <div style="font-size: 0.74rem; color: var(--kp-text-muted);">{{ $u->email }}</div>
                                </div>
                            </div>
                        </td>
                        <td class="font-mono-tabular">{{ '@' . $u->username }}</td>
                        <td><span class="kp-pill {{ $rolePill }}">{{ $u->role?->label }}</span></td>
                        <td class="fw-medium">{{ $platform }}</td>
                        <td>
                            <span class="kp-pill {{ $u->is_active ? 'kp-pill-success' : 'kp-pill-neutral' }}">
                                {{ $u->is_active ? 'Aktif' : 'Nonaktif' }}
                            </span>
                        </td>
                        <td class="text-end">
                            @if($u->id !== auth()->id())
                                <form method="POST" action="{{ route('admin.users.toggle', $u) }}" class="d-inline">
                                    @csrf
                                    <button type="submit" class="btn btn-kp-outline btn-sm py-1 px-2.5">
                                        {{ $u->is_active ? 'Nonaktifkan' : 'Aktifkan' }}
                                    </button>
                                </form>
                            @else
                                <span class="small" style="color: var(--kp-text-muted);">Sesi Anda</span>
                            @endif
                        </td>
                    </tr>
                @endforeach
            </tbody>
        </table>
    </div>
    <div class="px-4 py-3 border-top small" style="border-color: var(--kp-border) !important; color: var(--kp-text-muted);">
        Menampilkan 1–{{ $users->count() }} dari {{ $users->count() }} akun internal
    </div>
</div>

{{-- Modal Tambah Akun Internal --}}
<div class="modal fade" id="addUserModal" tabindex="-1" aria-hidden="true">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content p-3">
            <form method="POST" action="{{ route('admin.users.store') }}">
                @csrf
                <div class="modal-header border-0 pb-2">
                    <h5 class="modal-title fw-bold">Buat Akun Internal (Peran Tunggal)</h5>
                    <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
                </div>
                <div class="modal-body pt-1">
                    <div class="mb-3">
                        <label class="form-label small fw-semibold">Nama Lengkap</label>
                        <input type="text" name="name" class="form-control kp-input" required>
                    </div>
                    <div class="row g-2 mb-3">
                        <div class="col-6">
                            <label class="form-label small fw-semibold">Username</label>
                            <input type="text" name="username" class="form-control kp-input font-mono-tabular" required>
                        </div>
                        <div class="col-6">
                            <label class="form-label small fw-semibold">Email</label>
                            <input type="email" name="email" class="form-control kp-input" required>
                        </div>
                    </div>
                    <div class="mb-3">
                        <label class="form-label small fw-semibold">Peran Tunggal (Pilih Tepat Satu)</label>
                        <div class="kp-sub-box d-flex flex-column gap-1.5">
                            @foreach($roles as $role)
                                <div class="form-check">
                                    <input class="form-check-input" type="radio" name="role_id" id="role_{{ $role->id }}" value="{{ $role->id }}" required>
                                    <label class="form-check-label small" for="role_{{ $role->id }}">{{ $role->label }}</label>
                                </div>
                            @endforeach
                        </div>
                    </div>
                    <div>
                        <label class="form-label small fw-semibold">Kata Sandi Awal (min. 8 karakter)</label>
                        <input type="password" name="password" minlength="8" class="form-control kp-input" required>
                    </div>
                </div>
                <div class="modal-footer border-0">
                    <button type="button" class="btn btn-kp-outline" data-bs-dismiss="modal">Batal</button>
                    <button type="submit" class="btn btn-kp-primary">Buat Akun</button>
                </div>
            </form>
        </div>
    </div>
</div>
@endsection
