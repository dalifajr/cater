@extends('layouts.app')

@section('title', 'Login Pengurus Internal')
@section('body_class', '')

@section('content')
<div class="container d-flex align-items-center justify-content-center" style="min-height: 76vh; max-width: 440px;">
    <div class="m3-card-lg p-4 p-lg-5 w-100">
        <div class="text-center mb-4">
            <div class="m3-brand-badge mx-auto mb-3" style="width: 56px; height: 56px; border-radius: var(--radius-md); font-size: 1.5rem;">
                <i class="fa-solid fa-droplet"></i>
            </div>
            <h1 class="h5 fw-bold mb-1">Login Pengurus Internal</h1>
            <p class="small mb-0" style="color: var(--on-surface-variant);">
                Admin (Tata Usaha) • Bendahara • Pimpinan (Ketua)
            </p>
        </div>

        @if($errors->any())
            <div class="m3-card p-3 mb-3 small" style="background: var(--error-container); color: var(--on-error-container); border-color: transparent;">
                <i class="fa-solid fa-circle-exclamation me-1"></i>
                {{ $errors->first() }}
            </div>
        @endif

        <form method="POST" action="{{ route('login.post') }}">
            @csrf
            <div class="mb-3">
                <label class="form-label small fw-semibold" for="username">Username atau Email</label>
                <input
                    id="username"
                    name="username"
                    type="text"
                    value="{{ old('username') }}"
                    class="form-control m3-input"
                    placeholder="contoh: admin1 / bendahara / pimpinan"
                    required
                    autofocus
                >
            </div>
            <div class="mb-3">
                <label class="form-label small fw-semibold" for="password">Kata Sandi</label>
                <input
                    id="password"
                    name="password"
                    type="password"
                    class="form-control m3-input"
                    placeholder="Masukkan kata sandi"
                    required
                >
            </div>
            <div class="form-check mb-4">
                <input class="form-check-input" type="checkbox" name="remember" id="remember">
                <label class="form-check-label small" for="remember">Ingat sesi saya di perangkat ini</label>
            </div>
            <div class="d-grid">
                <button type="submit" class="btn btn-m3-primary py-2">
                    <i class="fa-solid fa-right-to-bracket me-2"></i>Masuk ke Webpanel
                </button>
            </div>
        </form>

        <div class="m3-tonal-block mt-4 small" style="color: var(--on-surface-variant);">
            <i class="fa-solid fa-mobile-screen-button me-1 text-primary"></i>
            <strong>Petugas Cater Unit Teknis?</strong> Gunakan Aplikasi Android KP-SPAMS Tirta Tama (pemisahan peran tunggal).
        </div>
    </div>
</div>
@endsection
