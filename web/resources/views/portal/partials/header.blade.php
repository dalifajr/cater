<header class="kp-portal-nav d-flex align-items-center">
    <div class="container d-flex align-items-center justify-content-between gap-2" style="max-width: 780px;">
        <a href="{{ route('home') }}" class="d-flex align-items-center gap-2 text-decoration-none">
            <img src="{{ asset('images/logo-tirta-tama.png') }}" alt="Logo KP-SPAMS Tirta Tama" width="32" height="32" style="border-radius: 50%; object-fit: cover; flex-shrink: 0;">
            <div>
                <div class="kp-brand-title" style="font-size: 0.92rem;">KP-SPAMS Tirta Tama</div>
                <div class="kp-brand-sub" style="font-size: 0.7rem;">Portal Cek Tagihan</div>
            </div>
        </a>

        <nav class="d-none d-md-flex align-items-center gap-1">
            <a href="{{ route('home') }}" class="kp-portal-link {{ request()->routeIs('home') ? 'active' : '' }}">Beranda</a>
            <a href="{{ route('portal.check') }}" class="kp-portal-link {{ request()->routeIs('portal.check') ? 'active' : '' }}">Cek Tagihan</a>
            <a href="{{ route('portal.panduan') }}" class="kp-portal-link {{ request()->routeIs('portal.panduan') ? 'active' : '' }}">Panduan</a>
            <a href="{{ route('portal.kontak') }}" class="kp-portal-link {{ request()->routeIs('portal.kontak') ? 'active' : '' }}">Kontak</a>
        </nav>

        <button type="button" class="kp-icon-btn" id="kpThemeToggle" title="Ganti Tema" aria-label="Ganti Tema">
            <i class="fa-regular fa-moon" id="kpThemeIcon"></i>
        </button>
    </div>
</header>
