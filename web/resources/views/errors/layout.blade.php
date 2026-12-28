@extends('layouts.app')

@section('no_sidebar', true)

@section('content')
<div class="container d-flex align-items-center justify-content-center" style="min-height: 72vh; max-width: 500px;">
    <div class="kp-card p-4 p-sm-5 text-center w-100" style="border-top: 3px solid var(--kp-water);">
        <div class="mx-auto mb-3 d-inline-flex align-items-center justify-content-center rounded-circle"
             style="width: 64px; height: 64px; background: var(--kp-danger-soft); color: var(--kp-danger); font-size: 1.6rem;">
            <i class="fa-solid @yield('icon', 'fa-circle-exclamation')"></i>
        </div>
        <div class="font-mono-tabular fw-bold mb-1" style="font-size: 2.2rem; color: var(--kp-primary);">@yield('code')</div>
        <h1 class="h5 fw-bold mb-2">@yield('heading')</h1>
        <p class="small mb-4" style="color: var(--kp-text-muted);">@yield('message')</p>
        <a href="{{ url('/') }}" class="btn btn-kp-primary">
            <i class="fa-solid fa-arrow-left me-2"></i>Kembali ke Beranda
        </a>
    </div>
</div>
@endsection
