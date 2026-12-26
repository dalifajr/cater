<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;

class Jalur extends Model
{
    protected $table = 'jalur';

    protected $fillable = ['kode_jalur', 'nama_jalur', 'deskripsi', 'is_active'];

    protected function casts(): array
    {
        return ['is_active' => 'boolean'];
    }

    public function pelanggan(): HasMany
    {
        return $this->hasMany(Pelanggan::class, 'jalur_id');
    }

    public function penugasan(): HasMany
    {
        return $this->hasMany(PenugasanCater::class, 'jalur_id');
    }

    public function activePenugasan(): HasMany
    {
        return $this->penugasan()->where('is_active', true);
    }
}
