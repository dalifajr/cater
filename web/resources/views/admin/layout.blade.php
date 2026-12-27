@extends('layouts.app')

@section('topbar_actions')
    @php
        $adminUnreadNotifs = auth()->user()?->unreadNotifications()->take(6)->get() ?? collect();
        $adminUnreadCount = auth()->user()?->unreadNotifications()->count() ?? 0;
    @endphp
    <button type="button" class="m3-quick-search-trigger d-none d-md-inline-flex me-1" data-bs-toggle="modal" data-bs-target="#quickSearchModal" title="Pencarian Cepat (Ctrl+K)">
        <i class="fa-solid fa-magnifying-glass" style="font-size: 0.8rem;"></i>
        <span>Cari pelanggan...</span>
        <span class="m3-quick-search-kbd">Ctrl K</span>
    </button>
    <button type="button" class="btn btn-link link-body-emphasis m3-icon-btn d-md-none" data-bs-toggle="modal" data-bs-target="#quickSearchModal" aria-label="Pencarian Cepat">
        <i class="fa-solid fa-magnifying-glass" style="font-size: 0.92rem;"></i>
    </button>

    {{-- Notification Hub Bell (Laporan Salah Catat Cater & Aktivitas Penting) --}}
    <div class="dropdown">
        <button class="btn btn-link link-body-emphasis m3-icon-btn position-relative" type="button" data-bs-toggle="dropdown" data-bs-auto-close="outside" aria-expanded="false" title="Notifikasi Admin" aria-label="Notifikasi">
            <i class="fa-solid fa-bell" style="font-size: 0.95rem;"></i>
            @if($adminUnreadCount > 0)
                <span class="m3-badge-count">{{ $adminUnreadCount > 99 ? '99+' : $adminUnreadCount }}</span>
            @endif
        </button>
        <div class="dropdown-menu dropdown-menu-end mt-2 p-0 m3-notif-popover" style="z-index: 1050; min-width: 320px; max-width: 360px;">
            <div class="m3-notif-hub-header">
                <div class="d-flex align-items-center gap-2">
                    <i class="fa-solid fa-bell text-primary"></i>
                    <span class="fw-bold small">Notifikasi Admin</span>
                </div>
                @if($adminUnreadCount > 0)
                    <span class="badge rounded-pill" style="background: var(--primary); color: var(--on-primary); font-size: 0.7rem;">{{ $adminUnreadCount }} Baru</span>
                @endif
            </div>
            <div class="m3-notif-hub-scroll p-2" style="max-height: 320px; overflow-y: auto;">
                @forelse($adminUnreadNotifs as $notif)
                    <a href="{{ $notif->data['action_url'] ?? route('admin.koreksi.index') }}" class="d-block m3-tonal-block mb-2 text-decoration-none">
                        <div class="fw-semibold small" style="color: var(--on-surface);">{{ $notif->data['title'] ?? 'Notifikasi' }}</div>
                        <div class="small mt-1" style="color: var(--on-surface-variant); font-size: 0.78rem;">{{ $notif->data['message'] ?? '' }}</div>
                        <div class="small mt-1 text-muted" style="font-size: 0.7rem;">{{ $notif->created_at?->diffForHumans() }}</div>
                    </a>
                @empty
                    <div class="text-center py-4 small text-muted">
                        <i class="fa-solid fa-circle-check text-success mb-1 d-block"></i>
                        Tidak ada notifikasi baru.
                    </div>
                @endforelse
            </div>
            <div class="m3-notif-hub-footer">
                @if($adminUnreadCount > 0)
                    <form method="POST" action="{{ route('admin.notifications.read-all') }}" class="m-0">
                        @csrf
                        <button type="submit" class="btn btn-sm btn-link text-decoration-none text-secondary p-0 fw-semibold" style="font-size: 0.78rem;">
                            <i class="fa-solid fa-check-double me-1"></i>Tandai Dibaca
                        </button>
                    </form>
                @endif
                <a href="{{ route('admin.koreksi.index') }}" class="btn btn-sm btn-primary rounded-pill px-3 py-1 fw-semibold ms-auto" style="font-size: 0.78rem;">
                    Lihat Laporan
                </a>
            </div>
        </div>
    </div>
@endsection

@section('sidebar')
    @php
        $pendingKoreksiCount = \App\Models\JejakKoreksi::where('entitas_tipe', 'pembacaan_meter')->where('status', 'menunggu')->count();
    @endphp
    <div class="menu-group">
        <div class="menu-header px-3"><i class="fa-solid fa-shield-halved me-1 text-primary"></i> ADMIN TATA USAHA</div>
        <div class="menu-items-grid">
            <a href="{{ route('admin.dashboard') }}" class="menu-item {{ request()->routeIs('admin.dashboard') ? 'active' : '' }}" data-rail-tooltip="Dashboard Admin">
                <div class="menu-icon-box"><i class="fa-solid fa-chart-line text-primary"></i></div>
                <span class="menu-label-text">Dashboard</span>
            </a>
            <a href="{{ route('admin.periode.index') }}" class="menu-item {{ request()->routeIs('admin.periode.*') ? 'active' : '' }}" data-rail-tooltip="Periode Pencatatan">
                <div class="menu-icon-box"><i class="fa-solid fa-calendar-check text-success"></i></div>
                <span class="menu-label-text">Periode Catat Meter</span>
            </a>
            <a href="{{ route('admin.koreksi.index') }}" class="menu-item {{ request()->routeIs('admin.koreksi.*') ? 'active' : '' }}" data-rail-tooltip="Laporan Salah Catat">
                <div class="menu-icon-box"><i class="fa-solid fa-triangle-exclamation text-warning"></i></div>
                <span class="menu-label-text">Laporan Salah Catat</span>
                @if($pendingKoreksiCount > 0)
                    <span class="badge bg-danger rounded-pill ms-auto" style="font-size: 0.7rem;">{{ $pendingKoreksiCount }}</span>
                @endif
            </a>
            <a href="{{ route('admin.pelanggan.index') }}" class="menu-item {{ request()->routeIs('admin.pelanggan.*') ? 'active' : '' }}" data-rail-tooltip="Data 457 Pelanggan">
                <div class="menu-icon-box"><i class="fa-solid fa-users text-primary"></i></div>
                <span class="menu-label-text">Data Pelanggan</span>
            </a>
        </div>
    </div>

    <div class="menu-group mt-2">
        <div class="menu-header px-3"><i class="fa-solid fa-sliders me-1 text-info"></i> MASTER &amp; AKSES</div>
        <div class="menu-items-grid">
            <a href="{{ route('admin.tarif.index') }}" class="menu-item {{ request()->routeIs('admin.tarif.*') ? 'active' : '' }}" data-rail-tooltip="Golongan & Tarif">
                <div class="menu-icon-box"><i class="fa-solid fa-tags text-warning"></i></div>
                <span class="menu-label-text">Golongan &amp; Tarif</span>
            </a>
            <a href="{{ route('admin.jalur.index') }}" class="menu-item {{ request()->routeIs('admin.jalur.*') ? 'active' : '' }}" data-rail-tooltip="Jalur & Penugasan">
                <div class="menu-icon-box"><i class="fa-solid fa-route text-info"></i></div>
                <span class="menu-label-text">Jalur &amp; Penugasan</span>
            </a>
            <a href="{{ route('admin.users.index') }}" class="menu-item {{ request()->routeIs('admin.users.*') ? 'active' : '' }}" data-rail-tooltip="Akun Peran Tunggal">
                <div class="menu-icon-box"><i class="fa-solid fa-id-badge text-primary"></i></div>
                <span class="menu-label-text">Akun Peran Tunggal</span>
            </a>
        </div>
    </div>

    <div class="menu-group mt-2 d-lg-none">
        <div class="menu-header px-3"><i class="fa-solid fa-power-off me-1 text-danger"></i> SESI</div>
        <div class="px-3">
            <form method="POST" action="{{ route('logout') }}">
                @csrf
                <button type="submit" class="btn btn-outline-danger rounded-pill w-100 btn-sm fw-semibold">
                    <i class="fa-solid fa-right-from-bracket me-1"></i> Keluar dari Akun
                </button>
            </form>
        </div>
    </div>
@endsection

@section('bottom_nav')
    <a href="{{ route('admin.dashboard') }}" class="mobile-nav-item {{ request()->routeIs('admin.dashboard') ? 'active' : '' }}">
        <i class="fa-solid fa-chart-line"></i>
        <span>Beranda</span>
    </a>
    <a href="{{ route('admin.periode.index') }}" class="mobile-nav-item {{ request()->routeIs('admin.periode.*') ? 'active' : '' }}">
        <i class="fa-solid fa-calendar-check"></i>
        <span>Periode</span>
    </a>
    <a href="{{ route('admin.pelanggan.index') }}" class="mobile-nav-item {{ request()->routeIs('admin.pelanggan.*') ? 'active' : '' }}">
        <i class="fa-solid fa-users"></i>
        <span>Pelanggan</span>
    </a>
    <a href="{{ route('admin.tarif.index') }}" class="mobile-nav-item {{ request()->routeIs('admin.tarif.*') ? 'active' : '' }}">
        <i class="fa-solid fa-tags"></i>
        <span>Tarif</span>
    </a>
    <button type="button" class="mobile-nav-item" id="bottomNavMenuToggle" aria-label="Menu Lainnya">
        <i class="fa-solid fa-bars"></i>
        <span>Lainnya</span>
    </button>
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
