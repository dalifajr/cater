@extends('layouts.app')

@section('topbar_actions')
    <button type="button" class="btn btn-m3-tonal btn-sm d-none d-md-inline-flex align-items-center gap-2" data-bs-toggle="modal" data-bs-target="#quickSearchModal">
        <i class="fa-solid fa-magnifying-glass"></i>
        <span>Cari Cepat</span>
        <kbd class="font-mono-tabular small opacity-75">Ctrl+K</kbd>
    </button>
    <span class="m3-badge m3-badge-primary d-none d-sm-inline-flex">
        <i class="fa-solid fa-user-shield"></i> {{ auth()->user()->name }}
    </span>
    <form method="POST" action="{{ route('logout') }}" class="d-inline">
        @csrf
        <button type="submit" class="btn-m3-icon" title="Keluar" aria-label="Keluar">
            <i class="fa-solid fa-right-from-bracket"></i>
        </button>
    </form>
@endsection

@section('sidebar')
    <div class="m3-nav-section">Admin Tata Usaha</div>
    <a href="{{ route('admin.dashboard') }}" class="m3-nav-link {{ request()->routeIs('admin.dashboard') ? 'active' : '' }}">
        <i class="fa-solid fa-gauge-high"></i><span class="m3-nav-label">Dashboard</span>
    </a>
    <a href="{{ route('admin.pelanggan.index') }}" class="m3-nav-link {{ request()->routeIs('admin.pelanggan.*') ? 'active' : '' }}">
        <i class="fa-solid fa-users"></i><span class="m3-nav-label">Data Pelanggan</span>
    </a>
    <a href="{{ route('admin.tarif.index') }}" class="m3-nav-link {{ request()->routeIs('admin.tarif.*') ? 'active' : '' }}">
        <i class="fa-solid fa-tags"></i><span class="m3-nav-label">Golongan &amp; Tarif</span>
    </a>
    <a href="{{ route('admin.jalur.index') }}" class="m3-nav-link {{ request()->routeIs('admin.jalur.*') ? 'active' : '' }}">
        <i class="fa-solid fa-route"></i><span class="m3-nav-label">Jalur &amp; Penugasan</span>
    </a>
    <a href="{{ route('admin.users.index') }}" class="m3-nav-link {{ request()->routeIs('admin.users.*') ? 'active' : '' }}">
        <i class="fa-solid fa-id-badge"></i><span class="m3-nav-label">Akun Peran Tunggal</span>
    </a>
@endsection

@section('bottom_nav')
    <a href="{{ route('admin.dashboard') }}" class="m3-bottom-item {{ request()->routeIs('admin.dashboard') ? 'active' : '' }}">
        <span class="m3-bottom-pill"><i class="fa-solid fa-gauge-high"></i></span>
        <span>Beranda</span>
    </a>
    <a href="{{ route('admin.pelanggan.index') }}" class="m3-bottom-item {{ request()->routeIs('admin.pelanggan.*') ? 'active' : '' }}">
        <span class="m3-bottom-pill"><i class="fa-solid fa-users"></i></span>
        <span>Pelanggan</span>
    </a>
    <a href="{{ route('admin.tarif.index') }}" class="m3-bottom-item {{ request()->routeIs('admin.tarif.*') ? 'active' : '' }}">
        <span class="m3-bottom-pill"><i class="fa-solid fa-tags"></i></span>
        <span>Tarif</span>
    </a>
    <a href="{{ route('admin.jalur.index') }}" class="m3-bottom-item {{ request()->routeIs('admin.jalur.*') ? 'active' : '' }}">
        <span class="m3-bottom-pill"><i class="fa-solid fa-route"></i></span>
        <span>Jalur</span>
    </a>
    <a href="{{ route('admin.users.index') }}" class="m3-bottom-item {{ request()->routeIs('admin.users.*') ? 'active' : '' }}">
        <span class="m3-bottom-pill"><i class="fa-solid fa-id-badge"></i></span>
        <span>Akun</span>
    </a>
@endsection

@push('scripts')
{{-- M3 Quick Search Global Modal (Ctrl+K) --}}
<div class="modal fade" id="quickSearchModal" tabindex="-1" aria-hidden="true">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content p-3">
            <div class="modal-header border-0 pb-2">
                <h5 class="modal-title fw-bold"><i class="fa-solid fa-magnifying-glass me-2 text-primary"></i>Pencarian Cepat</h5>
                <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Tutup"></button>
            </div>
            <div class="modal-body pt-0">
                <input type="text" id="quickSearchInput" class="form-control m3-input m3-pill-search mb-3" placeholder="Ketik ID 6 digit (010001) atau nama pelanggan...">
                <div id="quickSearchResults" class="small" style="color: var(--on-surface-variant);">Ketik minimal 2 karakter...</div>
            </div>
        </div>
    </div>
</div>
<script>
(function () {
    document.addEventListener('keydown', function (e) {
        if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k') {
            e.preventDefault();
            var modalEl = document.getElementById('quickSearchModal');
            if (modalEl && window.bootstrap) {
                var m = window.bootstrap.Modal.getOrCreateInstance(modalEl);
                m.show();
                setTimeout(function () { document.getElementById('quickSearchInput')?.focus(); }, 200);
            }
        }
    });

    var input = document.getElementById('quickSearchInput');
    var box = document.getElementById('quickSearchResults');
    var timer = null;
    if (input && box) {
        input.addEventListener('input', function () {
            clearTimeout(timer);
            var q = input.value.trim();
            if (q.length < 2) { box.textContent = 'Ketik minimal 2 karakter...'; return; }
            timer = setTimeout(function () {
                fetch('{{ route("panel.quick-search") }}?q=' + encodeURIComponent(q), { headers: { 'Accept': 'application/json' } })
                    .then(function (r) { return r.json(); })
                    .then(function (res) {
                        var list = (res.data && res.data.pelanggan) || [];
                        if (!list.length) { box.textContent = 'Tidak ada pelanggan cocok.'; return; }
                        box.innerHTML = list.map(function (p) {
                            return '<a href="{{ route("admin.pelanggan.index") }}?q=' + encodeURIComponent(p.nomor_id_pelanggan) + '" class="d-flex justify-content-between align-items-center m3-tonal-block mb-2 text-decoration-none" style="color:var(--on-surface)">' +
                                '<span><strong class="font-mono-tabular me-2">' + p.nomor_id_pelanggan + '</strong>' + p.nama_lengkap + '</span>' +
                                '<span class="m3-badge m3-badge-primary">' + p.status + '</span></a>';
                        }).join('');
                    });
            }, 220);
        });
    }
})();
</script>
@endpush
