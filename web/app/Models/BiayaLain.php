<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Support\Facades\Schema;

class BiayaLain extends Model
{
    protected $table = 'biaya_lain';

    protected $fillable = [
        'kode',
        'nama',
        'kategori',
        'nominal',
        'berlaku_untuk',
        'golongan_id',
        'is_active',
        'keterangan',
        'updated_by',
    ];

    protected function casts(): array
    {
        return [
            'nominal' => 'integer',
            'is_active' => 'boolean',
        ];
    }

    public function golongan(): BelongsTo
    {
        return $this->belongsTo(Golongan::class, 'golongan_id');
    }

    public function updater(): BelongsTo
    {
        return $this->belongsTo(User::class, 'updated_by');
    }

    /**
     * Resolve komponen biaya abodemen untuk suatu golongan:
     * 1) Prioritaskan aturan BiayaLain kategori 'abodemen' spesifik golongan (jika ada & aktif)
     * 2) Lalu aturan global (golongan_id null) kategori 'abodemen' (jika ada & aktif)
     * 3) Jika ada baris 'abodemen' di tabel yang cocok tapi dinonaktifkan eksplisit -> 0
     * 4) Jika belum pernah dikonfigurasi di biaya_lain -> fallback ke VersiTarif->biaya_abodemen.
     */
    public static function resolveAbodemen(int $golonganId, int $fallbackTarifAbodemen): int
    {
        try {
            if (! Schema::hasTable('biaya_lain')) {
                return $fallbackTarifAbodemen;
            }

            $specific = static::where('kategori', 'abodemen')
                ->where('golongan_id', $golonganId)
                ->first();
            if ($specific) {
                return $specific->is_active ? (int) $specific->nominal : 0;
            }

            $global = static::where('kategori', 'abodemen')
                ->whereNull('golongan_id')
                ->first();
            if ($global) {
                return $global->is_active ? (int) $global->nominal : 0;
            }
        } catch (\Throwable) {
            // fallback aman
        }

        return $fallbackTarifAbodemen;
    }

    /**
     * Total biaya tambahan aktif (selain abodemen) yang berlaku pada semua tagihan.
     */
    public static function resolveAdditionalBillFees(int $golonganId): int
    {
        try {
            if (! Schema::hasTable('biaya_lain')) {
                return 0;
            }

            return (int) static::where('kategori', '!=', 'abodemen')
                ->where('berlaku_untuk', 'semua')
                ->where('is_active', true)
                ->where(function ($q) use ($golonganId) {
                    $q->whereNull('golongan_id')->orWhere('golongan_id', $golonganId);
                })
                ->sum('nominal');
        } catch (\Throwable) {
            return 0;
        }
    }

    public function toApiPayload(): array
    {
        return [
            'id' => $this->id,
            'kode' => $this->kode,
            'nama' => $this->nama,
            'kategori' => $this->kategori,
            'nominal' => (int) $this->nominal,
            'berlaku_untuk' => $this->berlaku_untuk,
            'golongan_id' => $this->golongan_id,
            'nama_golongan' => $this->golongan?->nama_golongan,
            'kode_golongan' => $this->golongan?->kode_golongan,
            'is_active' => (bool) $this->is_active,
            'keterangan' => $this->keterangan,
        ];
    }
}
