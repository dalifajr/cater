<?php

namespace App\Console\Commands;

use App\Models\User;
use Illuminate\Console\Command;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Str;

/**
 * Manajemen darurat akun internal dari CLI VPS (`app reset-admin`).
 * Diadaptasi dari pola `webpanel:admin` pada vpnxray-main.
 */
class AppAdminCommand extends Command
{
    protected $signature = 'app:admin
        {action : status | reset}
        {identifier? : Email atau username akun yang akan di-reset}
        {--password= : Password baru (kosongkan untuk auto-generate)}
        {--json : Keluaran dalam format JSON}';

    protected $description = 'Status & reset password akun internal KP-SPAMS Tirta Tama dari CLI VPS';

    public function handle(): int
    {
        $action = strtolower((string) $this->argument('action'));

        if ($action === 'status') {
            $users = User::query()
                ->select(['id', 'name', 'email', 'created_at'])
                ->orderBy('id')
                ->limit(25)
                ->get();

            if ($this->option('json')) {
                $this->line(json_encode([
                    'ok' => true,
                    'count' => $users->count(),
                    'users' => $users->toArray(),
                ], JSON_PRETTY_PRINT));
                return self::SUCCESS;
            }

            if ($users->isEmpty()) {
                $this->warn('Belum ada akun internal terdaftar.');
                return self::SUCCESS;
            }

            $this->table(
                ['ID', 'Nama', 'Email / Login', 'Dibuat'],
                $users->map(fn ($u) => [$u->id, $u->name, $u->email, (string) $u->created_at])->all()
            );
            return self::SUCCESS;
        }

        if ($action === 'reset') {
            $identifier = (string) ($this->argument('identifier') ?? '');
            if ($identifier === '') {
                $this->error('Masukkan email atau username target.');
                return self::FAILURE;
            }

            $user = User::query()
                ->where('email', $identifier)
                ->orWhere('name', $identifier)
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
                    'email' => $user->email,
                    'password' => $newPassword,
                ], JSON_PRETTY_PRINT));
                return self::SUCCESS;
            }

            $this->info("Password untuk {$user->name} ({$user->email}) berhasil di-reset.");
            $this->line("Password baru: {$newPassword}");
            return self::SUCCESS;
        }

        $this->error("Aksi tidak dikenal: {$action}. Gunakan 'status' atau 'reset'.");
        return self::FAILURE;
    }
}
