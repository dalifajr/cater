<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;

class SetoranCater extends Model
{
    protected $table = 'setoran_cater';

    protected $fillable = [
        'kode_setoran',
        'cater_id',
        'bendahara_id',
        'periode',
        'jumlah_transaksi',
        'total_nominal_sistem',
        'total_nominal_fisik',
        'selisih',
        'sisa_sebelum_setor',
        'sisa_sesudah_setor',
        'mode_alokasi',
        'tanggal_serah_terima',
        'status',
        'catatan',
    ];

    protected function casts(): array
    {
        return [
            'jumlah_transaksi' => 'integer',
            'total_nominal_sistem' => 'integer',
            'total_nominal_fisik' => 'integer',
            'selisih' => 'integer',
            'sisa_sebelum_setor' => 'integer',
            'sisa_sesudah_setor' => 'integer',
            'tanggal_serah_terima' => 'datetime',
        ];
    }

    public function cater(): BelongsTo
    {
        return $this->belongsTo(User::class, 'cater_id');
    }

    public function bendahara(): BelongsTo
    {
        return $this->belongsTo(User::class, 'bendahara_id');
    }

    public function alokasi(): HasMany
    {
        return $this->hasMany(SetoranCaterAlokasi::class, 'setoran_cater_id')->orderBy('periode');
    }

    public function pembayaran(): HasMany
    {
        return $this->hasMany(Pembayaran::class, 'setoran_cater_id');
    }
}
