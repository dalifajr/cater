<header class="kp-portal-nav d-flex align-items-center">
    <div class="kp-portal-container d-flex align-items-center justify-content-between gap-2">
        <a href="{{ route('home') }}" class="d-flex align-items-center gap-2 text-decoration-none min-w-0">
            <img src="{{ asset('images/logo-tirta-tama.png') }}" alt="Logo KP-SPAMS Tirta Tama" width="32" height="32" style="border-radius: 50%; object-fit: cover; flex-shrink: 0;">
            <div class="min-w-0">
                <div class="kp-brand-title text-truncate" style="font-size: 0.92rem;">SiTirta &middot; Tirta Tama</div>
                <div class="kp-brand-sub text-truncate" style="font-size: 0.69rem;">Portal Cek Tagihan Pelanggan</div>
            </div>
        </a>

        <div class="d-flex align-items-center gap-2 flex-shrink-0">
            <nav class="d-none d-md-flex align-items-center gap-1" aria-label="Menu Portal">
                <a href="{{ route('home') }}" class="kp-portal-link {{ request()->routeIs('home') ? 'active' : '' }}">Beranda</a>
                <a href="{{ route('portal.check') }}" class="kp-portal-link {{ request()->routeIs('portal.check') ? 'active' : '' }}">Cek Tagihan</a>
                <a href="{{ route('portal.panduan') }}" class="kp-portal-link {{ request()->routeIs('portal.panduan') ? 'active' : '' }}">Panduan</a>
                <a href="{{ route('portal.kontak') }}" class="kp-portal-link {{ request()->routeIs('portal.kontak') ? 'active' : '' }}">Kontak</a>
            </nav>

            <span class="kp-portal-sep d-none d-md-inline-block" aria-hidden="true"></span>

            <button type="button" class="kp-icon-btn" id="kpThemeToggle" title="Ganti Tema Terang / Gelap" aria-label="Ganti Tema">
                <i class="fa-regular fa-moon" id="kpThemeIcon"></i>
            </button>
        </div>
    </div>
</header>
