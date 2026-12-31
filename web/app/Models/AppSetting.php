<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Support\Facades\Schema;

class AppSetting extends Model
{
    public const REQUIRE_TARIF_APPROVAL = 'require_tarif_approval';
    public const AUTO_PERIOD_ROLLOVER = 'auto_period_rollover';
    public const CATER_CUSTOMER_WRITE_ENABLED = 'cater_customer_write_enabled';
    public const TTD_PIMPINAN_USER_ID = 'ttd_pimpinan_user_id';
    public const TTD_BENDAHARA_USER_ID = 'ttd_bendahara_user_id';

    protected $table = 'system_settings';

    protected $fillable = [
        'key',
        'value',
        'updated_by',
    ];

    public function updater(): BelongsTo
    {
        return $this->belongsTo(User::class, 'updated_by');
    }

    public static function defaults(): array
    {
        return [
            self::REQUIRE_TARIF_APPROVAL => false,
            self::AUTO_PERIOD_ROLLOVER => true,
            self::CATER_CUSTOMER_WRITE_ENABLED => false,
        ];
    }

    public static function getBool(string $key, ?bool $fallback = null): bool
    {
        $default = $fallback ?? (self::defaults()[$key] ?? false);

        try {
            if (! Schema::hasTable('system_settings')) {
                return $default;
            }
            $row = static::where('key', $key)->first();
            if (! $row || $row->value === null) {
                return $default;
            }
            return in_array(strtolower(trim((string) $row->value)), ['1', 'true', 'yes', 'on'], true);
        } catch (\Throwable) {
            return $default;
        }
    }

    public static function setBool(string $key, bool $value, ?int $actorId = null): void
    {
        if (! Schema::hasTable('system_settings')) {
            return;
        }
        static::updateOrCreate(
            ['key' => $key],
            [
                'value' => $value ? '1' : '0',
                'updated_by' => $actorId,
            ]
        );
    }

    public static function getInt(string $key): ?int
    {
        try {
            if (! Schema::hasTable('system_settings')) {
                return null;
            }
            $row = static::where('key', $key)->first();
            if (! $row || $row->value === null || trim((string) $row->value) === '') {
                return null;
            }
            $val = (int) $row->value;
            return $val > 0 ? $val : null;
        } catch (\Throwable) {
            return null;
        }
    }

    public static function setInt(string $key, ?int $value, ?int $actorId = null): void
    {
        if (! Schema::hasTable('system_settings')) {
            return;
        }
        static::updateOrCreate(
            ['key' => $key],
            [
                'value' => ($value !== null && $value > 0) ? (string) $value : null,
                'updated_by' => $actorId,
            ]
        );
    }

    /**
     * @return array<string, bool>
     */
    public static function allFlags(): array
    {
        $flags = self::defaults();
        try {
            if (! Schema::hasTable('system_settings')) {
                return $flags;
            }
            $rows = static::whereIn('key', array_keys($flags))->get();
            foreach ($rows as $row) {
                $flags[$row->key] = in_array(
                    strtolower(trim((string) $row->value)),
                    ['1', 'true', 'yes', 'on'],
                    true
                );
            }
        } catch (\Throwable) {
            // fallback ke default aman
        }

        return $flags;
    }

    /**
     * Daftar kandidat penanda tangan resmi untuk Ketua (Pimpinan) & Bendahara,
     * serta ID bawaan yang ditetapkan Admin.
     */
    public static function signatoryPayload(): array
    {
        $pimpinanUsers = User::withRole(Role::PIMPINAN)
            ->where('is_active', true)
            ->orderBy('id')
            ->get(['id', 'name', 'username'])
            ->map(fn (User $u) => [
                'id' => $u->id,
                'name' => $u->name,
                'username' => $u->username,
            ])->values()->all();

        $bendaharaUsers = User::withRole(Role::BENDAHARA)
            ->where('is_active', true)
            ->orderBy('id')
            ->get(['id', 'name', 'username'])
            ->map(fn (User $u) => [
                'id' => $u->id,
                'name' => $u->name,
                'username' => $u->username,
            ])->values()->all();

        $defaultPimpinanId = self::getInt(self::TTD_PIMPINAN_USER_ID)
            ?? ($pimpinanUsers[0]['id'] ?? null);
        $defaultBendaharaId = self::getInt(self::TTD_BENDAHARA_USER_ID)
            ?? ($bendaharaUsers[0]['id'] ?? null);

        return [
            'ttd_pimpinan_user_id' => $defaultPimpinanId,
            'ttd_bendahara_user_id' => $defaultBendaharaId,
            'pimpinan_candidates' => $pimpinanUsers,
            'bendahara_candidates' => $bendaharaUsers,
            'has_signatory_conflict' => $defaultPimpinanId !== null && $defaultPimpinanId === $defaultBendaharaId,
        ];
    }

    public static function resolveSignatoryName(string $roleName, ?int $overrideUserId = null, ?User $fallbackActor = null): string
    {
        if ($overrideUserId !== null && $overrideUserId > 0) {
            $u = User::find($overrideUserId);
            if ($u) {
                return $u->name;
            }
        }

        $settingKey = $roleName === Role::PIMPINAN
            ? self::TTD_PIMPINAN_USER_ID
            : self::TTD_BENDAHARA_USER_ID;
        $configuredId = self::getInt($settingKey);
        if ($configuredId !== null) {
            $u = User::find($configuredId);
            if ($u) {
                return $u->name;
            }
        }

        $firstRoleUser = User::withRole($roleName)
            ->where('is_active', true)
            ->orderBy('id')
            ->first();
        if ($firstRoleUser) {
            return $firstRoleUser->name;
        }

        if ($fallbackActor) {
            return $fallbackActor->name;
        }

        return $roleName === Role::PIMPINAN ? 'Ketua KP-SPAMS Tirta Tama' : 'Bendahara KP-SPAMS Tirta Tama';
    }
}
