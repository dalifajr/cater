<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\Relations\HasOne;

class Pelanggan extends Model
{
    protected $table = 'pelanggan';

    protected $fillable = [
        'nomor_id_pelanggan',
        'nomor_meter',
        'jalur_id',
        'urutan_jalur',
        'golongan_id',
        'nama_lengkap',
        'alamat',
        'nomor_telepon',
        'stan_awal',
        'status',
    ];

    protected function casts(): array
    {
        return [
            'urutan_jalur' => 'integer',
            'stan_awal' => 'integer',
        ];
    }

    public function jalur(): BelongsTo
    {
        return $this->belongsTo(Jalur::class, 'jalur_id');
    }

    public function golongan(): BelongsTo
    {
        return $this->belongsTo(Golongan::class, 'golongan_id');
    }

    public function pembacaanMeter(): HasMany
    {
        return $this->hasMany(PembacaanMeter::class, 'pelanggan_id');
    }

    public function latestReading(): HasOne
    {
        return $this->hasOne(PembacaanMeter::class, 'pelanggan_id')
            ->latestOfMany('id');
    }

    public function tagihan(): HasMany
    {
        return $this->hasMany(Tagihan::class, 'pelanggan_id');
    }

    /**
     * Penyamaran nama untuk Portal Pelanggan Tanpa Login (Privasi Proposal Bab 2.11).
     */
    public function maskedName(): string
    {
        $parts = preg_split('/\s+/', trim($this->nama_lengkap)) ?: [];
        return implode(' ', array_map(function (string $word): string {
            $len = mb_strlen($word);
            if ($len <= 2) {
                return mb_substr($word, 0, 1) . '*';
            }
            return mb_substr($word, 0, 2) . str_repeat('*', min($len - 2, 5));
        }, $parts));
    }

    public function maskedAddress(): string
    {
        $addr = trim($this->alamat);
        if (mb_strlen($addr) <= 12) {
            return mb_substr($addr, 0, 6) . ' ***';
        }
        return mb_substr($addr, 0, 14) . ' ***';
    }
}
