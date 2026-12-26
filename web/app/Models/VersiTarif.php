<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class VersiTarif extends Model
{
    protected $table = 'versi_tarif';

    protected $fillable = [
        'golongan_id',
        'nomor_versi',
        'tarif_per_m3',
        'biaya_abodemen',
        'biaya_admin',
        'denda_keterlambatan',
        'subsidi',
        'berlaku_mulai',
        'status',
        'diajukan_oleh',
        'disetujui_oleh',
        'catatan_persetujuan',
    ];

    protected function casts(): array
    {
        return [
            'berlaku_mulai' => 'date',
            'nomor_versi' => 'integer',
            'tarif_per_m3' => 'integer',
            'biaya_abodemen' => 'integer',
            'biaya_admin' => 'integer',
            'denda_keterlambatan' => 'integer',
            'subsidi' => 'integer',
        ];
    }

    public function golongan(): BelongsTo
    {
        return $this->belongsTo(Golongan::class, 'golongan_id');
    }

    public function pengaju(): BelongsTo
    {
        return $this->belongsTo(User::class, 'diajukan_oleh');
    }

    public function penyetuju(): BelongsTo
    {
        return $this->belongsTo(User::class, 'disetujui_oleh');
    }
}
