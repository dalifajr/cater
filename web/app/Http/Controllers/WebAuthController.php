<?php

namespace App\Http\Controllers;

use App\Models\Role;
use App\Models\User;
use App\Services\AuditLogger;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Auth;
use Illuminate\Support\Facades\Hash;
use Illuminate\View\View;

class WebAuthController extends Controller
{
    public function showLogin(): View|RedirectResponse
    {
        if (Auth::check()) {
            return $this->redirectByRole(Auth::user());
        }
        return view('auth.login');
    }

    public function login(Request $request): RedirectResponse
    {
        $credentials = $request->validate([
            'username' => ['required', 'string', 'max:64'],
            'password' => ['required', 'string'],
        ]);

        $identifier = trim($credentials['username']);
        /** @var User|null $user */
        $user = User::with('role')
            ->where('username', $identifier)
            ->orWhere('email', $identifier)
            ->first();

        if (!$user || !Hash::check($credentials['password'], $user->password)) {
            AuditLogger::recordLogin($user?->id, $identifier, 'web', false, 'Kredensial salah', $request);
            return back()
                ->withInput($request->only('username'))
                ->withErrors(['username' => 'Username atau kata sandi tidak sesuai.']);
        }

        if (!$user->is_active) {
            AuditLogger::recordLogin($user->id, $identifier, 'web', false, 'Akun nonaktif', $request);
            return back()
                ->withInput($request->only('username'))
                ->withErrors(['username' => 'Akun Anda sedang dinonaktifkan oleh Administrator.']);
        }

        // Pemisahan platform Proposal v62: Cater khusus Aplikasi Android
        if ($user->hasRole(Role::CATER)) {
            AuditLogger::recordLogin($user->id, $identifier, 'web', false, 'Cater mencoba login web', $request);
            return back()
                ->withInput($request->only('username'))
                ->withErrors(['username' => 'Akun Pencatat Meter (Cater) hanya dapat login melalui Aplikasi Android KP-SPAMS Tirta Tama.']);
        }

        if (!$user->hasRole(Role::ADMIN, Role::BENDAHARA, Role::PIMPINAN)) {
            AuditLogger::recordLogin($user->id, $identifier, 'web', false, 'Peran tidak dikenali', $request);
            return back()->withErrors(['username' => 'Akun tidak memiliki peran internal yang valid.']);
        }

        Auth::login($user, $request->boolean('remember'));
        $request->session()->regenerate();

        AuditLogger::recordLogin($user->id, $identifier, 'web', true, 'Login berhasil', $request);
        AuditLogger::log('web_login', $user->id, 'user', $user->id, ['role' => $user->roleName()], $request);

        return $this->redirectByRole($user);
    }

    public function logout(Request $request): RedirectResponse
    {
        $actorId = Auth::id();
        AuditLogger::log('web_logout', $actorId, 'user', $actorId, [], $request);

        Auth::logout();
        $request->session()->invalidate();
        $request->session()->regenerateToken();

        return redirect()->route('login')->with('success', 'Anda telah keluar dari sistem.');
    }

    private function redirectByRole(User $user): RedirectResponse
    {
        $user->loadMissing('role');
        return match ($user->roleName()) {
            Role::ADMIN => redirect()->route('admin.dashboard'),
            Role::BENDAHARA => redirect()->route('bendahara.dashboard'),
            Role::PIMPINAN => redirect()->route('pimpinan.dashboard'),
            default => redirect()->route('home'),
        };
    }
}
