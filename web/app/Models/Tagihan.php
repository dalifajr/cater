<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

class Tagihan extends Model
{
    protected $table = 'tagihan';

    protected $fillable = [
        'nomor_tagihan',
        'pelanggan_id',
        'pembacaan_meter_id',
        'versi_tarif_id',
        'periode',
        'pemakaian_m3',
        'tarif_per_m3_snapshot',
        'biaya_pemakaian',
        'biaya_abodemen',
        'biaya_tambahan',
        'subsidi',
        'total_tagihan',
        'status',
        'jatuh_tempo',
    ];

    protected function casts(): array
    {
        return [
            'pemakaian_m3' => 'integer',
            'tarif_per_m3_snapshot' => 'integer',
            'biaya_pemakaian' => 'integer',
            'biaya_abodemen' => 'integer',
            'biaya_tambahan' => 'integer',
            'subsidi' => 'integer',
            'total_tagihan' => 'integer',
            'jatuh_tempo' => 'date',
        ];
    }

    public function pelanggan(): BelongsTo
    {
        return $this->belongsTo(Pelanggan::class, 'pelanggan_id');
    }

    public function pembacaanMeter(): BelongsTo
    {
        return $this->belongsTo(PembacaanMeter::class, 'pembacaan_meter_id');
    }

    public function versiTarif(): BelongsTo
    {
        return $this->belongsTo(VersiTarif::class, 'versi_tarif_id');
    }

    public function pembayaran(): HasMany
    {
        return $this->hasMany(Pembayaran::class, 'tagihan_id');
    }

    public function transaksiPaymentGateway(): HasMany
    {
        return $this->hasMany(TransaksiPaymentGateway::class, 'tagihan_id');
    }
}
