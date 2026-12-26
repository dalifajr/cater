<!DOCTYPE html>
<html lang="id" data-bs-theme="{{ request()->cookie('tirtatama-theme', 'light') }}">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <meta name="csrf-token" content="{{ csrf_token() }}">
    <title>@yield('title', 'Beranda') — {{ config('app.name', 'KP-SPAMS Tirta Tama') }}</title>

    {{-- PWA Manifest & Theme Meta --}}
    <link rel="manifest" href="{{ asset('manifest.json') }}">
    <meta name="theme-color" content="{{ request()->cookie('tirtatama-theme') === 'dark' ? '#141218' : '#65558f' }}" id="themeColorMeta">
    <meta name="mobile-web-app-capable" content="yes">
    <meta name="apple-mobile-web-app-capable" content="yes">

    {{-- Synchronous Zero-Blink Material You Dynamic Theme Engine (diambil dari bot_tele_jualan) --}}
    <script data-cfasync="false">
        (function () {
            try {
                var savedTheme = localStorage.getItem('tirtatama-theme')
                    || (document.cookie.match(/(?:^|; )tirtatama-theme=([^;]*)/) || [])[1]
                    || 'light';
                document.documentElement.setAttribute('data-bs-theme', savedTheme);
                document.documentElement.style.colorScheme = savedTheme;
                if (localStorage.getItem('tirtatama-motion') === 'reduced') {
                    document.documentElement.setAttribute('data-motion', 'reduced');
                }
                if (window.innerWidth >= 992 && localStorage.getItem('tirtatama-sidebar-collapsed') === 'true') {
                    document.documentElement.classList.add('m3-sidebar-collapsed', 'm3-sidebar-no-anim');
                }
                if (!document.cookie.includes('tirtatama-theme=' + savedTheme)) {
                    document.cookie = 'tirtatama-theme=' + savedTheme + ';path=/;max-age=31536000;SameSite=Lax';
                }

                window.hexToHsl = function (hex) {
                    var c = hex.replace('#', '');
                    if (c.length === 3) c = c[0] + c[0] + c[1] + c[1] + c[2] + c[2];
                    var r = parseInt(c.substring(0, 2), 16) / 255;
                    var g = parseInt(c.substring(2, 4), 16) / 255;
                    var b = parseInt(c.substring(4, 6), 16) / 255;
                    var max = Math.max(r, g, b), min = Math.min(r, g, b);
                    var h, s, l = (max + min) / 2;
                    if (max === min) {
                        h = s = 0;
                    } else {
                        var d = max - min;
                        s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
                        switch (max) {
                            case r: h = (g - b) / d + (g < b ? 6 : 0); break;
                            case g: h = (b - r) / d + 2; break;
                            case b: h = (r - g) / d + 4; break;
                        }
                        h /= 6;
                    }
                    return { h: Math.round(h * 360), s: Math.round(s * 100), l: Math.round(l * 100) };
                };

                window.applyMaterialYouTheme = function (hexColor, isDark) {
                    if (!hexColor || !/^#([a-fA-F0-9]{6}|[a-fA-F0-9]{3})$/.test(hexColor)) return;
                    var c = hexColor.length === 4
                        ? '#' + hexColor[1] + hexColor[1] + hexColor[2] + hexColor[2] + hexColor[3] + hexColor[3]
                        : hexColor;
                    window.__m3ActivePalette = c;
                    var r = parseInt(c.slice(1, 3), 16);
                    var g = parseInt(c.slice(3, 5), 16);
                    var b = parseInt(c.slice(5, 7), 16);
                    var hsl = window.hexToHsl(c);
                    var h = hsl.h;
                    var root = document.documentElement;
                    if (typeof isDark === 'undefined') {
                        isDark = root.getAttribute('data-bs-theme') === 'dark';
                    }
                    var luminance = (0.299 * r + 0.587 * g + 0.114 * b) / 255;
                    var onPrimary = luminance > 0.62 ? '#111318' : '#ffffff';

                    root.style.setProperty('--primary', c);
                    root.style.setProperty('--primary-color', c);
                    root.style.setProperty('--on-primary', onPrimary);
                    root.style.setProperty('--bs-primary', c);
                    root.style.setProperty('--primary-rgb', r + ', ' + g + ', ' + b);
                    root.style.setProperty('--bs-primary-rgb', r + ', ' + g + ', ' + b);
                    var tertH = (h + 50) % 360;

                    if (isDark) {
                        var bgVal = 'hsl(' + h + ', 18%, 8.5%)';
                        var cardBg = 'hsl(' + h + ', 18%, 11.5%)';
                        var onSurface = 'hsl(' + h + ', 22%, 92%)';
                        var primaryInk = 'hsl(' + h + ', ' + Math.min(85, Math.max(62, hsl.s || 70)) + '%, ' + Math.min(78, Math.max(68, hsl.l + 24)) + '%)';
                        root.style.setProperty('--primary-ink', primaryInk);
                        root.style.setProperty('--bs-link-color', primaryInk);
                        root.style.setProperty('--primary-container', 'hsl(' + h + ', 52%, 28%)');
                        root.style.setProperty('--on-primary-container', 'hsl(' + h + ', 85%, 92%)');
                        root.style.setProperty('--secondary-container', 'hsl(' + h + ', 26%, 22%)');
                        root.style.setProperty('--on-secondary-container', 'hsl(' + h + ', 35%, 90%)');
                        root.style.setProperty('--tertiary-container', 'hsl(' + tertH + ', 48%, 26%)');
                        root.style.setProperty('--on-tertiary-container', 'hsl(' + tertH + ', 85%, 92%)');
                        root.style.setProperty('--background', bgVal);
                        root.style.setProperty('--surface', bgVal);
                        root.style.setProperty('--surface-bg', bgVal);
                        root.style.setProperty('--surface-container-lowest', 'hsl(' + h + ', 18%, 6.5%)');
                        root.style.setProperty('--surface-container-low', cardBg);
                        root.style.setProperty('--surface-container', 'hsl(' + h + ', 18%, 14%)');
                        root.style.setProperty('--surface-container-high', 'hsl(' + h + ', 18%, 17.5%)');
                        root.style.setProperty('--surface-container-highest', 'hsl(' + h + ', 18%, 21.5%)');
                        root.style.setProperty('--outline-variant', 'hsl(' + h + ', 12%, 27%)');
                        root.style.setProperty('--on-surface', onSurface);
                        root.style.setProperty('--on-surface-variant', 'hsl(' + h + ', 18%, 78%)');
                        root.style.setProperty('--bs-body-bg', bgVal);
                        root.style.setProperty('--bs-body-color', onSurface);
                        root.style.setProperty('--bs-card-bg', cardBg);
                        root.style.setProperty('--bs-border-color', 'hsl(' + h + ', 12%, 27%)');
                    } else {
                        var bgVal = 'hsl(' + h + ', 36%, 96.8%)';
                        var onSurface = 'hsl(' + h + ', 30%, 12%)';
                        root.style.setProperty('--primary-ink', c);
                        root.style.setProperty('--bs-link-color', c);
                        root.style.setProperty('--primary-container', 'hsl(' + h + ', 72%, 91%)');
                        root.style.setProperty('--on-primary-container', 'hsl(' + h + ', 82%, 20%)');
                        root.style.setProperty('--secondary-container', 'hsl(' + h + ', 44%, 90%)');
                        root.style.setProperty('--on-secondary-container', 'hsl(' + h + ', 52%, 17%)');
                        root.style.setProperty('--tertiary-container', 'hsl(' + tertH + ', 65%, 90%)');
                        root.style.setProperty('--on-tertiary-container', 'hsl(' + tertH + ', 85%, 16%)');
                        root.style.setProperty('--background', bgVal);
                        root.style.setProperty('--surface', bgVal);
                        root.style.setProperty('--surface-bg', bgVal);
                        root.style.setProperty('--surface-container-lowest', '#ffffff');
                        root.style.setProperty('--surface-container-low', 'hsl(' + h + ', 32%, 94.6%)');
                        root.style.setProperty('--surface-container', 'hsl(' + h + ', 30%, 91.8%)');
                        root.style.setProperty('--surface-container-high', 'hsl(' + h + ', 28%, 88.2%)');
                        root.style.setProperty('--surface-container-highest', 'hsl(' + h + ', 26%, 84.5%)');
                        root.style.setProperty('--outline-variant', 'hsl(' + h + ', 20%, 82%)');
                        root.style.setProperty('--on-surface', onSurface);
                        root.style.setProperty('--on-surface-variant', 'hsl(' + h + ', 18%, 32%)');
                        root.style.setProperty('--bs-body-bg', bgVal);
                        root.style.setProperty('--bs-body-color', onSurface);
                        root.style.setProperty('--bs-card-bg', '#ffffff');
                        root.style.setProperty('--bs-border-color', 'hsl(' + h + ', 20%, 82%)');
                    }
                };

                var userPalette = localStorage.getItem('tirtatama-palette');
                if (userPalette) {
                    window.applyMaterialYouTheme(userPalette, savedTheme === 'dark');
                }
            } catch (e) {}
        })();
    </script>

    {{-- Google Fonts: Poppins & Roboto Mono (Persis bot_tele_jualan) --}}
    <link rel="preconnect" href="https://fonts.googleapis.com">
    <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
    <link href="https://fonts.googleapis.com/css2?family=Poppins:ital,wght@0,300;0,400;0,500;0,600;0,700;0,800;1,400&family=Roboto+Mono:wght@400;500;600&display=swap" rel="stylesheet">

    {{-- Local Vite Vendor Bundle (ARM64 & x86_64 safe) dengan fallback CDN --}}
    @if(file_exists(public_path('build/manifest.json')))
        @vite(['resources/css/vendor.css', 'resources/js/vendor.js'])
    @else
        <link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet">
        <link href="https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.5.1/css/all.min.css" rel="stylesheet">
        <script src="https://cdn.jsdelivr.net/npm/sweetalert2@11"></script>
    @endif

    {{-- Raw Flat Material You CSS (diambil dari bot_tele_jualan/web/public/css/app.css) + Bridge KP-SPAMS --}}
    <link href="{{ asset('css/app.css') }}?v={{ file_exists(public_path('css/app.css')) ? filemtime(public_path('css/app.css')) : '1' }}" rel="stylesheet">
    <link href="{{ asset('css/kpspams-bridge.css') }}?v={{ file_exists(public_path('css/kpspams-bridge.css')) ? filemtime(public_path('css/kpspams-bridge.css')) : '1' }}" rel="stylesheet">
    @stack('styles')
</head>
<body>
@php
    $hasSidebar = View::hasSection('sidebar') && !View::hasSection('no_sidebar');
    $hasBottomNav = View::hasSection('bottom_nav') && !View::hasSection('no_bottom_nav');
    $homeUrl = Auth::check()
        ? (Auth::user()->hasRole('admin') ? route('admin.dashboard') : (Auth::user()->hasRole('bendahara') ? route('bendahara.dashboard') : (Auth::user()->hasRole('pimpinan') ? route('pimpinan.dashboard') : url('/'))))
        : url('/');
@endphp

{{-- Top Platform Navbar (Persis pcc-platform-bar bot_tele_jualan) --}}
<nav class="navbar navbar-expand fixed-top px-3 px-md-4 pcc-platform-bar {{ !$hasSidebar ? 'm3-navbar-full' : '' }}" style="z-index: 1030;">
    @if($hasSidebar)
        <button type="button"
                id="desktopSidebarToggle"
                class="btn btn-link link-body-emphasis m3-icon-btn m3-sidebar-toggle-btn d-none d-lg-inline-flex me-2"
                aria-controls="sidebar"
                aria-expanded="true"
                title="Ciutkan / perluas sidebar (Ctrl+B)"
                aria-label="Ciutkan atau perluas sidebar">
            <svg class="m3-sidebar-toggle-svg" width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">
                <rect x="3" y="4" width="18" height="16" rx="3.5"></rect>
                <line class="m3-sb-divider" x1="9" y1="4" x2="9" y2="20"></line>
                <path class="m3-sb-chevron" d="M14.5 9.5L12 12l2.5 2.5"></path>
            </svg>
        </button>
    @endif

    {{-- Brand di Topbar: tampil selalu jika tanpa sidebar, atau di mobile (< 992px) saat ada sidebar --}}
    <div class="d-flex align-items-center gap-2 {{ $hasSidebar ? 'd-lg-none' : '' }}">
        <a href="{{ $homeUrl }}" class="navbar-brand d-flex align-items-center gap-2 m-0 text-decoration-none" style="font-size: 0.95rem;">
            <span class="m3-brand-badge" style="width: 32px; height: 32px; border-radius: 10px; font-size: 0.92rem;">
                <i class="fa-solid fa-droplet"></i>
            </span>
            <span class="fw-bold" style="color: var(--on-surface); letter-spacing: -0.01em;">
                KP-SPAMS Tirta Tama
            </span>
        </a>
    </div>

    <div class="ms-auto d-flex align-items-center gap-1">
        @yield('topbar_actions')

        {{-- Pemilih Warna Material You (Dynamic Palette) --}}
        <div class="dropdown">
            <button class="btn btn-link link-body-emphasis m3-icon-btn" type="button" data-bs-toggle="dropdown" aria-expanded="false" title="Tema Warna Material You" aria-label="Pilih Warna Tema">
                <i class="fa-solid fa-palette" style="font-size: 0.92rem;"></i>
            </button>
            <div class="dropdown-menu dropdown-menu-end border p-3 mt-2" style="border-radius: var(--radius-md); min-width: 210px; background: var(--surface-container-low); border-color: var(--outline-variant) !important;">
                <div class="small fw-bold mb-2" style="color: var(--on-surface);">Warna Material You</div>
                <div class="d-flex align-items-center gap-2 flex-wrap">
                    <button type="button" class="m3-palette-swatch" data-palette="#65558f" style="background:#65558f;" title="Expressive Lavender (Default)"></button>
                    <button type="button" class="m3-palette-swatch" data-palette="#0b57d0" style="background:#0b57d0;" title="Ocean Blue"></button>
                    <button type="button" class="m3-palette-swatch" data-palette="#146c2e" style="background:#146c2e;" title="Forest Emerald"></button>
                    <button type="button" class="m3-palette-swatch" data-palette="#006a6a" style="background:#006a6a;" title="Water Teal"></button>
                    <button type="button" class="m3-palette-swatch" data-palette="#9c4146" style="background:#9c4146;" title="Warm Terracotta"></button>
                </div>
            </div>
        </div>

        {{-- Toggle Tema Terang / Gelap --}}
        <button class="btn btn-link link-body-emphasis m3-icon-btn me-1" id="themeToggle" title="Ganti Tema Terang / Gelap" aria-label="Ganti Tema">
            <i class="fa-solid fa-moon" style="font-size: 0.95rem;" id="themeIcon"></i>
        </button>

        {{-- Avatar Pengguna Desktop (>= 992px) --}}
        @auth
            <div class="dropdown d-none d-lg-block ms-1">
                <button class="m3-user-avatar-btn" type="button" data-bs-toggle="dropdown" aria-expanded="false" title="{{ Auth::user()->name }}">
                    <div class="m3-user-avatar-img">
                        {{ strtoupper(substr(Auth::user()->name ?? Auth::user()->username ?? 'U', 0, 1)) }}
                    </div>
                    <i class="fa-solid fa-chevron-down" style="font-size: 0.72rem; color: var(--on-surface-variant);"></i>
                </button>
                <ul class="dropdown-menu dropdown-menu-end border mt-2" style="border-radius: var(--radius-md); min-width: 230px; background: var(--surface-container-low); border-color: var(--outline-variant) !important;">
                    <li class="px-3 py-2 border-bottom" style="border-color: var(--outline-variant) !important;">
                        <div class="fw-bold text-truncate" style="color: var(--on-surface);">{{ Auth::user()->name }}</div>
                        <small class="text-muted text-truncate d-block">{{ Auth::user()->role?->label ?? 'Pengurus' }} &middot; @{{ Auth::user()->username }}</small>
                    </li>
                    <li><a class="dropdown-item py-2" href="{{ url('/') }}"><i class="fa-solid fa-globe me-2 text-primary"></i>Portal Pelanggan</a></li>
                    <li><hr class="dropdown-divider" style="border-color: var(--outline-variant);"></li>
                    <li>
                        <form action="{{ route('logout') }}" method="POST" class="m-0">
                            @csrf
                            <button type="submit" class="dropdown-item text-danger py-2">
                                <i class="fa-solid fa-right-from-bracket me-2"></i>Keluar dari akun
                            </button>
                        </form>
                    </li>
                </ul>
            </div>
        @else
            @unless(request()->routeIs('login'))
                <a href="{{ route('login') }}" class="btn btn-sm btn-primary rounded-pill px-3 d-none d-lg-flex align-items-center gap-1.5 ms-1">
                    <i class="fa-solid fa-right-to-bracket"></i> <span>Login Pengurus</span>
                </a>
            @endunless
        @endauth
    </div>
</nav>

<div class="app-container" id="m3AppContainer">
    <script data-cfasync="false">
        try {
            if (document.documentElement.classList.contains('m3-sidebar-collapsed')) {
                document.getElementById('m3AppContainer').classList.add('sidebar-collapsed');
            }
        } catch (e) {}
    </script>

    @if($hasSidebar)
        <div id="sidebar" class="sidebar" style="z-index: 1040; overflow-y: auto; overscroll-behavior: contain; scrollbar-width: none; -ms-overflow-style: none;">
            {{-- Mobile Bottom Sheet Header --}}
            <div class="sheet-header-mobile d-lg-none sticky-top pt-1 pb-2 border-bottom" style="background: var(--surface-container-low); border-top-left-radius: var(--radius-xl); border-top-right-radius: var(--radius-xl); z-index: 10;">
                <div class="sheet-handle-area" id="sheetHandleArea">
                    <div class="sheet-handle-bar"></div>
                </div>
                <div class="d-flex align-items-center gap-2.5 px-3 pb-2 pt-0.5">
                    @auth
                        <div class="user-avatar rounded-circle d-flex align-items-center justify-content-center fw-bold" style="width: 38px; height: 38px; flex-shrink: 0; background: var(--primary); color: var(--on-primary);">
                            {{ strtoupper(substr(Auth::user()->name ?? 'U', 0, 1)) }}
                        </div>
                        <div class="d-flex flex-column text-truncate min-w-0 flex-grow-1" style="line-height: 1.2;">
                            <span class="fw-bold text-body text-truncate" style="font-size: 0.9rem;">{{ Auth::user()->name }}</span>
                            <small class="text-secondary text-truncate" style="font-size: 0.72rem;">{{ Auth::user()->role?->label ?? 'Pengurus' }}</small>
                        </div>
                    @endauth
                    <button type="button" class="btn btn-sm btn-icon btn-tonal rounded-pill text-secondary flex-shrink-0" id="sidebarCloseBtn" aria-label="Tutup" style="width: 38px; height: 38px; display: flex; align-items: center; justify-content: center; padding: 0;">
                        <i class="fa-solid fa-xmark" style="font-size: 0.9rem;"></i>
                    </button>
                </div>
            </div>

            {{-- Desktop Sticky Brand Header --}}
            <div class="m3-desktop-sidebar-top d-none d-lg-block sticky-top" style="position: sticky; top: 0; z-index: 10; background: var(--surface-container-low); padding-bottom: 4px;">
                <a href="{{ $homeUrl }}" class="m3-brand-header" data-rail-tooltip="KP-SPAMS Tirta Tama">
                    <span class="m3-brand-badge"><i class="fa-solid fa-droplet"></i></span>
                    <div class="m3-brand-text">
                        <span class="m3-brand-title">Tirta Tama</span>
                        <span class="m3-brand-subtitle">KP-SPAMS Desa</span>
                    </div>
                </a>
            </div>

            <div class="py-2">
                @yield('sidebar')
            </div>
        </div>
    @endif

    {{-- Main Content --}}
    <main id="m3MainContent" class="main-content position-relative" @if(!$hasSidebar) style="margin-left: 0 !important;" @endif>
        <div class="main-background"></div>
        <div class="container-fluid position-relative px-3 px-md-4 pb-4 pt-3 pt-md-4">
            @if(session('success'))
                <div class="alert alert-success alert-dismissible fade show m3-global-flash-alert" role="alert">
                    <i class="fa-solid fa-circle-check me-2"></i>{{ session('success') }}
                    <button type="button" class="btn-close" data-bs-dismiss="alert" aria-label="Tutup"></button>
                </div>
            @endif
            @if(session('error'))
                <div class="alert alert-danger alert-dismissible fade show m3-global-flash-alert" role="alert">
                    <i class="fa-solid fa-circle-exclamation me-2"></i>{{ session('error') }}
                    <button type="button" class="btn-close" data-bs-dismiss="alert" aria-label="Tutup"></button>
                </div>
            @endif
            @if($errors->any())
                <div class="alert alert-danger alert-dismissible fade show" role="alert">
                    <div class="d-flex align-items-start gap-2">
                        <i class="fa-solid fa-triangle-exclamation mt-1"></i>
                        <div class="small">
                            <div class="fw-bold mb-1">Periksa kembali isian formulir:</div>
                            <ul class="mb-0 ps-3">
                                @foreach($errors->all() as $errMsg)
                                    <li>{{ $errMsg }}</li>
                                @endforeach
                            </ul>
                        </div>
                    </div>
                    <button type="button" class="btn-close" data-bs-dismiss="alert" aria-label="Tutup"></button>
                </div>
            @endif

            @yield('content')
        </div>
    </main>

    @if($hasSidebar)
        <div class="sidebar-overlay" id="sidebarOverlay"></div>
    @endif
</div>

{{-- Mobile Bottom Navigation Bar (Persis bot_tele_jualan) --}}
@if($hasBottomNav)
    <div class="mobile-bottom-wrapper d-lg-none" id="mobileBottomWrapper">
        <nav class="mobile-bottom-nav" id="mobileBottomNav" aria-label="Navigasi Bawah">
            @yield('bottom_nav')
        </nav>
    </div>
@endif

@if(!file_exists(public_path('build/manifest.json')))
    <script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/js/bootstrap.bundle.min.js"></script>
@endif

<script>
(function () {
    var root = document.documentElement;
    var themeBtn = document.getElementById('themeToggle');
    var themeIcon = document.getElementById('themeIcon');
    var themeMeta = document.getElementById('themeColorMeta');

    function syncThemeUi() {
        var isDark = root.getAttribute('data-bs-theme') === 'dark';
        if (themeIcon) themeIcon.className = isDark ? 'fa-solid fa-sun' : 'fa-solid fa-moon';
        if (themeMeta) themeMeta.setAttribute('content', isDark ? '#141218' : (window.__m3ActivePalette || '#65558f'));
        var activeHex = localStorage.getItem('tirtatama-palette') || '#65558f';
        document.querySelectorAll('.m3-palette-swatch').forEach(function (sw) {
            sw.classList.toggle('active', sw.dataset.palette === activeHex);
        });
    }

    syncThemeUi();

    if (themeBtn) {
        themeBtn.addEventListener('click', function () {
            var next = root.getAttribute('data-bs-theme') === 'dark' ? 'light' : 'dark';
            root.classList.add('theme-transitioning');
            root.setAttribute('data-bs-theme', next);
            root.style.colorScheme = next;
            var savedPalette = localStorage.getItem('tirtatama-palette');
            if (savedPalette && typeof window.applyMaterialYouTheme === 'function') {
                window.applyMaterialYouTheme(savedPalette, next === 'dark');
            }
            try {
                localStorage.setItem('tirtatama-theme', next);
                document.cookie = 'tirtatama-theme=' + next + ';path=/;max-age=31536000;SameSite=Lax';
            } catch (e) {}
            if (themeIcon) {
                themeIcon.classList.remove('m3-theme-icon-spin');
                void themeIcon.offsetWidth;
                themeIcon.classList.add('m3-theme-icon-spin');
            }
            syncThemeUi();
            setTimeout(function () { root.classList.remove('theme-transitioning'); }, 300);
        });
    }

    document.querySelectorAll('.m3-palette-swatch').forEach(function (btn) {
        btn.addEventListener('click', function () {
            var hex = btn.dataset.palette;
            var isDark = root.getAttribute('data-bs-theme') === 'dark';
            root.classList.add('theme-transitioning');
            try { localStorage.setItem('tirtatama-palette', hex); } catch (e) {}
            if (typeof window.applyMaterialYouTheme === 'function') {
                window.applyMaterialYouTheme(hex, isDark);
            }
            syncThemeUi();
            setTimeout(function () { root.classList.remove('theme-transitioning'); }, 300);
        });
    });

    // Desktop Sidebar Rail Toggle + Ctrl+B
    var desktopToggle = document.getElementById('desktopSidebarToggle');
    var appContainer = document.getElementById('m3AppContainer');
    function toggleDesktopRail() {
        if (!appContainer) return;
        root.classList.remove('m3-sidebar-no-anim');
        var collapsed = !root.classList.contains('m3-sidebar-collapsed');
        root.classList.toggle('m3-sidebar-collapsed', collapsed);
        appContainer.classList.toggle('sidebar-collapsed', collapsed);
        if (desktopToggle) desktopToggle.setAttribute('aria-expanded', collapsed ? 'false' : 'true');
        try { localStorage.setItem('tirtatama-sidebar-collapsed', collapsed ? 'true' : 'false'); } catch (e) {}
    }
    if (desktopToggle) {
        desktopToggle.addEventListener('click', toggleDesktopRail);
        document.addEventListener('keydown', function (e) {
            if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'b' && window.innerWidth >= 992) {
                e.preventDefault();
                toggleDesktopRail();
            }
        });
    }

    // Mobile Bottom Sheet Drawer Toggle
    var sidebar = document.getElementById('sidebar');
    var overlay = document.getElementById('sidebarOverlay');
    var mobileMenuBtn = document.getElementById('bottomNavMenuToggle');
    var sidebarCloseBtn = document.getElementById('sidebarCloseBtn');

    function openMobileSheet() {
        if (!sidebar || !overlay) return;
        sidebar.classList.add('show');
        overlay.classList.add('show');
        document.body.style.overflow = 'hidden';
    }
    function closeMobileSheet() {
        if (!sidebar || !overlay) return;
        sidebar.classList.remove('show');
        overlay.classList.remove('show');
        document.body.style.overflow = '';
    }
    if (mobileMenuBtn) mobileMenuBtn.addEventListener('click', openMobileSheet);
    if (sidebarCloseBtn) sidebarCloseBtn.addEventListener('click', closeMobileSheet);
    if (overlay) overlay.addEventListener('click', closeMobileSheet);
})();
</script>
@stack('scripts')
</body>
</html>
