<?php

namespace App\Http\Controllers\Admin;

use App\Http\Controllers\Controller;
use App\Models\AuditLog;
use App\Models\FotoMeter;
use App\Models\Pelanggan;
use App\Models\PembacaanMeter;
use App\Models\Tagihan;
use App\Models\TransaksiPaymentGateway;
use App\Services\AuditLogger;
use App\Services\MidtransService;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\File;
use Illuminate\Support\Facades\Process;
use Illuminate\View\View;
use Symfony\Component\HttpFoundation\BinaryFileResponse;

class SystemHealthController extends Controller
{
    public function __construct(
        protected MidtransService $midtrans,
    ) {
    }

    private function backupDir(): string
    {
        $dir = storage_path('app/backups');
        if (! is_dir($dir)) {
            @mkdir($dir, 0775, true);
        }
        return $dir;
    }

    public function index(): View
    {
        $dbStart = microtime(true);
        $dbStatus = 'ok';
        $dbError = null;
        try {
            DB::select('SELECT 1');
        } catch (\Throwable $e) {
            $dbStatus = 'error';
            $dbError = $e->getMessage();
        }
        $dbLatencyMs = round((microtime(true) - $dbStart) * 1000, 1);

        // Disk & ukuran folder foto meter
        $storageRoot = storage_path();
        $diskFree = @disk_free_space($storageRoot) ?: 0;
        $diskTotal = @disk_total_space($storageRoot) ?: 0;
        $diskUsedPct = $diskTotal > 0 ? round((($diskTotal - $diskFree) / $diskTotal) * 100, 1) : 0.0;

        $photoDir = storage_path('app/public/meter-photos');
        $photoBytes = 0;
        $photoFiles = 0;
        if (is_dir($photoDir)) {
            foreach (File::allFiles($photoDir) as $f) {
                $photoBytes += $f->getSize();
                $photoFiles++;
            }
        }

        // Daftar arsip backup dari storage/app/backups (+ /var/backups/cater-kpspams jika terbaca di VPS)
        $backups = $this->listBackups();

        $gitCommit = '-';
        try {
            $git = Process::path(base_path('..'))->timeout(3)->run('git rev-parse --short HEAD');
            if ($git->successful()) {
                $gitCommit = trim($git->output()) ?: '-';
            }
        } catch (\Throwable) {
        }

        $stats = [
            'laravel_version' => app()->version(),
            'php_version' => PHP_VERSION,
            'os' => PHP_OS_FAMILY . ' (' . php_uname('m') . ')',
            'environment' => app()->environment(),
            'timezone' => config('app.timezone'),
            'db_connection' => config('database.default'),
            'db_status' => $dbStatus,
            'db_error' => $dbError,
            'db_latency_ms' => $dbLatencyMs,
            'disk_free_gb' => round($diskFree / (1024 ** 3), 2),
            'disk_total_gb' => round($diskTotal / (1024 ** 3), 2),
            'disk_used_pct' => $diskUsedPct,
            'photo_files' => $photoFiles,
            'photo_mb' => round($photoBytes / (1024 * 1024), 2),
            'midtrans_configured' => $this->midtrans->isConfigured(),
            'midtrans_production' => $this->midtrans->isProduction(),
            'git_commit' => $gitCommit,
            'counts' => [
                'pelanggan' => Pelanggan::count(),
                'pembacaan' => PembacaanMeter::count(),
                'foto_meter' => FotoMeter::count(),
                'tagihan' => Tagihan::count(),
                'midtrans_tx' => TransaksiPaymentGateway::count(),
                'audit_logs' => AuditLog::count(),
            ],
        ];

        return view('admin.sistem', compact('stats', 'backups'));
    }

    public function createBackup(Request $request): RedirectResponse
    {
        $dir = $this->backupDir();
        $ts = now()->format('Ymd_His');
        $conn = config('database.default');

        try {
            if ($conn === 'mysql') {
                $dbName = (string) config('database.connections.mysql.database');
                $dbHost = (string) config('database.connections.mysql.host', '127.0.0.1');
                $dbPort = (string) config('database.connections.mysql.port', '3306');
                $dbUser = (string) config('database.connections.mysql.username');
                $dbPass = (string) config('database.connections.mysql.password', '');

                $filename = "db_{$dbName}_{$ts}.sql.gz";
                $targetPath = $dir . DIRECTORY_SEPARATOR . $filename;

                $cmd = [
                    'mysqldump',
                    '--host=' . $dbHost,
                    '--port=' . $dbPort,
                    '--user=' . $dbUser,
                    '--single-transaction',
                    '--no-tablespaces',
                    '--quick',
                    $dbName,
                ];

                $res = Process::env(['MYSQL_PWD' => $dbPass])->timeout(120)->run($cmd);
                if (! $res->successful() || $res->output() === '') {
                    return back()->with('error', 'Backup MySQL gagal: ' . trim($res->errorOutput() ?: 'Pastikan mysqldump tersedia di server.'));
                }

                file_put_contents($targetPath, gzencode($res->output(), 9));
            } elseif ($conn === 'sqlite') {
                $sqlitePath = (string) config('database.connections.sqlite.database');
                $filename = "sqlite_kpspams_{$ts}.sqlite.gz";
                $targetPath = $dir . DIRECTORY_SEPARATOR . $filename;

                if ($sqlitePath === ':memory:' || ! is_file($sqlitePath)) {
                    // Fallback JSON snapshot aman untuk in-memory test environment
                    $filename = "snapshot_kpspams_{$ts}.json.gz";
                    $targetPath = $dir . DIRECTORY_SEPARATOR . $filename;
                    $snapshot = json_encode([
                        'generated_at' => now()->toIso8601String(),
                        'pelanggan_count' => Pelanggan::count(),
                        'tagihan_count' => Tagihan::count(),
                    ], JSON_PRETTY_PRINT);
                    file_put_contents($targetPath, gzencode((string) $snapshot, 9));
                } else {
                    file_put_contents($targetPath, gzencode((string) file_get_contents($sqlitePath), 9));
                }
            } else {
                return back()->with('error', "Driver database '{$conn}' belum didukung untuk backup otomatis.");
            }

            AuditLogger::log('admin_create_backup', $request->user()->id, 'system_backup', null, [
                'filename' => $filename,
                'driver' => $conn,
            ], $request);

            return back()->with('success', "Backup database {$filename} berhasil dibuat.");
        } catch (\Throwable $e) {
            return back()->with('error', 'Gagal membuat backup: ' . $e->getMessage());
        }
    }

    public function downloadBackup(string $filename): BinaryFileResponse
    {
        $safe = $this->resolveSafeBackupPath($filename);
        if (! $safe) {
            abort(404, 'Arsip backup tidak ditemukan.');
        }

        return response()->download($safe, basename($safe));
    }

    public function deleteBackup(Request $request, string $filename): RedirectResponse
    {
        $clean = basename($filename);
        if ($clean !== $filename || ! preg_match('/^[A-Za-z0-9._-]+\.(sql\.gz|sqlite\.gz|json\.gz|tar\.gz)$/', $clean)) {
            return back()->with('error', 'Nama file backup tidak valid.');
        }

        $path = $this->backupDir() . DIRECTORY_SEPARATOR . $clean;
        if (! is_file($path)) {
            return back()->with('error', 'Arsip backup tidak ditemukan di storage aplikasi (arsip /var/backups dikelola via CLI VPS).');
        }

        @unlink($path);
        AuditLogger::log('admin_delete_backup', $request->user()->id, 'system_backup', null, [
            'filename' => $clean,
        ], $request);

        return back()->with('success', "Arsip backup {$clean} berhasil dihapus.");
    }

    public function clearCache(Request $request): RedirectResponse
    {
        Artisan::call('optimize:clear');
        AuditLogger::log('admin_clear_cache', $request->user()->id, 'system', null, [], $request);
        return back()->with('success', 'Cache konfigurasi, rute, dan tampilan Laravel berhasil dibersihkan.');
    }

    private function resolveSafeBackupPath(string $filename): ?string
    {
        $clean = basename($filename);
        if ($clean !== $filename || ! preg_match('/^[A-Za-z0-9._-]+\.(sql\.gz|sqlite\.gz|json\.gz|tar\.gz)$/', $clean)) {
            return null;
        }

        $localPath = $this->backupDir() . DIRECTORY_SEPARATOR . $clean;
        if (is_file($localPath)) {
            return $localPath;
        }

        $vpsPath = '/var/backups/cater-kpspams/' . $clean;
        if (is_file($vpsPath) && is_readable($vpsPath)) {
            return $vpsPath;
        }

        return null;
    }

    private function listBackups(): array
    {
        $dirs = [
            ['path' => $this->backupDir(), 'source' => 'Web Panel', 'deletable' => true],
            ['path' => '/var/backups/cater-kpspams', 'source' => 'VPS Timer', 'deletable' => false],
        ];

        $items = [];
        foreach ($dirs as $d) {
            if (! is_dir($d['path']) || ! is_readable($d['path'])) {
                continue;
            }
            foreach (File::files($d['path']) as $file) {
                $name = $file->getFilename();
                if (! preg_match('/\.(sql\.gz|sqlite\.gz|json\.gz|tar\.gz)$/', $name)) {
                    continue;
                }
                $items[] = [
                    'name' => $name,
                    'size_kb' => round($file->getSize() / 1024, 1),
                    'modified_at' => date('d M Y, H:i', $file->getMTime()),
                    'mtime' => $file->getMTime(),
                    'source' => $d['source'],
                    'deletable' => $d['deletable'],
                ];
            }
        }

        usort($items, fn ($a, $b) => $b['mtime'] <=> $a['mtime']);
        return array_slice($items, 0, 30);
    }
}
