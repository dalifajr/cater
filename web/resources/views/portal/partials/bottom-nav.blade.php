<a href="{{ route('home') }}" class="kp-mob-item {{ request()->routeIs('home') ? 'active' : '' }}">
    <i class="fa-solid fa-house"></i>
    <span>Beranda</span>
</a>
<a href="{{ route('portal.check') }}" class="kp-mob-item {{ request()->routeIs('portal.check') ? 'active' : '' }}">
    <i class="fa-solid fa-receipt"></i>
    <span>Tagihan</span>
</a>
<a href="{{ route('portal.panduan') }}" class="kp-mob-item {{ request()->routeIs('portal.panduan') ? 'active' : '' }}">
    <i class="fa-solid fa-book-open"></i>
    <span>Panduan</span>
</a>
<a href="{{ route('portal.kontak') }}" class="kp-mob-item {{ request()->routeIs('portal.kontak') ? 'active' : '' }}">
    <i class="fa-solid fa-headset"></i>
    <span>Kontak</span>
</a>
