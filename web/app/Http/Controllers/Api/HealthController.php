<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use Illuminate\Http\JsonResponse;
use Illuminate\Support\Facades\DB;

class HealthController extends Controller
{
    public function index(): JsonResponse
    {
        $dbStatus = 'ok';
        try {
            DB::connection()->getPdo();
        } catch (\Throwable $e) {
            $dbStatus = 'error';
        }

        $commit = 'unknown';
        $gitHead = base_path('../.git/HEAD');
        if (is_readable($gitHead)) {
            $headContent = trim((string) file_get_contents($gitHead));
            if (str_starts_with($headContent, 'ref: ')) {
                $refFile = base_path('../.git/' . substr($headContent, 5));
                if (is_readable($refFile)) {
                    $commit = substr(trim((string) file_get_contents($refFile)), 0, 7);
                }
            } else {
                $commit = substr($headContent, 0, 7);
            }
        }

        return response()->json([
            'success' => $dbStatus === 'ok',
            'message' => $dbStatus === 'ok' ? 'KP-SPAMS Tirta Tama API aktif.' : 'Koneksi database bermasalah.',
            'data' => [
                'app' => config('app.name'),
                'status' => $dbStatus === 'ok' ? 'ok' : 'degraded',
                'database' => $dbStatus,
                'environment' => config('app.env'),
                'timezone' => config('app.timezone', 'Asia/Jakarta'),
                'server_time' => now()->toIso8601String(),
                'api_version' => 'v1',
                'apk_min_version' => env('APK_MIN_VERSION', '1.0.0'),
                'arch' => php_uname('m'),
                'php_version' => PHP_VERSION,
                'git_commit' => $commit,
            ],
        ], $dbStatus === 'ok' ? 200 : 503);
    }
}
