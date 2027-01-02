<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\AppSetting;
use App\Models\FotoMeter;
use App\Models\User;
use Illuminate\Http\JsonResponse;
use Illuminate\Support\Facades\Storage;
use Symfony\Component\HttpFoundation\BinaryFileResponse;

class MediaController extends Controller
{
    /**
     * Sajikan foto dokumentasi meter air melalui jalur /api/v1 agar header CORS
     * lengkap untuk aplikasi Flutter Web (CanvasKit), Android APK, dan Portal Pelanggan.
     */
    public function meterPhoto(FotoMeter $fotoMeter): BinaryFileResponse|JsonResponse
    {
        $path = (string) ($fotoMeter->file_path ?? '');
        if ($path === '' || ! Storage::disk('public')->exists($path)) {
            return response()->json([
                'success' => false,
                'message' => 'Foto meter tidak ditemukan di penyimpanan server.',
            ], 404);
        }

        $absolutePath = Storage::disk('public')->path($path);
        $mime = Storage::disk('public')->mimeType($path) ?: 'image/jpeg';

        return response()->file($absolutePath, [
            'Content-Type' => $mime,
            'Cache-Control' => 'public, max-age=86400',
            'Access-Control-Allow-Origin' => '*',
            'Access-Control-Allow-Methods' => 'GET, HEAD, OPTIONS',
            'Cross-Origin-Resource-Policy' => 'cross-origin',
        ]);
    }

    /**
     * Sajikan foto profil pengguna (avatar) melalui jalur /api/v1 dengan header CORS lengkap.
     */
    public function userAvatar(User $user): BinaryFileResponse|JsonResponse
    {
        $path = (string) ($user->avatar_path ?? '');
        if ($path === '' || ! Storage::disk('public')->exists($path)) {
            return response()->json([
                'success' => false,
                'message' => 'Foto profil tidak ditemukan.',
            ], 404);
        }

        $absolutePath = Storage::disk('public')->path($path);
        $mime = Storage::disk('public')->mimeType($path) ?: 'image/jpeg';

        return response()->file($absolutePath, [
            'Content-Type' => $mime,
            'Cache-Control' => 'public, max-age=3600',
            'Access-Control-Allow-Origin' => '*',
            'Access-Control-Allow-Methods' => 'GET, HEAD, OPTIONS',
            'Cross-Origin-Resource-Policy' => 'cross-origin',
        ]);
    }

    /**
     * Sajikan Logo Kelompok Pengelola (preset atau upload kustom) dengan header CORS lengkap.
     */
    public function orgLogo(): BinaryFileResponse|JsonResponse
    {
        $file = AppSetting::resolveOrgLogoFilePath();
        if (! $file || ! is_file($file) || ! is_readable($file)) {
            return response()->json([
                'success' => false,
                'message' => 'Logo kelompok pengelola tidak ditemukan.',
            ], 404);
        }

        $ext = strtolower(pathinfo($file, PATHINFO_EXTENSION));
        $mime = match ($ext) {
            'jpg', 'jpeg' => 'image/jpeg',
            'webp' => 'image/webp',
            default => 'image/png',
        };

        return response()->file($file, [
            'Content-Type' => $mime,
            'Cache-Control' => 'public, max-age=300',
            'Access-Control-Allow-Origin' => '*',
            'Access-Control-Allow-Methods' => 'GET, HEAD, OPTIONS',
            'Cross-Origin-Resource-Policy' => 'cross-origin',
        ]);
    }
}
