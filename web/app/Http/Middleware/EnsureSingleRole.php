<?php

namespace App\Http\Middleware;

use App\Services\AuditLogger;
use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * Penegakan Pemisahan Tugas (Segregation of Duties — 1 Akun = 1 Peran Tunggal) di sisi server.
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
            return redirect()->route('login')->with('error', 'Silakan login terlebih dahulu.');
        }

        $user->loadMissing('role');
        $currentRole = $user->roleName();

        if (!$currentRole || !in_array($currentRole, $allowedRoles, true)) {
            AuditLogger::log('access_denied_cross_role', $user->id, 'route', null, [
                'current_role' => $currentRole,
                'allowed_roles' => $allowedRoles,
                'path' => $request->path(),
                'method' => $request->method(),
            ], $request);

            if ($request->expectsJson() || $request->is('api/*')) {
                return response()->json([
                    'success' => false,
                    'message' => 'Akses ditolak: peran Anda tidak berwenang mengakses endpoint ini.',
                ], 403);
            }

            abort(403, 'Akses ditolak: halaman ini tidak sesuai dengan peran tunggal akun Anda.');
        }

        return $next($request);
    }
}
