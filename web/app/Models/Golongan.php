<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\Relations\HasOne;

class Golongan extends Model
{
    protected $table = 'golongan';

    protected $fillable = ['kode_golongan', 'nama_golongan', 'deskripsi'];

    public function versiTarif(): HasMany
    {
        return $this->hasMany(VersiTarif::class, 'golongan_id');
    }

    public function activeTarif(): HasOne
    {
        return $this->hasOne(VersiTarif::class, 'golongan_id')
            ->where('status', 'aktif')
            ->latestOfMany('nomor_versi');
    }

    public function pelanggan(): HasMany
    {
        return $this->hasMany(Pelanggan::class, 'golongan_id');
    }
}
