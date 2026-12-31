<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Builder;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Foundation\Auth\User as Authenticatable;
use Illuminate\Notifications\Notifiable;
use Laravel\Sanctum\HasApiTokens;

class User extends Authenticatable
{
    use HasApiTokens, HasFactory, Notifiable;

    protected $fillable = [
        'role_id',
        'name',
        'username',
        'email',
        'phone',
        'password',
        'is_active',
        'theme_mode',
        'theme_color',
        'avatar_path',
    ];

    protected $hidden = [
        'password',
        'remember_token',
    ];

    protected function casts(): array
    {
        return [
            'email_verified_at' => 'datetime',
            'password' => 'hashed',
            'is_active' => 'boolean',
        ];
    }

    /**
     * Peran utama (primary role) untuk kompatibilitas balik relasi lama.
     */
    public function role(): BelongsTo
    {
        return $this->belongsTo(Role::class);
    }

    /**
     * Multi-role: satu pengguna dapat memiliki 1 atau lebih peran sekaligus
     * (contoh: Gunadi memiliki peran Pimpinan + Bendahara).
     */
    public function roles(): BelongsToMany
    {
        return $this->belongsToMany(Role::class, 'role_user')->withTimestamps();
    }

    public function penugasanCater(): HasMany
    {
        return $this->hasMany(PenugasanCater::class, 'user_id');
    }

    public function activeJalurIds(): array
    {
        // Admin otomatis memiliki akses penuh ke seluruh jalur operasional aktif untuk Cater langsung
        if ($this->hasRole(Role::ADMIN)) {
            return Jalur::where('is_active', true)
                ->orderBy('kode_jalur')
                ->pluck('id')
                ->map(fn ($id) => (int) $id)
                ->all();
        }

        return $this->penugasanCater()
            ->where('is_active', true)
            ->pluck('jalur_id')
            ->map(fn ($id) => (int) $id)
            ->all();
    }

    public static function normalizePhone(?string $raw): ?string
    {
        if ($raw === null) {
            return null;
        }
        $digits = preg_replace('/\D+/', '', trim($raw));
        if ($digits === null || $digits === '') {
            return null;
        }
        if (str_starts_with($digits, '62')) {
            return '0' . substr($digits, 2);
        }
        if (str_starts_with($digits, '8')) {
            return '0' . $digits;
        }
        return $digits;
    }

    /**
     * Daftar varian nomor telepon (08xx dan 628xx) untuk pencarian login fleksibel.
     *
     * @return array<int, string>
     */
    public static function phoneLookupVariants(string $raw): array
    {
        $clean = trim($raw);
        $digits = preg_replace('/\D+/', '', $clean) ?? '';
        if ($digits === '' || strlen($digits) < 8) {
            return [];
        }
        $variants = [$clean, $digits];
        $norm = self::normalizePhone($digits);
        if ($norm !== null) {
            $variants[] = $norm;
            if (str_starts_with($norm, '0')) {
                $variants[] = '62' . substr($norm, 1);
                $variants[] = '+62' . substr($norm, 1);
            }
        }
        return array_values(array_unique(array_filter($variants)));
    }

    public function avatarUrl(): ?string
    {
        if (! $this->id || ! $this->avatar_path) {
            return null;
        }
        $ts = $this->updated_at ? $this->updated_at->timestamp : time();
        return route('api.v1.media.avatar', ['user' => $this->id]) . '?v=' . $ts;
    }

    /**
     * Daftar seluruh nama peran aktif milik pengguna (pivot + fallback primary role_id).
     *
     * @return array<int, string>
     */
    public function roleNames(): array
    {
        $names = [];

        if ($this->relationLoaded('roles')) {
            $names = $this->roles->pluck('name')->all();
        } elseif ($this->exists) {
            $names = $this->roles()->pluck('name')->all();
        }

        if (empty($names)) {
            $primary = $this->role?->name;
            if ($primary !== null) {
                $names[] = $primary;
            }
        }

        return array_values(array_unique(array_filter($names)));
    }

    /**
     * Daftar label peran manusiawi sesuai urutan peran pengguna.
     *
     * @return array<int, string>
     */
    public function roleLabels(): array
    {
        $rolesCol = $this->relationLoaded('roles') ? $this->roles : $this->roles()->get();
        if ($rolesCol->isNotEmpty()) {
            return $rolesCol->pluck('label')->values()->all();
        }

        return $this->role?->label ? [$this->role->label] : [];
    }

    public function roleName(): ?string
    {
        $names = $this->roleNames();
        return $names[0] ?? $this->role?->name;
    }

    public function hasRole(string ...$roles): bool
    {
        $assigned = $this->roleNames();
        if (empty($assigned)) {
            return false;
        }

        return count(array_intersect($assigned, $roles)) > 0;
    }

    public function isMultiRole(): bool
    {
        return count($this->roleNames()) > 1;
    }

    /**
     * Sinkronisasi daftar role_id (multi-role) sekaligus menyelaraskan users.role_id primer.
     *
     * @param array<int, int|string> $roleIds
     */
    public function syncRoles(array $roleIds): void
    {
        $cleanIds = array_values(array_unique(array_map('intval', $roleIds)));
        if (empty($cleanIds)) {
            return;
        }

        if ((int) $this->role_id !== $cleanIds[0]) {
            $this->forceFill(['role_id' => $cleanIds[0]])->save();
        }

        $this->roles()->sync($cleanIds);
        $this->unsetRelation('roles');
        $this->unsetRelation('role');
    }

    /**
     * Query scope: cari semua user yang memiliki salah satu peran tertentu (mendukung multi-role + fallback role_id).
     */
    public function scopeWithRole(Builder $query, string ...$roleNames): Builder
    {
        return $query->where(function (Builder $q) use ($roleNames) {
            $q->whereHas('roles', fn (Builder $rq) => $rq->whereIn('name', $roleNames))
                ->orWhereHas('role', fn (Builder $rq) => $rq->whereIn('name', $roleNames));
        });
    }
}
