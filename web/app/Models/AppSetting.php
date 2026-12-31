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
}
