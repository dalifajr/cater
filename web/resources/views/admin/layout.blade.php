@extends('layouts.app')

@section('brand_subtitle', 'Desa Tanjung Makmur')
@section('role_badge', 'Admin • Unit Tata Usaha')

@section('topbar_actions')
    @php
        $adminUnreadNotifs = auth()->user()?->unreadNotifications()->take(6)->get() ?? collect();
        $adminUnreadCount = auth()->user()?->unreadNotifications()->count() ?? 0;
    @endphp

    <button type="button" class="kp-search-trigger d-none d-md-inline-flex" data-bs-toggle="modal" data-bs-target="#quickSearchModal" title="Pencarian Cepat (Ctrl+K)" aria-label="Pencarian Cepat">
        <i class="fa-solid fa-magnifying-glass"></i>
        <span>Cari pelanggan...</span>
        <kbd>Ctrl K</kbd>
    </button>
    <button type="button" class="kp-icon-btn d-md-none" data-bs-toggle="modal" data-bs-target="#quickSearchModal" title="Pencarian Cepat" aria-label="Pencarian Cepat">
        <i class="fa-solid fa-magnifying-glass"></i>
    </button>

    {{-- Notification Bell (Laporan Salah Catat Cater) --}}
    <div class="dropdown">
        <button class="kp-icon-btn" type="button" data-bs-toggle="dropdown" data-bs-auto-close="outside" aria-expanded="false" title="Notifikasi Admin" aria-label="Notifikasi">
            <i class="fa-regular fa-bell"></i>
            @if($adminUnreadCount > 0)
                <span class="kp-bell-badge">{{ $adminUnreadCount > 99 ? '99+' : $adminUnreadCount }}</span>
            @endif
        </button>
        <div class="dropdown-menu dropdown-menu-end mt-2 p-0" style="min-width: 320px; max-width: 360px;">
            <div class="d-flex align-items-center justify-content-between px-3 py-2.5 border-bottom" style="border-color: var(--kp-border) !important;">
                <span class="fw-bold small">Notifikasi Admin</span>
                @if($adminUnreadCount > 0)
                    <span class="kp-pill kp-pill-primary">{{ $adminUnreadCount }} Baru</span>
                @endif
            </div>
            <div class="p-2" style="max-height: 310px; overflow-y: auto;">
                @forelse($adminUnreadNotifs as $notif)
                    <a href="{{ $notif->data['action_url'] ?? route('admin.koreksi.index') }}" class="d-block kp-sub-box mb-2 text-decoration-none">
                        <div class="fw-semibold small" style="color: var(--kp-text);">{{ $notif->data['title'] ?? 'Notifikasi' }}</div>
                        <div class="small mt-1" style="color: var(--kp-text-secondary); font-size: 0.78rem;">{{ $notif->data['message'] ?? '' }}</div>
                        <div class="mt-1" style="color: var(--kp-text-muted); font-size: 0.7rem;">{{ $notif->created_at?->diffForHumans() }}</div>
                    </a>
                @empty
                    <div class="text-center py-4 small" style="color: var(--kp-text-muted);">
                        <i class="fa-regular fa-circle-check text-success d-block mb-1"></i>
                        Tidak ada notifikasi baru.
                    </div>
                @endforelse
            </div>
            <div class="d-flex align-items-center justify-content-between px-3 py-2 border-top" style="border-color: var(--kp-border) !important;">
                @if($adminUnreadCount > 0)
                    <form method="POST" action="{{ route('admin.notifications.read-all') }}" class="m-0">
                        @csrf
                        <button type="submit" class="btn btn-link btn-sm p-0 text-decoration-none small" style="color: var(--kp-text-muted);">Tandai dibaca</button>
                    </form>
                @endif
                <a href="{{ route('admin.koreksi.index') }}" class="btn btn-kp-primary btn-sm ms-auto py-1 px-2.5" style="font-size: 0.76rem;">Lihat Laporan</a>
            </div>
        </div>
    </div>
@endsection

@section('sidebar')
    @php
        $pendingKoreksiCount = \App\Models\JejakKoreksi::where('entitas_tipe', 'pembacaan_meter')->where('status', 'menunggu')->count();
    @endphp
    <div class="kp-nav-divider">Ringkasan</div>
    <a href="{{ route('admin.dashboard') }}" class="kp-nav-link {{ request()->routeIs('admin.dashboard') ? 'active' : '' }}">
        <i class="fa-solid fa-house"></i>
        <span>Dashboard Admin</span>
    </a>

    <div class="kp-nav-divider">Data Master</div>
    <a href="{{ route('admin.pelanggan.index') }}" class="kp-nav-link {{ request()->routeIs('admin.pelanggan.*') ? 'active' : '' }}">
        <i class="fa-solid fa-users"></i>
        <span>Data Pelanggan</span>
    </a>
    <a href="{{ route('admin.tarif.index') }}" class="kp-nav-link {{ request()->routeIs('admin.tarif.*') ? 'active' : '' }}">
        <i class="fa-solid fa-tag"></i>
        <span>Golongan &amp; Tarif</span>
    </a>
    <a href="{{ route('admin.jalur.index') }}" class="kp-nav-link {{ request()->routeIs('admin.jalur.*') ? 'active' : '' }}">
        <i class="fa-solid fa-arrows-left-right"></i>
        <span>Jalur &amp; Penugasan</span>
    </a>
    <a href="{{ route('admin.users.index') }}" class="kp-nav-link {{ request()->routeIs('admin.users.*') ? 'active' : '' }}">
        <i class="fa-solid fa-user-group"></i>
        <span>Akun &amp; Peran</span>
    </a>

    <div class="kp-nav-divider">Operasional</div>
    <a href="{{ route('admin.periode.index') }}" class="kp-nav-link {{ request()->routeIs('admin.periode.*') ? 'active' : '' }}">
        <i class="fa-regular fa-calendar-check"></i>
        <span>Periode Catat Meter</span>
    </a>
    <a href="{{ route('admin.koreksi.index') }}" class="kp-nav-link {{ request()->routeIs('admin.koreksi.*') ? 'active' : '' }}">
        <i class="fa-solid fa-triangle-exclamation"></i>
        <span>Laporan Salah Catat</span>
        @if($pendingKoreksiCount > 0)
            <span class="kp-nav-badge is-alert">{{ $pendingKoreksiCount }}</span>
        @endif
    </a>
    <a href="{{ route('admin.sistem.index') }}" class="kp-nav-link {{ request()->routeIs('admin.sistem.*') ? 'active' : '' }}">
        <i class="fa-solid fa-server"></i>
        <span>Sistem &amp; Backup</span>
    </a>
@endsection

@section('bottom_nav')
    <a href="{{ route('admin.dashboard') }}" class="kp-mob-item {{ request()->routeIs('admin.dashboard') ? 'active' : '' }}">
        <i class="fa-solid fa-house"></i>
        <span>Beranda</span>
    </a>
    <a href="{{ route('admin.pelanggan.index') }}" class="kp-mob-item {{ request()->routeIs('admin.pelanggan.*') ? 'active' : '' }}">
        <i class="fa-solid fa-users"></i>
        <span>Pelanggan</span>
    </a>
    <a href="{{ route('admin.periode.index') }}" class="kp-mob-item {{ request()->routeIs('admin.periode.*') ? 'active' : '' }}">
        <i class="fa-regular fa-calendar-check"></i>
        <span>Periode</span>
    </a>
    <a href="{{ route('admin.koreksi.index') }}" class="kp-mob-item {{ request()->routeIs('admin.koreksi.*') ? 'active' : '' }}">
        <i class="fa-solid fa-triangle-exclamation"></i>
        <span>Koreksi</span>
    </a>
    <button type="button" class="kp-mob-item" id="kpBottomMoreBtn" aria-label="Menu">
        <i class="fa-solid fa-bars"></i>
        <span>Menu</span>
    </button>
@endsection

@push('scripts')
<div class="modal fade" id="quickSearchModal" tabindex="-1" aria-hidden="true">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content p-3">
            <div class="modal-header border-0 pb-2">
                <h5 class="modal-title fw-bold small"><i class="fa-solid fa-magnifying-glass me-2" style="color: var(--kp-primary);"></i>Pencarian Cepat Pelanggan (Ctrl+K)</h5>
                <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Tutup"></button>
            </div>
            <div class="modal-body pt-0">
                <input type="text" id="quickSearchInput" class="form-control kp-input mb-3" placeholder="Ketik ID 6 digit (010001) atau nama pelanggan...">
                <div id="quickSearchResults" class="small" style="color: var(--kp-text-muted);">Ketik minimal 2 karakter...</div>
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
                window.bootstrap.Modal.getOrCreateInstance(modalEl).show();
                setTimeout(function () { document.getElementById('quickSearchInput')?.focus(); }, 180);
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
                            return '<a href="{{ route("admin.pelanggan.index") }}?q=' + encodeURIComponent(p.nomor_id_pelanggan) + '" class="d-flex justify-content-between align-items-center kp-sub-box mb-2 text-decoration-none" style="color:var(--kp-text)">' +
                                '<span><strong class="font-mono-tabular me-2" style="color:var(--kp-primary)">' + p.nomor_id_pelanggan + '</strong>' + p.nama_lengkap + '</span>' +
                                '<span class="kp-pill kp-pill-success">' + p.status + '</span></a>';
                        }).join('');
                    });
            }, 220);
        });
    }

    // Delegated click handler untuk baris tabel & kartu yang dapat diklik langsung
    document.addEventListener('click', function (e) {
        var interactive = e.target.closest('a, button, input, select, textarea, form, label, [data-no-row-click]');
        if (interactive) return;
        var target = e.target.closest('[data-href]');
        if (target && target.dataset.href) {
            window.location.href = target.dataset.href;
        }
    });
})();
</script>
@endpush
