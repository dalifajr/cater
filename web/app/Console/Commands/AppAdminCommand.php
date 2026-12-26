<?php

namespace App\Console\Commands;

use App\Models\User;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;

/**
 * Manajemen darurat akun internal dari CLI VPS (`app reset-admin`).
 */
class AppAdminCommand extends Command
{
    protected $signature = 'app:admin
        {action : status | reset}
        {identifier? : Username atau email akun yang akan di-reset}
        {--password= : Password baru (kosongkan untuk auto-generate)}
        {--json : Keluaran dalam format JSON}';

    protected $description = 'Status & reset password akun internal KP-SPAMS Tirta Tama dari CLI VPS';

    public function handle(): int
    {
        $action = strtolower((string) $this->argument('action'));

        if ($action === 'status') {
            $users = User::with('role')
                ->orderBy('id')
                ->limit(30)
                ->get();

            if ($this->option('json')) {
                $this->line(json_encode([
                    'ok' => true,
                    'count' => $users->count(),
                    'users' => $users->map(fn ($u) => [
                        'id' => $u->id,
                        'username' => $u->username,
                        'name' => $u->name,
                        'email' => $u->email,
                        'role' => $u->role?->name,
                        'is_active' => $u->is_active,
                    ])->all(),
                ], JSON_PRETTY_PRINT));
                return self::SUCCESS;
            }

            if ($users->isEmpty()) {
                $this->warn('Belum ada akun internal terdaftar.');
                return self::SUCCESS;
            }

            $this->table(
                ['ID', 'Username', 'Nama', 'Peran Tunggal', 'Aktif'],
                $users->map(fn ($u) => [
                    $u->id,
                    $u->username ?? '-',
                    $u->name,
                    $u->role?->label ?? '-',
                    $u->is_active ? 'YA' : 'NONAKTIF',
                ])->all()
            );
            return self::SUCCESS;
        }

        if ($action === 'reset') {
            $identifier = (string) ($this->argument('identifier') ?? '');
            if ($identifier === '') {
                $this->error('Masukkan username atau email target.');
                return self::FAILURE;
            }

            $user = User::query()
                ->where('username', $identifier)
                ->orWhere('email', $identifier)
                ->first();

            if (!$user) {
                $this->error("Akun '{$identifier}' tidak ditemukan.");
                return self::FAILURE;
            }

            $newPassword = (string) ($this->option('password') ?: Str::password(12, true, true, false));
            $user->forceFill(['password' => Hash::make($newPassword)])->save();

            if ($this->option('json')) {
                $this->line(json_encode([
                    'ok' => true,
                    'username' => $user->username,
                    'email' => $user->email,
                    'password' => $newPassword,
                ], JSON_PRETTY_PRINT));
                return self::SUCCESS;
            }

            $this->info("Password untuk {$user->name} ({$user->username} / {$user->email}) berhasil di-reset.");
            $this->line("Password baru: {$newPassword}");
            return self::SUCCESS;
        }

        $this->error("Aksi tidak dikenal: {$action}. Gunakan 'status' atau 'reset'.");
        return self::FAILURE;
    }
}
