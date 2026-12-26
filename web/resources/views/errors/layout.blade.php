@extends('layouts.app')

@section('body_class', '')

@section('content')
<div class="container d-flex align-items-center justify-content-center" style="min-height: 70vh; max-width: 520px;">
    <div class="m3-card-lg p-4 p-lg-5 text-center w-100">
        <div class="mx-auto mb-3 d-inline-flex align-items-center justify-content-center rounded-circle"
             style="width: 68px; height: 68px; background: var(--error-container); color: var(--on-error-container); font-size: 1.7rem;">
            <i class="fa-solid @yield('icon', 'fa-circle-exclamation')"></i>
        </div>
        <div class="font-mono-tabular fw-bold mb-1" style="font-size: 2.2rem; color: var(--primary);">@yield('code')</div>
        <h1 class="h5 fw-bold mb-2">@yield('heading')</h1>
        <p class="small mb-4" style="color: var(--on-surface-variant);">@yield('message')</p>
        <a href="{{ url('/') }}" class="btn btn-m3-primary">
            <i class="fa-solid fa-arrow-left me-2"></i>Kembali ke Beranda
        </a>
    </div>
</div>
@endsection
