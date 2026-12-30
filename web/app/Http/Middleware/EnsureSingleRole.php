<?php

namespace App\Http\Middleware;

use App\Services\AuditLogger;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * Middleware RBAC Multi-Role KP-SPAMS Tirta Tama.
 * Memverifikasi bahwa salah satu peran aktif milik pengguna termasuk dalam daftar peran yang diizinkan,
 * serta merekam seluruh actor_roles saat terjadi penolakan lintas-peran di audit_logs.
 */
class EnsureSingleRole
{
    public function handle(Request $request, Closure $next, string ...$allowedRoles): Response
    {
        $user = $request->user();

        if (!$user || !$user->is_active) {
            if ($request->expectsJson() || $request->is('api/*')) {
                return response()->json([
                    'success' => false,
                    'message' => 'Sesi tidak valid atau akun dinonaktifkan.',
                ], 401);
            }
            return redirect()->route('home')->with('error', 'Silakan login melalui Aplikasi Android KP-SPAMS Tirta Tama.');
        }

        $user->loadMissing(['role', 'roles']);
        $assignedRoles = $user->roleNames();

        if (empty($assignedRoles) || !$user->hasRole(...$allowedRoles)) {
            AuditLogger::log('access_denied_cross_role', $user->id, 'route', null, [
                'actor_roles' => $assignedRoles,
                'allowed_roles' => $allowedRoles,
                'path' => $request->path(),
                'method' => $request->method(),
            ], $request);

            if ($request->expectsJson() || $request->is('api/*')) {
                return response()->json([
                    'success' => false,
                    'message' => 'Akses ditolak: peran akun Anda tidak berwenang mengakses endpoint ini.',
                ], 403);
            }

            abort(403, 'Akses ditolak: halaman ini tidak sesuai dengan peran akun Anda.');
        }

        return $next($request);
    }
}
