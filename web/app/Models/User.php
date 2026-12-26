<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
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
        'password',
        'is_active',
        'theme_mode',
        'theme_color',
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

    public function role(): BelongsTo
    {
        return $this->belongsTo(Role::class);
    }

    public function penugasanCater(): HasMany
    {
        return $this->hasMany(PenugasanCater::class, 'user_id');
    }

    public function activeJalurIds(): array
    {
        return $this->penugasanCater()
            ->where('is_active', true)
            ->pluck('jalur_id')
            ->all();
    }

    public function roleName(): ?string
    {
        return $this->role?->name;
    }

    public function hasRole(string ...$roles): bool
    {
        $current = $this->roleName();
        return $current !== null && in_array($current, $roles, true);
    }
}
