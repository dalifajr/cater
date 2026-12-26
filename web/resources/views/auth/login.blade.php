<!DOCTYPE html>
<html lang="id" data-bs-theme="{{ request()->cookie('tirtatama-theme', 'light') }}">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <meta name="csrf-token" content="{{ csrf_token() }}">
    <title>Login Pengurus Internal — {{ config('app.name', 'KP-SPAMS Tirta Tama') }}</title>

    <script data-cfasync="false">
        (function () {
            try {
                var savedTheme = localStorage.getItem('tirtatama-theme')
                    || (document.cookie.match(/(?:^|; )tirtatama-theme=([^;]*)/) || [])[1]
                    || 'light';
                document.documentElement.setAttribute('data-bs-theme', savedTheme);
                document.documentElement.style.colorScheme = savedTheme;
            } catch (e) {}
        })();
    </script>

    <link rel="preconnect" href="https://fonts.googleapis.com">
    <link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
    <link href="https://fonts.googleapis.com/css2?family=Poppins:wght@400;500;600;700&family=Roboto+Mono:wght@400;500;600&display=swap" rel="stylesheet">

    @if(file_exists(public_path('build/manifest.json')))
        @vite(['resources/css/vendor.css', 'resources/js/vendor.js'])
    @else
        <link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet">
        <link href="https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.5.1/css/all.min.css" rel="stylesheet">
    @endif

    <link href="{{ asset('css/app.css') }}?v={{ file_exists(public_path('css/app.css')) ? filemtime(public_path('css/app.css')) : '1' }}" rel="stylesheet">
    <link href="{{ asset('css/auth.css') }}?v={{ file_exists(public_path('css/auth.css')) ? filemtime(public_path('css/auth.css')) : '1' }}" rel="stylesheet">
    <link href="{{ asset('css/kpspams-bridge.css') }}?v={{ file_exists(public_path('css/kpspams-bridge.css')) ? filemtime(public_path('css/kpspams-bridge.css')) : '1' }}" rel="stylesheet">
</head>
<body>
    {{-- Circular M3 Theme Toggle (Persis auth.css bot_tele_jualan) --}}
    <button type="button" class="auth-theme-toggle" id="authThemeToggle" title="Ganti Tema Terang / Gelap" aria-label="Ganti Tema">
        <i class="fa-solid fa-moon" id="authThemeIcon" style="color: var(--on-surface);"></i>
    </button>

    {{-- Split-Card Login Wrapper (28px Flat Tonal Card) --}}
    <div class="login-wrapper">
        {{-- Left Section: Form Login --}}
        <div class="login-section">
            <div class="d-flex align-items-center gap-2 mb-3">
                <span class="m3-brand-badge" style="width: 44px; height: 44px; border-radius: 14px; font-size: 1.2rem;">
                    <i class="fa-solid fa-droplet"></i>
                </span>
                <div>
                    <div class="fw-bold" style="font-size: 1.05rem; color: var(--on-surface);">KP-SPAMS Tirta Tama</div>
                    <div class="small" style="color: var(--on-surface-variant);">Desa Tanjung Makmur &middot; Kec. Sinar Peninjauan</div>
                </div>
            </div>

            <h1 class="h4 fw-bold mb-1" style="color: var(--on-surface);">Masuk Webpanel Internal</h1>
            <p class="small mb-4" style="color: var(--on-surface-variant);">
                Khusus pengurus peran tunggal: <strong>Admin (TU)</strong>, <strong>Bendahara</strong>, &amp; <strong>Pimpinan (Ketua)</strong>.
            </p>

            @if($errors->any())
                <div class="alert alert-danger py-2.5 px-3 small mb-3" role="alert">
                    <i class="fa-solid fa-circle-exclamation me-1"></i>
                    {{ $errors->first() }}
                </div>
            @endif

            <form method="POST" action="{{ route('login.post') }}">
                @csrf
                <div class="mb-3">
                    <label class="form-label small fw-semibold" for="username">Username atau Email</label>
                    <div class="input-group">
                        <span class="input-group-text"><i class="fa-solid fa-user"></i></span>
                        <input
                            id="username"
                            name="username"
                            type="text"
                            value="{{ old('username') }}"
                            class="form-control"
                            placeholder="contoh: admin1 / bendahara / pimpinan"
                            required
                            autofocus
                        >
                    </div>
                </div>

                <div class="mb-3">
                    <label class="form-label small fw-semibold" for="password">Kata Sandi</label>
                    <div class="input-group">
                        <span class="input-group-text"><i class="fa-solid fa-lock"></i></span>
                        <input
                            id="password"
                            name="password"
                            type="password"
                            class="form-control"
                            placeholder="Masukkan kata sandi"
                            required
                        >
                    </div>
                </div>

                <div class="d-flex justify-content-between align-items-center mb-4">
                    <div class="form-check">
                        <input class="form-check-input" type="checkbox" name="remember" id="remember">
                        <label class="form-check-label small" for="remember">Ingat sesi saya</label>
                    </div>
                    <a href="{{ url('/') }}" class="small text-decoration-none fw-semibold">
                        <i class="fa-solid fa-arrow-left me-1"></i>Portal Pelanggan
                    </a>
                </div>

                <div class="d-grid">
                    <button type="submit" class="btn btn-primary rounded-pill py-2.5 fw-semibold">
                        <i class="fa-solid fa-right-to-bracket me-2"></i>Masuk ke Webpanel
                    </button>
                </div>
            </form>
        </div>

        {{-- Right Section: Info & Role Showcase (Primary Container + Dotted Pattern) --}}
        <div class="info-section d-none d-lg-flex">
            <div>
                <span class="badge bg-body text-primary border rounded-pill px-3 py-1.5 mb-3 fw-bold" style="font-size: 0.72rem;">
                    <i class="fa-solid fa-shield-halved me-1"></i> PEMISAHAN PERAN TUNGGAL (SoD)
                </span>
                <h2 class="h4 fw-bold mb-2">Transparan, Terukur, &amp; Terintegrasi</h2>
                <p class="small opacity-85 mb-4">
                    Sistem pencatatan meter dan penagihan air bersih untuk 457 pelanggan aktif KP-SPAMS Tirta Tama.
                </p>
            </div>

            <div class="glass-card">
                <div class="glass-header">
                    <i class="fa-solid fa-layer-group"></i>
                    <span>Akses Berdasarkan Peran</span>
                </div>
                <div class="d-flex flex-column gap-2.5 small" style="color: var(--on-surface-variant);">
                    <div class="d-flex align-items-start gap-2">
                        <i class="fa-solid fa-user-shield text-primary mt-1"></i>
                        <div><strong style="color: var(--on-surface);">Admin (Tata Usaha):</strong> Master pelanggan 6 digit, periode catat meter, jalur, tarif, &amp; akun.</div>
                    </div>
                    <div class="d-flex align-items-start gap-2">
                        <i class="fa-solid fa-vault text-success mt-1"></i>
                        <div><strong style="color: var(--on-surface);">Bendahara:</strong> Verifikasi setoran tunai 3 cater, tunggakan, rekonsiliasi Midtrans, &amp; rekap PDF/Excel.</div>
                    </div>
                    <div class="d-flex align-items-start gap-2">
                        <i class="fa-solid fa-award text-warning mt-1"></i>
                        <div><strong style="color: var(--on-surface);">Pimpinan (Ketua):</strong> Dashboard eksekutif &amp; persetujuan versi tarif / koreksi data.</div>
                    </div>
                    <div class="d-flex align-items-start gap-2 pt-2 border-top" style="border-color: var(--outline-variant) !important;">
                        <i class="fa-solid fa-mobile-screen-button text-primary mt-1"></i>
                        <div><strong style="color: var(--on-surface);">Petugas Cater?</strong> Silakan login melalui Aplikasi Android Cater KP-SPAMS.</div>
                    </div>
                </div>
            </div>
        </div>
    </div>

    <script>
    (function () {
        var root = document.documentElement;
        var btn = document.getElementById('authThemeToggle');
        var icon = document.getElementById('authThemeIcon');
        function sync() {
            var dark = root.getAttribute('data-bs-theme') === 'dark';
            if (icon) icon.className = dark ? 'fa-solid fa-sun' : 'fa-solid fa-moon';
        }
        sync();
        if (btn) {
            btn.addEventListener('click', function () {
                var next = root.getAttribute('data-bs-theme') === 'dark' ? 'light' : 'dark';
                root.classList.add('theme-transitioning');
                root.setAttribute('data-bs-theme', next);
                root.style.colorScheme = next;
                try {
                    localStorage.setItem('tirtatama-theme', next);
                    document.cookie = 'tirtatama-theme=' + next + ';path=/;max-age=31536000;SameSite=Lax';
                } catch (e) {}
                sync();
                setTimeout(function () { root.classList.remove('theme-transitioning'); }, 300);
            });
        }
    })();
    </script>
</body>
</html>
