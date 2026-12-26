<!DOCTYPE html>
<html lang="id" data-bs-theme="{{ request()->cookie('tirtatama-theme', 'light') }}">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <meta name="csrf-token" content="{{ csrf_token() }}">
    <title>@yield('title', 'Beranda') — {{ config('app.name', 'KP-SPAMS Tirta Tama') }}</title>

    {{-- PWA Manifest & Theme Meta --}}
    <link rel="manifest" href="{{ asset('manifest.json') }}">
    <meta name="theme-color" content="{{ request()->cookie('tirtatama-theme') === 'dark' ? '#111318' : '#0b57d0' }}" id="themeColorMeta">
    <meta name="mobile-web-app-capable" content="yes">

    {{-- Synchronous Zero-Blink Material You Theme Engine (diadaptasi dari D:\bot_tele_jualan) --}}
    <script>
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
                    document.documentElement.classList.add('m3-sidebar-collapsed');
                }
            } catch (e) {}
        })();
    </script>

    {{-- Google Fonts: Poppins & Roboto Mono --}}
    <link rel="preconnect" href="https://fonts.googleapis.com">
    <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
    <link href="https://fonts.googleapis.com/css2?family=Poppins:wght@400;500;600;700&family=Roboto+Mono:wght@400;500;600&display=swap" rel="stylesheet">

    {{-- Local Vite Vendor Bundle (ARM64 & x86_64 safe) dengan fallback CDN --}}
    @if(file_exists(public_path('build/manifest.json')))
        @vite(['resources/css/vendor.css', 'resources/js/vendor.js'])
    @else
        <link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet">
        <link href="https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.5.1/css/all.min.css" rel="stylesheet">
    @endif

    <link href="{{ asset('css/m3-app.css') }}?v={{ file_exists(public_path('css/m3-app.css')) ? filemtime(public_path('css/m3-app.css')) : '1' }}" rel="stylesheet">
    @stack('styles')
</head>
<body class="@yield('body_class', 'has-bottom-nav')">

    {{-- Sticky Top App Bar --}}
    <header class="m3-topbar d-flex align-items-center justify-content-between px-3 px-lg-4">
        <div class="d-flex align-items-center gap-2 gap-lg-3">
            @hasSection('sidebar')
                <button type="button" class="btn-m3-icon d-none d-lg-inline-flex" id="toggleSidebarBtn" aria-label="Toggle Sidebar">
                    <i class="fa-solid fa-bars"></i>
                </button>
            @endif
            <a href="{{ url('/') }}" class="d-flex align-items-center gap-2 text-decoration-none" style="color: var(--on-surface);">
                <span class="m3-brand-badge"><i class="fa-solid fa-droplet"></i></span>
                <div>
                    <div class="fw-bold lh-sm" style="font-size: 0.95rem;">KP-SPAMS Tirta Tama</div>
                    <div style="font-size: 0.72rem; color: var(--on-surface-variant);">Desa Tanjung Makmur</div>
                </div>
            </a>
        </div>

        <div class="d-flex align-items-center gap-2">
            @yield('topbar_actions')
            <button type="button" class="btn-m3-icon" id="toggleThemeBtn" title="Ganti Tema Terang / Gelap" aria-label="Ganti Tema">
                <i class="fa-solid fa-moon" id="themeIcon"></i>
            </button>
        </div>
    </header>

    <div class="m3-shell">
        @hasSection('sidebar')
            <aside class="m3-sidebar">
                @yield('sidebar')
            </aside>
        @endif

        <main class="flex-grow-1 p-3 p-lg-4">
            @if(session('success'))
                <div class="m3-card p-3 mb-3 d-flex align-items-center gap-2" style="background: var(--tertiary-container); color: var(--on-tertiary-container); border-color: transparent;">
                    <i class="fa-solid fa-circle-check"></i>
                    <span>{{ session('success') }}</span>
                </div>
            @endif
            @if(session('error'))
                <div class="m3-card p-3 mb-3 d-flex align-items-center gap-2" style="background: var(--error-container); color: var(--on-error-container); border-color: transparent;">
                    <i class="fa-solid fa-triangle-exclamation"></i>
                    <span>{{ session('error') }}</span>
                </div>
            @endif

            @yield('content')
        </main>
    </div>

    {{-- Android Mobile Bottom Navigation Bar --}}
    @hasSection('bottom_nav')
        <nav class="m3-bottom-nav" aria-label="Navigasi Mobile">
            @yield('bottom_nav')
        </nav>
    @endif

    @if(!file_exists(public_path('build/manifest.json')))
        <script src="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/js/bootstrap.bundle.min.js"></script>
    @endif

    <script>
        (function () {
            var themeBtn = document.getElementById('toggleThemeBtn');
            var themeIcon = document.getElementById('themeIcon');
            var themeMeta = document.getElementById('themeColorMeta');

            function syncThemeIcon() {
                var isDark = document.documentElement.getAttribute('data-bs-theme') === 'dark';
                if (themeIcon) {
                    themeIcon.className = isDark ? 'fa-solid fa-sun' : 'fa-solid fa-moon';
                }
                if (themeMeta) {
                    themeMeta.setAttribute('content', isDark ? '#111318' : '#0b57d0');
                }
            }

            syncThemeIcon();

            if (themeBtn) {
                themeBtn.addEventListener('click', function () {
                    var current = document.documentElement.getAttribute('data-bs-theme') === 'dark' ? 'dark' : 'light';
                    var next = current === 'dark' ? 'light' : 'dark';
                    document.documentElement.setAttribute('data-bs-theme', next);
                    document.documentElement.style.colorScheme = next;
                    try {
                        localStorage.setItem('tirtatama-theme', next);
                        document.cookie = 'tirtatama-theme=' + next + ';path=/;max-age=31536000;SameSite=Lax';
                    } catch (e) {}
                    syncThemeIcon();
                });
            }

            var sidebarBtn = document.getElementById('toggleSidebarBtn');
            if (sidebarBtn) {
                sidebarBtn.addEventListener('click', function () {
                    document.documentElement.classList.toggle('m3-sidebar-collapsed');
                    var collapsed = document.documentElement.classList.contains('m3-sidebar-collapsed');
                    try { localStorage.setItem('tirtatama-sidebar-collapsed', collapsed ? 'true' : 'false'); } catch (e) {}
                });
            }
        })();
    </script>
    @stack('scripts')
</body>
</html>
