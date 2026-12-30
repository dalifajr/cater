<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class FotoMeter extends Model
{
    protected $table = 'foto_meter';

    protected $fillable = [
        'pembacaan_meter_id',
        'file_path',
        'file_size_kb',
        'status_upload',
        'uploaded_at',
    ];

    protected function casts(): array
    {
        return [
            'file_size_kb' => 'integer',
            'uploaded_at' => 'datetime',
        ];
    }

    public function pembacaanMeter(): BelongsTo
    {
        return $this->belongsTo(PembacaanMeter::class, 'pembacaan_meter_id');
    }

    public function publicUrl(): ?string
    {
        return $this->file_path ? asset('storage/' . ltrim($this->file_path, '/')) : null;
    }

    public function mediaUrl(): ?string
    {
        if (!$this->id || !$this->file_path) {
            return null;
        }
        return route('api.v1.media.meter-photo', ['fotoMeter' => $this->id]);
    }
}
