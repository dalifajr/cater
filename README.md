# Sistem Informasi Pencatatan Meter & Penagihan Air Bersih — KP-SPAMS Tirta Tama

Sistem informasi multiplatform berbasis metode **Evolutionary Prototype** untuk pengelolaan administrasi 457 pelanggan air bersih di KP-SPAMS Tirta Tama, Desa Tanjung Makmur, Kecamatan Sinar Peninjauan, Kabupaten Ogan Komering Ulu.

## Struktur Monorepo
- `web/` — Website Laravel 13 (Portal Pelanggan Cek Tagihan & Bayar Cashless Midtrans tanpa login) + REST API v1 Multi-Role (Sanctum) + MySQL 8.
- `mobile/` — Aplikasi Android Flutter Multi-Role (Material 3 Varian F Sky Horizon Split) untuk **Admin, Bendahara, Pimpinan, dan Cater** (termasuk dukungan 1 user multi-role) dengan penyimpanan lokal SQLite offline khusus pencatatan meter, foto meter, QRIS Cashless, dan Printer Bluetooth Thermal 58mm.
- `deploy/` — Universal VPS Installer (`install.sh` untuk **Ubuntu 24.04 ARM64 & x86_64**) dan Panel VPS TUI Interaktif (`/usr/local/bin/app`, termasuk perintah cepat `app update`).
- `.github/workflows/` — Pipeline GitHub Actions untuk build APK Android (`flutter-android.yml`) dan pengujian otomatis Laravel + MySQL 8 (`laravel-ci.yml`).

## Instalasi di VPS (Ubuntu 24.04 ARM64 / x86_64)
```bash
curl -fsSL https://raw.githubusercontent.com/dalifajr/cater/main/deploy/install.sh -o install.sh
sudo bash install.sh
```

Setelah terinstal, gunakan perintah CLI global di SSH VPS:
- `app` — Membuka Dashboard Panel VPS TUI interaktif
- `app update` — Update otomatis dari GitHub (preserve `.env`, backup DB, migrate, build asset, reload, health check)
- `app diag` — Cek status service & uji `/api/v1/health`
- `app fixcert` — Konfigurasi domain & SSL Certbot HTTPS
- `app config` — Konfigurasi `APP_URL` & Midtrans Sandbox Keys
- `app backup` / `app restore` — Backup & restore database MySQL
- `app reset-admin` — Reset darurat password akun webpanel

## Pengujian Lokal Ringan
- **Laravel**: `cd web && php artisan test`
- **Flutter Uji Cepat UI (tanpa Gradle/Android SDK)**: `cd mobile && flutter run -d chrome`
- **Flutter Unit Test**: `cd mobile && flutter test`
- **Build APK Android**: otomatis via **GitHub Actions** pada setiap push ke `mobile/**` atau manual melalui tab *Actions → Build Android Cater APK*.
