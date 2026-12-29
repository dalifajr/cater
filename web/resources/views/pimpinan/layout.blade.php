@extends('layouts.app')

@section('brand_subtitle', 'Desa Tanjung Makmur')
@section('role_badge', 'Pimpinan (Ketua)')

@section('topbar_actions')
    @php
        $pimpUnreadNotifs = auth()->user()?->unreadNotifications()->take(6)->get() ?? collect();
        $pimpUnreadCount = auth()->user()?->unreadNotifications()->count() ?? 0;
    @endphp

    <button type="button" class="kp-search-trigger d-none d-md-inline-flex" data-bs-toggle="modal" data-bs-target="#quickSearchModal" title="Pencarian Cepat (Ctrl+K)" aria-label="Pencarian Cepat">
        <i class="fa-solid fa-magnifying-glass"></i>
        <span>Cari pelanggan...</span>
        <kbd>Ctrl K</kbd>
    </button>
    <button type="button" class="kp-icon-btn d-md-none" data-bs-toggle="modal" data-bs-target="#quickSearchModal" title="Pencarian Cepat" aria-label="Pencarian Cepat">
        <i class="fa-solid fa-magnifying-glass"></i>
    </button>

    {{-- Lonceng Notifikasi Pimpinan (Usulan Tarif, Setoran Parsial, & Permohonan Koreksi) --}}
    <div class="dropdown">
        <button class="kp-icon-btn" type="button" data-bs-toggle="dropdown" data-bs-auto-close="outside" aria-expanded="false" title="Notifikasi Pimpinan" aria-label="Notifikasi">
            <i class="fa-regular fa-bell"></i>
            @if($pimpUnreadCount > 0)
                <span class="kp-bell-badge">{{ $pimpUnreadCount > 99 ? '99+' : $pimpUnreadCount }}</span>
            @endif
        </button>
        <div class="dropdown-menu dropdown-menu-end mt-2 p-0" style="min-width: 320px; max-width: 360px;">
            <div class="d-flex align-items-center justify-content-between px-3 py-2.5 border-bottom" style="border-color: var(--kp-border) !important;">
                <span class="fw-bold small">Notifikasi Pimpinan</span>
                @if($pimpUnreadCount > 0)
                    <span class="kp-pill kp-pill-primary">{{ $pimpUnreadCount }} Baru</span>
                @endif
            </div>
            <div class="p-2" style="max-height: 310px; overflow-y: auto;">
                @forelse($pimpUnreadNotifs as $notif)
                    <a href="{{ $notif->data['action_url'] ?? route('pimpinan.audit.index') }}" class="d-block kp-sub-box mb-2 text-decoration-none">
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
                @if($pimpUnreadCount > 0)
                    <form method="POST" action="{{ route('pimpinan.notifications.read-all') }}" class="m-0">
                        @csrf
                        <button type="submit" class="btn btn-link btn-sm p-0 text-decoration-none small" style="color: var(--kp-text-muted);">Tandai dibaca</button>
                    </form>
                @endif
                <a href="{{ route('pimpinan.audit.index') }}" class="btn btn-kp-primary btn-sm ms-auto py-1 px-2.5" style="font-size: 0.76rem;">Koreksi &amp; Audit</a>
            </div>
        </div>
    </div>
@endsection

@section('sidebar')
    @php
        $pendingTarifCount = \App\Models\VersiTarif::where('status', 'menunggu_persetujuan')->count();
        $pendingAuditCount = \App\Models\JejakKoreksi::where('status', 'menunggu')->count();
    @endphp
    <div class="kp-nav-divider">Ringkasan</div>
    <a href="{{ route('pimpinan.dashboard') }}" class="kp-nav-link {{ request()->routeIs('pimpinan.dashboard') ? 'active' : '' }}">
        <i class="fa-solid fa-house"></i>
        <span>Dashboard Eksekutif</span>
    </a>

    <div class="kp-nav-divider">Pengawasan &amp; Laporan</div>
    <a href="{{ route('pimpinan.tarif.index') }}" class="kp-nav-link {{ request()->routeIs('pimpinan.tarif.*') ? 'active' : '' }}">
        <i class="fa-regular fa-circle-check"></i>
        <span>Persetujuan Tarif</span>
        @if($pendingTarifCount > 0)
            <span class="kp-nav-badge is-alert">{{ $pendingTarifCount }}</span>
        @endif
    </a>
    <a href="{{ route('pimpinan.audit.index') }}" class="kp-nav-link {{ request()->routeIs('pimpinan.audit.*') ? 'active' : '' }}">
        <i class="fa-solid fa-shield-halved"></i>
        <span>Koreksi &amp; Audit</span>
        @if($pendingAuditCount > 0)
            <span class="kp-nav-badge is-alert">{{ $pendingAuditCount }}</span>
        @endif
    </a>
    <a href="{{ route('pimpinan.laporan.index') }}" class="kp-nav-link {{ request()->routeIs('pimpinan.laporan.*') ? 'active' : '' }}">
        <i class="fa-solid fa-chart-column"></i>
        <span>Laporan Strategis</span>
    </a>
@endsection

@section('bottom_nav')
    <a href="{{ route('pimpinan.dashboard') }}" class="kp-mob-item {{ request()->routeIs('pimpinan.dashboard') ? 'active' : '' }}">
        <i class="fa-solid fa-house"></i><span>Beranda</span>
    </a>
    <a href="{{ route('pimpinan.tarif.index') }}" class="kp-mob-item {{ request()->routeIs('pimpinan.tarif.*') ? 'active' : '' }}">
        <i class="fa-regular fa-circle-check"></i><span>Tarif</span>
    </a>
    <a href="{{ route('pimpinan.audit.index') }}" class="kp-mob-item {{ request()->routeIs('pimpinan.audit.*') ? 'active' : '' }}">
        <i class="fa-solid fa-shield-halved"></i><span>Audit</span>
    </a>
    <a href="{{ route('pimpinan.laporan.index') }}" class="kp-mob-item {{ request()->routeIs('pimpinan.laporan.*') ? 'active' : '' }}">
        <i class="fa-solid fa-chart-column"></i><span>Laporan</span>
    </a>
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
                            return '<div class="d-flex justify-content-between align-items-center kp-sub-box mb-2">' +
                                '<span><strong class="font-mono-tabular me-2" style="color:var(--kp-primary)">' + p.nomor_id_pelanggan + '</strong>' + p.nama_lengkap + '</span>' +
                                '<span class="kp-pill kp-pill-success">' + p.status + '</span></div>';
                        }).join('');
                    });
            }, 220);
        });
    }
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
