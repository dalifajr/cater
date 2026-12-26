<?php

namespace App\Services;

use App\Models\AuditLog;
use App\Models\LoginHistory;
use Illuminate\Http\Request;

class AuditLogger
{
    public static function log(
        string $action,
        ?int $actorId = null,
        ?string $entityType = null,
        ?int $entityId = null,
        array $metadata = [],
        ?Request $request = null
    ): void {
        try {
            $req = $request ?? (app()->bound('request') ? request() : null);
            AuditLog::create([
                'actor_id' => $actorId,
                'action' => $action,
                'entity_type' => $entityType,
                'entity_id' => $entityId,
                'ip_address' => $req?->ip(),
                'user_agent' => $req ? mb_substr((string) $req->userAgent(), 0, 250) : null,
                'metadata' => $metadata,
            ]);
        } catch (\Throwable) {
            // Audit log tidak boleh menjatuhkan transaksi utama
        }
    }

    public static function recordLogin(
        ?int $userId,
        string $usernameAttempt,
        string $platform,
        bool $success,
        ?string $reason = null,
        ?Request $request = null
    ): void {
        try {
            $req = $request ?? (app()->bound('request') ? request() : null);
            LoginHistory::create([
                'user_id' => $userId,
                'username_attempt' => mb_substr($usernameAttempt, 0, 64),
                'platform' => $platform,
                'success' => $success,
                'reason' => $reason ? mb_substr($reason, 0, 120) : null,
                'ip_address' => $req?->ip(),
                'user_agent' => $req ? mb_substr((string) $req->userAgent(), 0, 250) : null,
            ]);
        } catch (\Throwable) {
            // Non-blocking
        }
    }
}
