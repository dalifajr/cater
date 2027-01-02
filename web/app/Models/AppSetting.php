<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\Str;

class AppSetting extends Model
{
    public const REQUIRE_TARIF_APPROVAL = 'require_tarif_approval';
    public const AUTO_PERIOD_ROLLOVER = 'auto_period_rollover';
    public const CATER_CUSTOMER_WRITE_ENABLED = 'cater_customer_write_enabled';
    public const PAYMENT_GATEWAY_ENABLED = 'payment_gateway_enabled';
    public const SKIP_SETORAN_APPROVAL = 'skip_setoran_approval';

    public const DUE_DATE_DAY = 'due_date_day';
    public const DUE_DATE_MONTH_OFFSET = 'due_date_month_offset';
    public const METER_UNIT = 'meter_unit';
    public const REQUIRE_METER_PHOTO = 'require_meter_photo';

    public const ORG_NAME = 'org_name';
    public const ORG_ADDRESS = 'org_address';
    public const ORG_VILLAGE = 'org_village';
    public const ORG_VILLAGE_ID = 'org_village_id';
    public const ORG_DISTRICT = 'org_district';
    public const ORG_DISTRICT_ID = 'org_district_id';
    public const ORG_REGENCY = 'org_regency';
    public const ORG_REGENCY_ID = 'org_regency_id';
    public const ORG_PROVINCE = 'org_province';
    public const ORG_PROVINCE_ID = 'org_province_id';
    public const ORG_POSTAL_CODE = 'org_postal_code';
    public const ORG_LOGO_MODE = 'org_logo_mode'; // preset | upload
    public const ORG_LOGO_PRESET = 'org_logo_preset';
    public const ORG_LOGO_PATH = 'org_logo_path';

    public const TTD_PIMPINAN_USER_ID = 'ttd_pimpinan_user_id';
    public const TTD_BENDAHARA_USER_ID = 'ttd_bendahara_user_id';

    public const LAST_AUTO_ROLLOVER_PERIOD = 'last_auto_rollover_period';
    public const QRIS_STATIC_PAYLOAD = 'qris_static_payload';
    public const QRIS_MERCHANT_NAME = 'qris_merchant_name';
    public const QRIS_MERCHANT_CITY = 'qris_merchant_city';
    public const QRIS_IMAGE_PATH = 'qris_image_path';
    public const ANDROID_LISTENER_SECRET = 'android_listener_secret';
    public const ANDROID_LISTENER_LAST_PING_AT = 'android_listener_last_ping_at';
    public const ANDROID_LISTENER_LAST_APP = 'android_listener_last_app';
    public const QRIS_EXPIRY_MINUTES = 'qris_expiry_minutes';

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
            self::PAYMENT_GATEWAY_ENABLED => true,
            self::SKIP_SETORAN_APPROVAL => false,
            self::REQUIRE_METER_PHOTO => true,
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

    public static function getInt(string $key, ?int $fallback = null): ?int
    {
        try {
            if (! Schema::hasTable('system_settings')) {
                return $fallback;
            }
            $row = static::where('key', $key)->first();
            if (! $row || $row->value === null || trim((string) $row->value) === '') {
                return $fallback;
            }
            $val = (int) $row->value;
            return $val > 0 ? $val : $fallback;
        } catch (\Throwable) {
            return $fallback;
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

    public static function getString(string $key, ?string $fallback = null): ?string
    {
        try {
            if (! Schema::hasTable('system_settings')) {
                return $fallback;
            }
            $row = static::where('key', $key)->first();
            if (! $row || $row->value === null || trim((string) $row->value) === '') {
                return $fallback;
            }
            return trim((string) $row->value);
        } catch (\Throwable) {
            return $fallback;
        }
    }

    public static function setString(string $key, ?string $value, ?int $actorId = null): void
    {
        if (! Schema::hasTable('system_settings')) {
            return;
        }
        $clean = $value !== null ? trim($value) : null;
        static::updateOrCreate(
            ['key' => $key],
            [
                'value' => ($clean !== null && $clean !== '') ? $clean : null,
                'updated_by' => $actorId,
            ]
        );
    }

    public static function ensureListenerSecret(?int $actorId = null): string
    {
        $existing = self::getString(self::ANDROID_LISTENER_SECRET);
        if ($existing !== null && strlen($existing) >= 4) {
            return $existing;
        }
        $secret = 'st_' . Str::random(32);
        self::setString(self::ANDROID_LISTENER_SECRET, $secret, $actorId);
        return $secret;
    }

    public static function recordListenerCommunication(?string $appLabel = null): void
    {
        self::setString(self::ANDROID_LISTENER_LAST_PING_AT, now()->toIso8601String());
        if ($appLabel !== null && trim($appLabel) !== '') {
            self::setString(self::ANDROID_LISTENER_LAST_APP, trim($appLabel));
        }
    }

    public static function clearListenerConnection(?int $actorId = null): void
    {
        self::setString(self::ANDROID_LISTENER_LAST_PING_AT, null, $actorId);
        self::setString(self::ANDROID_LISTENER_LAST_APP, null, $actorId);
    }

    /**
     * Pengaturan jatuh tempo pembayaran, satuan catat meter, & kewajiban foto stan meter.
     */
    public static function billingConfigPayload(): array
    {
        $day = self::getInt(self::DUE_DATE_DAY, 25) ?? 25;
        $day = min(max(1, $day), 31);
        $rawOffset = self::getString(self::DUE_DATE_MONTH_OFFSET, '0');
        $monthOffset = in_array((string) $rawOffset, ['0', '1'], true) ? (int) $rawOffset : 0;
        $unit = strtolower((string) self::getString(self::METER_UNIT, 'm3'));
        if (! in_array($unit, ['m3', 'liter'], true)) {
            $unit = 'm3';
        }

        return [
            'due_date_day' => $day,
            'due_date_month_offset' => $monthOffset,
            'meter_unit' => $unit,
            'meter_unit_label' => $unit === 'liter' ? 'liter' : 'm³',
            'require_meter_photo' => self::getBool(self::REQUIRE_METER_PHOTO, true),
        ];
    }

    /**
     * Hitung tanggal jatuh tempo (YYYY-MM-DD) berdasarkan periode tagihan YYYY-MM
     * dan konfigurasi jatuh tempo sistem (tanggal + bulan ini / berikutnya).
     */
    public static function resolveDueDateForPeriod(string $periode, int $fallbackDay = 25): string
    {
        $base = \Carbon\Carbon::createFromFormat('Y-m', $periode)->startOfMonth();
        $configuredDay = self::getInt(self::DUE_DATE_DAY);
        $rawOffset = self::getString(self::DUE_DATE_MONTH_OFFSET, '0');
        $monthOffset = in_array((string) $rawOffset, ['0', '1'], true) ? (int) $rawOffset : 0;

        $targetMonth = $base->copy()->addMonthsNoOverflow($monthOffset);
        $day = min(max(1, $configuredDay ?? $fallbackDay), $targetMonth->daysInMonth);

        return $targetMonth->day($day)->toDateString();
    }

    /**
     * Daftar 6 logo preset bebas hak cipta (buatan vektor lokal KP-SPAMS).
     *
     * @return list<array{id: string, label: string, url: string}>
     */
    public static function presetOrgLogos(): array
    {
        $items = [
            ['id' => 'tirta-tama-default.png', 'label' => 'Tirta Tama Asli'],
            ['id' => 'drop-circle.png', 'label' => 'Tetes Biru'],
            ['id' => 'waves-shield.png', 'label' => 'Perisai Air'],
            ['id' => 'leaf-water.png', 'label' => 'Air & Daun'],
            ['id' => 'faucet-clean.png', 'label' => 'Keran Bersih'],
            ['id' => 'sun-river.png', 'label' => 'Mentari & Sungai'],
        ];

        return array_map(fn (array $item) => [
            'id' => $item['id'],
            'label' => $item['label'],
            'url' => url('/images/kp-logos/' . $item['id']),
        ], $items);
    }

    public static function resolveOrgLogoFilePath(): ?string
    {
        $mode = self::getString(self::ORG_LOGO_MODE, 'preset');
        if ($mode === 'upload') {
            $path = self::getString(self::ORG_LOGO_PATH);
            if ($path !== null && \Illuminate\Support\Facades\Storage::disk('public')->exists($path)) {
                return \Illuminate\Support\Facades\Storage::disk('public')->path($path);
            }
        }

        $preset = self::getString(self::ORG_LOGO_PRESET, 'tirta-tama-default.png');
        $allowed = array_column(self::presetOrgLogos(), 'id');
        if (! in_array($preset, $allowed, true)) {
            $preset = 'tirta-tama-default.png';
        }
        $presetFile = public_path('images/kp-logos/' . $preset);
        if (is_file($presetFile) && is_readable($presetFile)) {
            return $presetFile;
        }

        $fallback = public_path('images/logo-tirta-tama.png');
        return (is_file($fallback) && is_readable($fallback)) ? $fallback : null;
    }

    public static function resolveOrgLogoDataUri(): ?string
    {
        $file = self::resolveOrgLogoFilePath();
        if (! $file || ! is_file($file) || ! is_readable($file)) {
            return null;
        }
        $ext = strtolower(pathinfo($file, PATHINFO_EXTENSION));
        $mime = match ($ext) {
            'jpg', 'jpeg' => 'image/jpeg',
            'webp' => 'image/webp',
            default => 'image/png',
        };

        return 'data:' . $mime . ';base64,' . base64_encode((string) file_get_contents($file));
    }

    /**
     * Profil lengkap Kelompok Pengelola (KP-SPAMS) untuk kop surat PDF, Excel & menu Konfigurasi.
     */
    public static function organizationProfilePayload(): array
    {
        $orgName = self::getString(self::ORG_NAME, 'KP-SPAMS Tirta Tama') ?? 'KP-SPAMS Tirta Tama';
        $address = self::getString(self::ORG_ADDRESS, 'Jl. Blok H RT003/RW004') ?? 'Jl. Blok H RT003/RW004';
        $village = self::getString(self::ORG_VILLAGE, 'Tanjung Makmur') ?? 'Tanjung Makmur';
        $district = self::getString(self::ORG_DISTRICT, 'Sinar Peninjauan') ?? 'Sinar Peninjauan';
        $regency = self::getString(self::ORG_REGENCY, 'Kabupaten Ogan Komering Ulu') ?? 'Kabupaten Ogan Komering Ulu';
        $province = self::getString(self::ORG_PROVINCE, 'Sumatera Selatan') ?? 'Sumatera Selatan';
        $postalCode = self::getString(self::ORG_POSTAL_CODE, '32191') ?? '32191';
        $logoMode = self::getString(self::ORG_LOGO_MODE, 'preset') === 'upload' ? 'upload' : 'preset';
        $logoPreset = self::getString(self::ORG_LOGO_PRESET, 'tirta-tama-default.png') ?? 'tirta-tama-default.png';
        $logoPath = self::getString(self::ORG_LOGO_PATH);

        $villageClean = preg_replace('/^(Desa|Kelurahan|Kel\.)\s+/i', '', trim($village)) ?: trim($village);
        $districtClean = preg_replace('/^(Kecamatan|Kec\.)\s+/i', '', trim($district)) ?: trim($district);

        $addressLineParts = array_filter([
            trim($address),
            $villageClean !== '' ? 'Desa ' . $villageClean : '',
            $districtClean !== '' ? 'Kec. ' . $districtClean : '',
            trim($postalCode) !== '' ? 'Kode Pos ' . trim($postalCode) : '',
        ]);

        return [
            'org_name' => $orgName,
            'org_address' => $address,
            'org_village' => $village,
            'org_village_id' => self::getString(self::ORG_VILLAGE_ID),
            'org_district' => $district,
            'org_district_id' => self::getString(self::ORG_DISTRICT_ID),
            'org_regency' => $regency,
            'org_regency_id' => self::getString(self::ORG_REGENCY_ID),
            'org_province' => $province,
            'org_province_id' => self::getString(self::ORG_PROVINCE_ID),
            'org_postal_code' => $postalCode,
            'org_logo_mode' => $logoMode,
            'org_logo_preset' => $logoPreset,
            'org_logo_has_upload' => $logoPath !== null && $logoPath !== '',
            'org_logo_url' => url('/api/v1/media/org-logo') . '?v=' . md5($logoMode . '|' . $logoPreset . '|' . ($logoPath ?? '')),
            'preset_logos' => self::presetOrgLogos(),
            'kop_line_desa_kec' => trim(($villageClean !== '' ? 'Desa ' . $villageClean . ' ' : '') . ($districtClean !== '' ? 'Kecamatan ' . $districtClean : '')),
            'kop_line_kab_prov' => trim($regency . ($province !== '' ? ' - ' . $province : '')),
            'kop_line_alamat' => implode('  ', $addressLineParts),
            'ttd_place' => $villageClean !== '' ? 'Desa ' . $villageClean : $regency,
        ];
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

    public static function gatewayConfigPayload(bool $includeSecret = false): array
    {
        $staticQris = self::getString(self::QRIS_STATIC_PAYLOAD);
        $merchantName = self::getString(self::QRIS_MERCHANT_NAME, 'KP-SPAMS Tirta Tama');
        $merchantCity = self::getString(self::QRIS_MERCHANT_CITY, 'OKU');
        $expiryMinutes = self::getInt(self::QRIS_EXPIRY_MINUTES, 30) ?? 30;
        $secret = $includeSecret ? self::ensureListenerSecret() : null;
        $lastPingAt = self::getString(self::ANDROID_LISTENER_LAST_PING_AT);
        $lastApp = self::getString(self::ANDROID_LISTENER_LAST_APP);

        return [
            'provider' => 'android_listener',
            'payment_gateway_enabled' => self::getBool(self::PAYMENT_GATEWAY_ENABLED, true),
            'qris_configured' => $staticQris !== null && $staticQris !== '',
            'merchant_name' => $merchantName,
            'merchant_city' => $merchantCity,
            'expiry_minutes' => $expiryMinutes,
            'qris_merchant_name' => $merchantName,
            'qris_merchant_city' => $merchantCity,
            'qris_expiry_minutes' => $expiryMinutes,
            'webhook_url' => url('/api/v1/webhooks/android-listener'),
            'listener_secret' => $secret,
            'listener_connected' => $lastPingAt !== null && $lastPingAt !== '',
            'listener_last_ping_at' => $lastPingAt,
            'listener_last_app' => $lastApp,
        ];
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
