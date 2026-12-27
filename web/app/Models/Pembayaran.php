<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class Pembayaran extends Model
{
    protected $table = 'pembayaran';

    protected $fillable = [
        'client_submission_id',
        'nomor_bukti',
        'tagihan_id',
        'kanal_bayar',
        'nominal_bayar',
        'tanggal_bayar',
        'diterima_oleh',
        'status_dana',
        'setoran_cater_id',
        'is_locked',
    ];

    protected function casts(): array
    {
        return [
            'nominal_bayar' => 'integer',
            'tanggal_bayar' => 'datetime',
            'is_locked' => 'boolean',
        ];
    }

    public function tagihan(): BelongsTo
    {
        return $this->belongsTo(Tagihan::class, 'tagihan_id');
    }

    public function penerima(): BelongsTo
    {
        return $this->belongsTo(User::class, 'diterima_oleh');
    }

    public function setoranCater(): BelongsTo
    {
        return $this->belongsTo(SetoranCater::class, 'setoran_cater_id');
    }
}
