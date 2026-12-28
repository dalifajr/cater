<!DOCTYPE html>
<html lang="id" data-bs-theme="{{ request()->cookie('tirtatama-theme', 'light') }}">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0">
    <meta name="csrf-token" content="{{ csrf_token() }}">
    <title>Masuk Portal Internal — KP-SPAMS Tirta Tama</title>
    <link rel="icon" type="image/png" href="{{ asset('favicon.png') }}">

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
    <link href="https://fonts.googleapis.com/css2?family=Plus+Jakarta+Sans:wght@400;500;600;700;800&family=Roboto+Mono:wght@400;500;600&display=swap" rel="stylesheet">

    @if(file_exists(public_path('build/manifest.json')))
        @vite(['resources/css/vendor.css', 'resources/js/vendor.js'])
    @else
        <link href="https://cdn.jsdelivr.net/npm/bootstrap@5.3.3/dist/css/bootstrap.min.css" rel="stylesheet">
        <link href="https://cdnjs.cloudflare.com/ajax/libs/font-awesome/6.5.1/css/all.min.css" rel="stylesheet">
    @endif

    <link href="{{ asset('css/kpspams-ui.css') }}?v={{ file_exists(public_path('css/kpspams-ui.css')) ? filemtime(public_path('css/kpspams-ui.css')) : '1' }}" rel="stylesheet">
</head>
<body class="kp-auth-body">
    {{-- Kurva Horizon Air Minimalis (Opasitas Halus — Jangkar Identitas Tirta Calm) --}}
    <div class="kp-water-horizon" aria-hidden="true">
        <svg viewBox="0 0 1440 220" preserveAspectRatio="none" xmlns="http://www.w3.org/2000/svg">
            <path d="M0,0 L1440,0 L1440,126 C1120,188 760,72 380,148 C210,182 90,164 0,136 Z" fill="var(--kp-water)" fill-opacity="0.08"/>
            <path d="M0,0 L1440,0 L1440,86 C1040,144 680,38 320,104 C160,134 65,122 0,96 Z" fill="var(--kp-primary)" fill-opacity="0.06"/>
        </svg>
    </div>

    <button type="button" class="kp-icon-btn position-fixed" id="loginThemeToggle" style="top: 16px; right: 16px; z-index: 5; background: var(--kp-surface); border: 1px solid var(--kp-border);" title="Ganti Tema">
        <i class="fa-regular fa-moon" id="loginThemeIcon"></i>
    </button>

    {{-- Centered Clean Auth Card --}}
    <div class="kp-auth-card">
        <div class="text-center mb-4">
            <div class="d-inline-flex align-items-center justify-content-center p-1 rounded-circle mb-3" style="background: var(--kp-primary-soft); border: 1px solid var(--kp-primary-border);">
                <img src="{{ asset('images/logo-tirta-tama.png') }}" alt="Logo KP-SPAMS Tirta Tama" width="66" height="66" style="border-radius: 50%; object-fit: cover;">
            </div>
            <h1 class="h5 fw-bold mb-1" style="letter-spacing: -0.01em;">KP-SPAMS TIRTA TAMA</h1>
            <p class="small mb-0" style="color: var(--kp-text-muted);">
                Masuk Portal Internal Pengurus<br>(Admin &bull; Bendahara &bull; Pimpinan)
            </p>
        </div>

        @if($errors->any())
            <div class="alert alert-danger py-2 px-3 small mb-3" style="border-radius: 10px;" role="alert">
                <i class="fa-solid fa-circle-exclamation me-1"></i>
                {{ $errors->first() }}
            </div>
        @endif

        <form method="POST" action="{{ route('login.post') }}">
            @csrf
            <div class="mb-3">
                <label class="form-label small fw-semibold mb-1" for="username">Email / Username</label>
                <div class="input-group">
                    <span class="input-group-text bg-transparent" style="border-color: var(--kp-border); color: var(--kp-text-muted); border-radius: 9px 0 0 9px;">
                        <i class="fa-regular fa-user"></i>
                    </span>
                    <input
                        id="username"
                        name="username"
                        type="text"
                        value="{{ old('username') }}"
                        class="form-control kp-input"
                        style="border-left: 0; border-radius: 0 9px 9px 0 !important;"
                        placeholder="admin1 / bendahara / pimpinan"
                        required
                        autofocus
                    >
                </div>
            </div>

            <div class="mb-3">
                <label class="form-label small fw-semibold mb-1" for="password">Kata Sandi</label>
                <div class="input-group">
                    <input
                        id="password"
                        name="password"
                        type="password"
                        class="form-control kp-input"
                        style="border-right: 0; border-radius: 9px 0 0 9px !important;"
                        placeholder="Masukkan kata sandi"
                        required
                    >
                    <button type="button" class="input-group-text bg-transparent" id="togglePwdBtn" style="border-color: var(--kp-border); color: var(--kp-text-muted); border-radius: 0 9px 9px 0; cursor: pointer;" aria-label="Tampilkan sandi">
                        <i class="fa-regular fa-eye-slash" id="togglePwdIcon"></i>
                    </button>
                </div>
                <div class="d-flex justify-content-between align-items-center mt-2">
                    <div class="form-check">
                        <input class="form-check-input" type="checkbox" name="remember" id="remember">
                        <label class="form-check-label small" style="color: var(--kp-text-muted);" for="remember">Ingat saya</label>
                    </div>
                    <span class="small" style="color: var(--kp-text-muted);" title="Reset sandi melalui Admin atau CLI app reset-admin">Lupa kata sandi?</span>
                </div>
            </div>

            <div class="d-grid mt-3 mb-3">
                <button type="submit" class="btn btn-kp-primary py-2.5">
                    Masuk ke Sistem
                </button>
            </div>
        </form>

        <div class="kp-banner-info text-center py-2 px-3 small" style="font-size: 0.76rem;">
            <i class="fa-solid fa-shield-halved me-1"></i>
            Pemisahan Peran Tunggal (1 Akun = 1 Peran) &bull; HTTPS
        </div>
    </div>

    <div class="mt-3 text-center">
        <a href="{{ url('/') }}" class="small text-decoration-none" style="color: var(--kp-text-muted);">
            Pelanggan ingin cek tagihan? <strong style="color: var(--kp-primary);">Buka Portal Pelanggan Tanpa Login &rarr;</strong>
        </a>
    </div>

    <script>
    (function () {
        var pwd = document.getElementById('password');
        var btn = document.getElementById('togglePwdBtn');
        var icon = document.getElementById('togglePwdIcon');
        if (btn && pwd) {
            btn.addEventListener('click', function () {
                var show = pwd.type === 'password';
                pwd.type = show ? 'text' : 'password';
                icon.className = show ? 'fa-regular fa-eye' : 'fa-regular fa-eye-slash';
            });
        }
        var root = document.documentElement;
        var tBtn = document.getElementById('loginThemeToggle');
        var tIcon = document.getElementById('loginThemeIcon');
        function syncT() {
            var d = root.getAttribute('data-bs-theme') === 'dark';
            if (tIcon) tIcon.className = d ? 'fa-regular fa-sun' : 'fa-regular fa-moon';
        }
        syncT();
        if (tBtn) {
            tBtn.addEventListener('click', function () {
                var next = root.getAttribute('data-bs-theme') === 'dark' ? 'light' : 'dark';
                root.setAttribute('data-bs-theme', next);
                root.style.colorScheme = next;
                try {
                    localStorage.setItem('tirtatama-theme', next);
                    document.cookie = 'tirtatama-theme=' + next + ';path=/;max-age=31536000;SameSite=Lax';
                } catch (e) {}
                syncT();
            });
        }
    })();
    </script>
</body>
</html>
