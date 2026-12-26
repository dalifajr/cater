<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Role;
use App\Models\User;
use App\Services\AuditLogger;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;

class CaterAuthController extends Controller
{
    public function login(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'username' => ['required', 'string', 'max:64'],
            'password' => ['required', 'string'],
            'device_name' => ['nullable', 'string', 'max:100'],
        ]);

        $identifier = trim($validated['username']);
        /** @var User|null $user */
        $user = User::with(['role', 'penugasanCater' => fn ($q) => $q->where('is_active', true)->with('jalur')])
            ->where('username', $identifier)
            ->orWhere('email', $identifier)
            ->first();

        if (!$user || !Hash::check($validated['password'], $user->password)) {
            AuditLogger::recordLogin($user?->id, $identifier, 'android', false, 'Kredensial salah', $request);
            return response()->json([
                'success' => false,
                'message' => 'Username atau kata sandi tidak sesuai.',
            ], 401);
        }

        if (!$user->is_active) {
            AuditLogger::recordLogin($user->id, $identifier, 'android', false, 'Akun nonaktif', $request);
            return response()->json([
                'success' => false,
                'message' => 'Akun Anda sedang dinonaktifkan.',
            ], 403);
        }

        // Penegakan Pemisahan Peran & Platform Proposal v62: API Mobile khusus Cater
        if (!$user->hasRole(Role::CATER)) {
            AuditLogger::recordLogin($user->id, $identifier, 'android', false, 'Non-cater mencoba login Android', $request);
            AuditLogger::log('access_denied_cross_platform', $user->id, 'user', $user->id, [
                'role' => $user->roleName(),
                'platform' => 'android',
            ], $request);

            return response()->json([
                'success' => false,
                'message' => 'Akses ditolak: Aplikasi Android khusus untuk Petugas Pencatat Meter (Cater). Gunakan Website untuk peran Admin, Bendahara, atau Pimpinan.',
            ], 403);
        }

        $deviceName = $validated['device_name'] ?? 'android-cater';
        $token = $user->createToken($deviceName, ['cater'])->plainTextToken;

        AuditLogger::recordLogin($user->id, $identifier, 'android', true, 'Login Android berhasil', $request);

        return response()->json([
            'success' => true,
            'message' => 'Login berhasil.',
            'data' => [
                'token' => $token,
                'token_type' => 'Bearer',
                'user' => $this->formatCaterProfile($user),
            ],
        ]);
    }

    public function me(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user()->load([
            'role',
            'penugasanCater' => fn ($q) => $q->where('is_active', true)->with('jalur'),
        ]);

        return response()->json([
            'success' => true,
            'message' => 'Profil cater aktif.',
            'data' => $this->formatCaterProfile($user),
        ]);
    }

    public function logout(Request $request): JsonResponse
    {
        $request->user()->currentAccessToken()?->delete();

        return response()->json([
            'success' => true,
            'message' => 'Logout berhasil.',
        ]);
    }

    public function changePassword(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'current_password' => ['required', 'string'],
            'new_password' => ['required', 'string', 'min:8', 'confirmed'],
        ]);

        /** @var User $user */
        $user = $request->user();
        if (!Hash::check($validated['current_password'], $user->password)) {
            return response()->json([
                'success' => false,
                'message' => 'Kata sandi lama tidak sesuai.',
            ], 422);
        }

        $user->forceFill(['password' => Hash::make($validated['new_password'])])->save();
        AuditLogger::log('cater_change_password', $user->id, 'user', $user->id, [], $request);

        return response()->json([
            'success' => true,
            'message' => 'Kata sandi berhasil diperbarui.',
        ]);
    }

    private function formatCaterProfile(User $user): array
    {
        return [
            'id' => $user->id,
            'name' => $user->name,
            'username' => $user->username,
            'role' => $user->role?->name,
            'role_label' => $user->role?->label,
            'jalur_penugasan' => $user->penugasanCater->map(fn ($p) => [
                'jalur_id' => $p->jalur_id,
                'kode_jalur' => $p->jalur?->kode_jalur,
                'nama_jalur' => $p->jalur?->nama_jalur,
            ])->values()->all(),
        ];
    }
}
