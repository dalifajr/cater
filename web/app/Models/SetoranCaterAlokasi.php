<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class SetoranCaterAlokasi extends Model
{
    protected $table = 'setoran_cater_alokasi';

    protected $fillable = [
        'setoran_cater_id',
        'periode',
        'nominal_dialokasikan',
        'status_periode_sesudah',
    ];

    protected function casts(): array
    {
        return [
            'nominal_dialokasikan' => 'integer',
        ];
    }

    public function setoran(): BelongsTo
    {
        return $this->belongsTo(SetoranCater::class, 'setoran_cater_id');
    }
}
