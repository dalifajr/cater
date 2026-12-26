<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasOne;

class PembacaanMeter extends Model
{
    protected $table = 'pembacaan_meter';

    protected $fillable = [
        'client_submission_id',
        'pelanggan_id',
        'cater_id',
        'periode',
        'tanggal_baca',
        'stan_lalu',
        'stan_kini',
        'pemakaian_m3',
        'tipe_pembacaan',
        'catatan_pengecualian',
        'status_validasi',
    ];

    protected function casts(): array
    {
        return [
            'tanggal_baca' => 'datetime',
            'stan_lalu' => 'integer',
            'stan_kini' => 'integer',
            'pemakaian_m3' => 'integer',
        ];
    }

    public function pelanggan(): BelongsTo
    {
        return $this->belongsTo(Pelanggan::class, 'pelanggan_id');
    }

    public function cater(): BelongsTo
    {
        return $this->belongsTo(User::class, 'cater_id');
    }

    public function fotoMeter(): HasOne
    {
        return $this->hasOne(FotoMeter::class, 'pembacaan_meter_id');
    }

    public function tagihan(): HasOne
    {
        return $this->hasOne(Tagihan::class, 'pembacaan_meter_id');
    }
}
