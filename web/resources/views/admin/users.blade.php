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

{{-- Tabel Daftar Akun Pengguna Internal (Klik Baris untuk Edit) --}}
<div class="kp-card overflow-hidden">
    <div class="p-4">
        <h2 class="h6 fw-bold mb-1">Daftar Akun Pengguna Internal</h2>
        <div class="small" style="color: var(--kp-text-muted);">Klik baris akun mana saja untuk mengubah profil, reset kata sandi, atau mengelola status.</div>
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
                        $uData = json_encode([
                            'id' => $u->id,
                            'name' => $u->name,
                            'username' => $u->username,
                            'email' => $u->email,
                            'role_id' => $u->role_id,
                            'is_active' => (bool) $u->is_active,
                            'is_self' => $u->id === auth()->id(),
                            'update_url' => route('admin.users.update', $u),
                            'delete_url' => route('admin.users.destroy', $u),
                        ]);
                    @endphp
                    <tr class="kp-row-clickable" data-edit-user="{{ $uData }}">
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
                        <td class="text-end text-nowrap" data-no-row-click>
                            <button type="button" class="btn btn-kp-outline btn-sm py-1 px-2 me-1" data-edit-user="{{ $uData }}" title="Edit Akun">
                                <i class="fa-regular fa-pen-to-square"></i>
                            </button>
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
                    <div class="kp-banner-info py-2 px-3 mb-3 small">
                        <i class="fa-solid fa-shield-halved me-1"></i>
                        <strong>Aturan Peran Tunggal:</strong> 1 Akun hanya dapat memegang 1 Peran tanpa peran ganda.
                    </div>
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
                        <label class="form-label small fw-semibold">Kata Sandi Sementara (min. 8 karakter)</label>
                        <input type="password" name="password" minlength="8" class="form-control kp-input" required>
                    </div>
                    <div class="mb-3">
                        <label class="form-label small fw-semibold">Peran Tunggal (Pilih Tepat Satu)</label>
                        <div class="row g-2" id="addRoleCardGroup">
                            @foreach($roles as $role)
                                @php
                                    $rPlatform = $role->name === 'cater' ? 'Android' : 'Web';
                                    $rIcon = match($role->name) {
                                        'cater' => 'fa-mobile-screen-button',
                                        'bendahara' => 'fa-wallet',
                                        'pimpinan' => 'fa-user-tie',
                                        default => 'fa-display',
                                    };
                                    $rShort = match($role->name) {
                                        'cater' => 'Cater',
                                        'bendahara' => 'Bendahara',
                                        'pimpinan' => 'Pimpinan',
                                        default => 'Admin',
                                    };
                                @endphp
                                <div class="col-6">
                                    <label class="kp-role-card h-100" data-role-name="{{ $role->name }}">
                                        <input class="d-none add-role-radio" type="radio" name="role_id" value="{{ $role->id }}" data-role-name="{{ $role->name }}" required>
                                        <div class="d-flex align-items-center gap-2">
                                            <i class="fa-solid {{ $rIcon }}" style="color: var(--kp-primary);"></i>
                                            <span class="fw-bold small">{{ $rShort }}</span>
                                        </div>
                                        <span style="font-size: 0.72rem; color: var(--kp-text-muted);">({{ $rPlatform }})</span>
                                    </label>
                                </div>
                            @endforeach
                        </div>
                    </div>
                    <div id="addUserJalurWrap" class="d-none">
                        <label class="form-label small fw-semibold" for="add_user_jalur_id">Jalur Penugasan Cater (Opsional)</label>
                        <select id="add_user_jalur_id" name="jalur_id" class="form-select kp-select">
                            <option value="">— Tugaskan nanti di menu Jalur —</option>
                            @foreach($jalurs as $j)
                                <option value="{{ $j->id }}">Jalur {{ $j->kode_jalur }} &middot; {{ $j->nama_jalur }}</option>
                            @endforeach
                        </select>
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

{{-- Modal Edit & Hapus Akun Internal --}}
<div class="modal fade" id="editUserModal" tabindex="-1" aria-hidden="true">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content p-3">
            <form method="POST" id="editUserForm">
                @csrf @method('PUT')
                <div class="modal-header border-0 pb-2">
                    <h5 class="modal-title fw-bold">Edit Akun Internal</h5>
                    <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
                </div>
                <div class="modal-body pt-1">
                    <div class="mb-3">
                        <label class="form-label small fw-semibold" for="eu_name">Nama Lengkap</label>
                        <input type="text" id="eu_name" name="name" class="form-control kp-input" required>
                    </div>
                    <div class="row g-2 mb-3">
                        <div class="col-6">
                            <label class="form-label small fw-semibold" for="eu_username">Username</label>
                            <input type="text" id="eu_username" name="username" class="form-control kp-input font-mono-tabular" required>
                        </div>
                        <div class="col-6">
                            <label class="form-label small fw-semibold" for="eu_email">Email</label>
                            <input type="email" id="eu_email" name="email" class="form-control kp-input" required>
                        </div>
                    </div>
                    <div class="row g-2 mb-3">
                        <div class="col-7">
                            <label class="form-label small fw-semibold" for="eu_role">Peran Tunggal</label>
                            <select id="eu_role" name="role_id" class="form-select kp-select" required>
                                @foreach($roles as $role)
                                    <option value="{{ $role->id }}">{{ $role->label }}</option>
                                @endforeach
                            </select>
                        </div>
                        <div class="col-5">
                            <label class="form-label small fw-semibold" for="eu_active">Status</label>
                            <select id="eu_active" name="is_active" class="form-select kp-select" required>
                                <option value="1">Aktif</option>
                                <option value="0">Nonaktif</option>
                            </select>
                        </div>
                    </div>
                    <div>
                        <label class="form-label small fw-semibold" for="eu_password">Reset Kata Sandi (Opsional)</label>
                        <input type="password" id="eu_password" name="password" minlength="8" class="form-control kp-input" placeholder="Kosongkan jika tidak ingin mengubah kata sandi">
                    </div>
                </div>
                <div class="modal-footer border-0 d-flex justify-content-between">
                    <button type="button" id="btnDeleteUserTrigger" class="btn btn-kp-danger-soft d-none">
                        <i class="fa-regular fa-trash-can me-1"></i>Hapus
                    </button>
                    <div class="ms-auto d-flex gap-2">
                        <button type="button" class="btn btn-kp-outline" data-bs-dismiss="modal">Batal</button>
                        <button type="submit" class="btn btn-kp-primary">Simpan Perubahan</button>
                    </div>
                </div>
            </form>
            <form method="POST" id="deleteUserForm" class="d-none">
                @csrf @method('DELETE')
            </form>
        </div>
    </div>
</div>
@endsection

@push('scripts')
<script>
(function () {
    var modalEl = document.getElementById('editUserModal');
    var formEl = document.getElementById('editUserForm');
    var delForm = document.getElementById('deleteUserForm');
    var btnDel = document.getElementById('btnDeleteUserTrigger');

    function openEdit(d) {
        if (!modalEl || !window.bootstrap) return;
        formEl.action = d.update_url;
        delForm.action = d.delete_url;
        document.getElementById('eu_name').value = d.name || '';
        document.getElementById('eu_username').value = d.username || '';
        document.getElementById('eu_email').value = d.email || '';
        document.getElementById('eu_role').value = d.role_id;
        document.getElementById('eu_active').value = d.is_active ? '1' : '0';
        document.getElementById('eu_password').value = '';

        if (d.is_self) {
            btnDel.classList.add('d-none');
        } else {
            btnDel.classList.remove('d-none');
        }
        window.bootstrap.Modal.getOrCreateInstance(modalEl).show();
    }

    document.addEventListener('click', function (e) {
        var btnTrigger = e.target.closest('button[data-edit-user]');
        if (btnTrigger) {
            try { openEdit(JSON.parse(btnTrigger.dataset.editUser)); } catch (_) {}
            return;
        }
        var interactive = e.target.closest('a, button, input, select, textarea, form, [data-no-row-click]');
        if (interactive) return;
        var row = e.target.closest('tr[data-edit-user]');
        if (!row) return;
        try { openEdit(JSON.parse(row.dataset.editUser)); } catch (_) {}
    });

    btnDel?.addEventListener('click', function () {
        if (confirm('Hapus akun internal ini secara permanen?')) {
            delForm.submit();
        }
    });

    // Kartu Radio Peran Tunggal + tampilkan Jalur Penugasan khusus Cater
    var roleRadios = document.querySelectorAll('.add-role-radio');
    var jalurWrap = document.getElementById('addUserJalurWrap');
    roleRadios.forEach(function (radio) {
        radio.addEventListener('change', function () {
            document.querySelectorAll('#addRoleCardGroup .kp-role-card').forEach(function (card) {
                card.classList.remove('is-selected');
            });
            radio.closest('.kp-role-card')?.classList.add('is-selected');
            if (jalurWrap) {
                jalurWrap.classList.toggle('d-none', radio.dataset.roleName !== 'cater');
            }
        });
    });
})();
</script>
@endpush
