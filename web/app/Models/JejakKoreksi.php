<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class JejakKoreksi extends Model
{
    protected $table = 'jejak_koreksi';

    protected $fillable = [
        'entitas_tipe',
        'entitas_id',
        'pemohon_id',
        'penyetuju_id',
        'alasan_koreksi',
        'nilai_sebelum',
        'nilai_sesudah',
        'status',
        'catatan_pimpinan',
        'disetujui_pada',
    ];

    protected function casts(): array
    {
        return [
            'nilai_sebelum' => 'array',
            'nilai_sesudah' => 'array',
            'disetujui_pada' => 'datetime',
        ];
    }

    public function pemohon(): BelongsTo
    {
        return $this->belongsTo(User::class, 'pemohon_id');
    }

    public function penyetuju(): BelongsTo
    {
        return $this->belongsTo(User::class, 'penyetuju_id');
    }

    public function pembacaanMeter(): BelongsTo
    {
        return $this->belongsTo(PembacaanMeter::class, 'entitas_id');
    }
}
