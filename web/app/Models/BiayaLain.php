<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\BelongsToMany;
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

    public function golongans(): BelongsToMany
    {
        return $this->belongsToMany(Golongan::class, 'biaya_lain_golongan', 'biaya_lain_id', 'golongan_id');
    }

    public function updater(): BelongsTo
    {
        return $this->belongsTo(User::class, 'updated_by');
    }

    /**
     * Resolve apakah suatu baris BiayaLain berlaku untuk golonganId tertentu.
     */
    protected function appliesToGolongan(int $golonganId): bool
    {
        if (Schema::hasTable('biaya_lain_golongan')) {
            $ids = $this->relationLoaded('golongans')
                ? $this->golongans->pluck('id')->map(fn ($id) => (int) $id)->all()
                : $this->golongans()->pluck('golongan.id')->map(fn ($id) => (int) $id)->all();

            if (! empty($ids)) {
                return in_array($golonganId, $ids, true);
            }
        }

        if ($this->golongan_id !== null) {
            return (int) $this->golongan_id === $golonganId;
        }

        return true; // Kosong = berlaku untuk semua golongan
    }

    /**
     * Resolve komponen biaya abodemen untuk suatu golongan:
     * 1) Prioritaskan aturan BiayaLain kategori 'abodemen' yang secara eksplisit mencentang golongan_id
     * 2) Lalu aturan global (tanpa centang golongan) kategori 'abodemen'
     * 3) Jika aturan cocok tetapi dinonaktifkan eksplisit -> 0
     * 4) Jika belum pernah dikonfigurasi di biaya_lain -> fallback ke VersiTarif->biaya_abodemen.
     */
    public static function resolveAbodemen(int $golonganId, int $fallbackTarifAbodemen): int
    {
        try {
            if (! Schema::hasTable('biaya_lain')) {
                return $fallbackTarifAbodemen;
            }

            $hasPivot = Schema::hasTable('biaya_lain_golongan');
            $query = static::where('kategori', 'abodemen')->orderByDesc('id');
            if ($hasPivot) {
                $query->with('golongans:id');
            }
            $rows = $query->get();

            // 1. Cari yang spesifik mencentang golonganId ini (pivot atau legacy golongan_id)
            $specific = $rows->first(function (BiayaLain $b) use ($golonganId, $hasPivot): bool {
                if ($hasPivot) {
                    $ids = $b->golongans->pluck('id')->map(fn ($id) => (int) $id)->all();
                    if (! empty($ids)) {
                        return in_array($golonganId, $ids, true);
                    }
                }
                return $b->golongan_id !== null && (int) $b->golongan_id === $golonganId;
            });
            if ($specific) {
                return $specific->is_active ? (int) $specific->nominal : 0;
            }

            // 2. Cari aturan global (tidak terikat golongan spesifik)
            $global = $rows->first(function (BiayaLain $b) use ($hasPivot): bool {
                $hasPivotIds = $hasPivot && $b->golongans->isNotEmpty();
                return ! $hasPivotIds && $b->golongan_id === null;
            });
            if ($global) {
                return $global->is_active ? (int) $global->nominal : 0;
            }
        } catch (\Throwable) {
            // fallback aman
        }

        return $fallbackTarifAbodemen;
    }

    /**
     * Total biaya tambahan aktif (selain abodemen) yang berlaku pada semua tagihan golongan ini.
     */
    public static function resolveAdditionalBillFees(int $golonganId): int
    {
        try {
            if (! Schema::hasTable('biaya_lain')) {
                return 0;
            }

            $hasPivot = Schema::hasTable('biaya_lain_golongan');
            $query = static::where('kategori', '!=', 'abodemen')
                ->where('berlaku_untuk', 'semua')
                ->where('is_active', true);
            if ($hasPivot) {
                $query->with('golongans:id');
            }

            return (int) $query->get()
                ->filter(fn (BiayaLain $b) => $b->appliesToGolongan($golonganId))
                ->sum('nominal');
        } catch (\Throwable) {
            return 0;
        }
    }

    public function toApiPayload(): array
    {
        $hasPivot = Schema::hasTable('biaya_lain_golongan');
        $golonganModels = collect();
        if ($hasPivot) {
            $golonganModels = $this->relationLoaded('golongans')
                ? $this->golongans
                : $this->golongans()->get(['golongan.id', 'golongan.kode_golongan', 'golongan.nama_golongan']);
        }

        if ($golonganModels->isEmpty() && $this->golongan_id !== null) {
            $single = $this->relationLoaded('golongan') ? $this->golongan : $this->golongan()->first();
            if ($single) {
                $golonganModels = collect([$single]);
            }
        }

        $golonganIds = $golonganModels->pluck('id')->map(fn ($id) => (int) $id)->values()->all();
        $golonganLabels = $golonganModels->map(fn ($g) => (string) ($g->kode_golongan ?: $g->nama_golongan))->values()->all();

        return [
            'id' => $this->id,
            'kode' => $this->kode,
            'nama' => $this->nama,
            'kategori' => $this->kategori,
            'nominal' => (int) $this->nominal,
            'berlaku_untuk' => $this->berlaku_untuk,
            'golongan_id' => $this->golongan_id,
            'nama_golongan' => $golonganModels->count() === 1 ? $golonganModels->first()?->nama_golongan : null,
            'kode_golongan' => $golonganModels->count() === 1 ? $golonganModels->first()?->kode_golongan : null,
            'golongan_ids' => $golonganIds,
            'golongan_labels' => $golonganLabels,
            'apply_all_golongan' => empty($golonganIds),
            'is_active' => (bool) $this->is_active,
            'keterangan' => $this->keterangan,
        ];
    }
}
