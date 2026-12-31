<!DOCTYPE html>
<html lang="id" data-bs-theme="{{ request()->cookie('tirtatama-theme', 'light') }}">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <meta name="csrf-token" content="{{ csrf_token() }}">
    <title>@yield('title', 'Beranda') | SiTirta - KP-SPAMS Tirta Tama</title>

    <link rel="icon" type="image/png" href="{{ asset('favicon.png') }}">
    <link rel="apple-touch-icon" href="{{ asset('images/logo-tirta-tama.png') }}">
    <link rel="manifest" href="{{ asset('manifest.json') }}">
    <meta name="theme-color" content="{{ request()->cookie('tirtatama-theme') === 'dark' ? '#09131f' : '#0959b8' }}" id="themeColorMeta">

    <script data-cfasync="false">
        (function () {
            try {
                var saved = localStorage.getItem('tirtatama-theme')
                    || (document.cookie.match(/(?:^|; )tirtatama-theme=([^;]*)/) || [])[1]
                    || 'light';
                document.documentElement.setAttribute('data-bs-theme', saved);
                document.documentElement.style.colorScheme = saved;
            } catch (e) {}
        })();
    </script>

    <link rel="preconnect" href="https://fonts.googleapis.com">
    <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
    <link href="https://fonts.googleapis.com/css2?family=Plus+Jakarta+Sans:wght@400;500;600;700;800&family=Roboto+Mono:wght@400;500;600;700&display=swap" rel="stylesheet">

    @if(file_exists(public_path('build/manifest.json')))
        @vite(['resources/css/vendor.css', 'resources/js/vendor.js'])
    @else
        <link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet">
        <link href="https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.5.1/css/all.min.css" rel="stylesheet">
    @endif

    <link href="{{ asset('css/kpspams-ui.css') }}?v={{ file_exists(public_path('css/kpspams-ui.css')) ? filemtime(public_path('css/kpspams-ui.css')) : '1' }}" rel="stylesheet">
    @stack('styles')
</head>
<body>
@php
    $hasSidebar = View::hasSection('sidebar') && !View::hasSection('no_sidebar');
    $hasBottomNav = View::hasSection('bottom_nav') && !View::hasSection('no_bottom_nav');
    $homeUrl = Auth::check()
        ? (Auth::user()->hasRole('admin') ? route('admin.dashboard') : (Auth::user()->hasRole('bendahara') ? route('bendahara.dashboard') : (Auth::user()->hasRole('pimpinan') ? route('pimpinan.dashboard') : url('/'))))
        : url('/');
    $userInitials = Auth::check()
        ? collect(explode(' ', trim(Auth::user()->name)))->filter()->map(fn ($p) => strtoupper(mb_substr($p, 0, 1)))->take(2)->implode('')
        : 'U';
@endphp

<div class="kp-shell">
    @if($hasSidebar)
        <aside class="kp-sidebar" id="kpSidebar">
            <a href="{{ $homeUrl }}" class="kp-sidebar-brand">
                <img src="{{ asset('images/logo-tirta-tama.png') }}" alt="Logo KP-SPAMS Tirta Tama" width="34" height="34" style="border-radius: 50%; object-fit: cover; flex-shrink: 0;">
                <div class="min-w-0">
                    <div class="kp-brand-title text-truncate">KP-SPAMS TIRTA TAMA</div>
                    <div class="kp-brand-sub text-truncate">@yield('brand_subtitle', 'Pencatatan & Penagihan')</div>
                </div>
            </a>

            <nav class="kp-sidebar-nav" aria-label="Menu Utama">
                @yield('sidebar')
            </nav>

            @auth
                <div class="kp-sidebar-footer">
                    <div class="kp-avatar">{{ $userInitials }}</div>
                    <div class="min-w-0 flex-grow-1">
                        <div class="fw-semibold text-truncate" style="font-size: 0.83rem; line-height: 1.2;">{{ Auth::user()->name }}</div>
                        <div class="text-truncate" style="font-size: 0.72rem; color: var(--kp-text-muted);">{{ Auth::user()->role?->label ?? 'Pengurus' }}</div>
                    </div>
                    <form method="POST" action="{{ route('logout') }}" class="m-0">
                        @csrf
                        <button type="submit" class="kp-icon-btn" title="Keluar" aria-label="Keluar">
                            <i class="fa-solid fa-arrow-right-from-bracket"></i>
                        </button>
                    </form>
                </div>
            @endauth
        </aside>
        <div class="kp-sidebar-backdrop" id="kpSidebarBackdrop"></div>
    @endif

    <div class="kp-main-wrap {{ !$hasSidebar ? 'no-sidebar' : '' }}">
        @if($hasSidebar)
            <header class="kp-topbar">
                <div class="d-flex align-items-center gap-2 min-w-0">
                    <button type="button" class="kp-icon-btn d-lg-none" id="kpMobileDrawerBtn" aria-label="Buka Menu">
                        <i class="fa-solid fa-bars"></i>
                    </button>
                    <nav class="kp-topbar-crumb min-w-0" aria-label="Breadcrumb">
                        <a href="{{ $homeUrl }}" class="kp-crumb-root text-decoration-none">Beranda</a>
                        <i class="fa-solid fa-chevron-right kp-crumb-sep"></i>
                        <span class="kp-crumb-current text-truncate">@yield('breadcrumb', 'Dashboard')</span>
                        @hasSection('role_badge')
                            <span class="kp-role-pill d-none d-sm-inline-flex ms-2">@yield('role_badge')</span>
                        @endif
                    </nav>
                </div>

                <div class="d-flex align-items-center gap-2 flex-shrink-0">
                    <span class="kp-status-live d-none d-xl-inline-flex me-1">
                        <span class="kp-status-dot"></span>
                        <span>Sistem Terkoneksi &middot; {{ now()->format('H:i') }} WIB</span>
                    </span>

                    @yield('topbar_actions')

                    <button type="button" class="kp-icon-btn" id="kpThemeToggle" title="Ganti Tema Terang / Gelap" aria-label="Ganti Tema">
                        <i class="fa-regular fa-moon" id="kpThemeIcon"></i>
                    </button>
                </div>
            </header>
        @else
            @yield('portal_header')
        @endif

        <main class="kp-content">
            @if($hasSidebar)
                <div class="kp-page-header">
                    <div class="min-w-0">
                        <h1 class="kp-page-heading">@yield('page_heading', 'Dashboard')</h1>
                        @hasSection('page_subtitle')
                            <p class="kp-page-subtitle mb-0">@yield('page_subtitle')</p>
                        @endif
                    </div>
                    @hasSection('page_cta')
                        <div class="kp-page-actions">
                            @yield('page_cta')
                        </div>
                    @endif
                </div>
            @endif

            @if(session('success'))
                <div class="alert alert-success alert-dismissible fade show py-2.5 px-3 small mb-3" style="border-radius: 10px;" role="alert">
                    <i class="fa-solid fa-circle-check me-2"></i>{{ session('success') }}
                    <button type="button" class="btn-close" data-bs-dismiss="alert" aria-label="Tutup"></button>
                </div>
            @endif
            @if(session('error'))
                <div class="alert alert-danger alert-dismissible fade show py-2.5 px-3 small mb-3" style="border-radius: 10px;" role="alert">
                    <i class="fa-solid fa-circle-exclamation me-2"></i>{{ session('error') }}
                    <button type="button" class="btn-close" data-bs-dismiss="alert" aria-label="Tutup"></button>
                </div>
            @endif
            @if($errors->any())
                <div class="alert alert-danger alert-dismissible fade show py-2.5 px-3 small mb-3" style="border-radius: 10px;" role="alert">
                    <div class="fw-semibold mb-1"><i class="fa-solid fa-triangle-exclamation me-1"></i>Periksa kembali isian formulir:</div>
                    <ul class="mb-0 ps-3">
                        @foreach($errors->all() as $errMsg)
                            <li>{{ $errMsg }}</li>
                        @endforeach
                    </ul>
                    <button type="button" class="btn-close" data-bs-dismiss="alert" aria-label="Tutup"></button>
                </div>
            @endif

            @yield('content')
        </main>
    </div>
</div>

@if($hasBottomNav)
    <nav class="kp-mobile-bottom-nav" aria-label="Navigasi Bawah">
        @yield('bottom_nav')
    </nav>
@endif

@stack('modals')

@if(!file_exists(public_path('build/manifest.json')))
    <script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/js/bootstrap.bundle.min.js"></script>
@endif

<script>
(function () {
    var root = document.documentElement;
    var themeBtn = document.getElementById('kpThemeToggle');
    var themeIcon = document.getElementById('kpThemeIcon');
    var themeMeta = document.getElementById('themeColorMeta');

    function syncTheme() {
        var dark = root.getAttribute('data-bs-theme') === 'dark';
        if (themeIcon) themeIcon.className = dark ? 'fa-regular fa-sun' : 'fa-regular fa-moon';
        if (themeMeta) themeMeta.setAttribute('content', dark ? '#0f172a' : '#2563eb');
    }
    syncTheme();

    if (themeBtn) {
        themeBtn.addEventListener('click', function () {
            var next = root.getAttribute('data-bs-theme') === 'dark' ? 'light' : 'dark';
            root.setAttribute('data-bs-theme', next);
            root.style.colorScheme = next;
            try {
                localStorage.setItem('tirtatama-theme', next);
                document.cookie = 'tirtatama-theme=' + next + ';path=/;max-age=31536000;SameSite=Lax';
            } catch (e) {}
            syncTheme();
        });
    }

    var sidebar = document.getElementById('kpSidebar');
    var backdrop = document.getElementById('kpSidebarBackdrop');
    var openBtn = document.getElementById('kpMobileDrawerBtn');
    var bottomMore = document.getElementById('kpBottomMoreBtn');

    function toggleDrawer(force) {
        if (!sidebar || !backdrop) return;
        var open = typeof force === 'boolean' ? force : !sidebar.classList.contains('open');
        sidebar.classList.toggle('open', open);
        backdrop.classList.toggle('show', open);
    }

    if (openBtn) openBtn.addEventListener('click', function () { toggleDrawer(true); });
    if (bottomMore) bottomMore.addEventListener('click', function () { toggleDrawer(true); });
    if (backdrop) backdrop.addEventListener('click', function () { toggleDrawer(false); });

    // Pastikan semua Bootstrap modal menjadi direct child <body> agar tidak pernah terjebak
    // stacking context ancestor (.row / .kp-card / transform) dan tertutupi backdrop gelap.
    function hoistModalsToBody() {
        document.querySelectorAll('.modal').forEach(function (modalEl) {
            if (modalEl.parentElement && modalEl.parentElement !== document.body && !modalEl.closest('form')) {
                document.body.appendChild(modalEl);
            }
        });
    }
    hoistModalsToBody();
    document.addEventListener('DOMContentLoaded', hoistModalsToBody);
    document.addEventListener('show.bs.modal', function (e) {
        var modalEl = e.target;
        if (modalEl && modalEl.parentElement && modalEl.parentElement !== document.body && !modalEl.closest('form')) {
            document.body.appendChild(modalEl);
        }
    }, true);
})();
</script>
@stack('scripts')
</body>
</html>
