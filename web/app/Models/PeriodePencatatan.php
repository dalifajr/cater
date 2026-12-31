<?php

namespace App\Models;

use Carbon\Carbon;
use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class PeriodePencatatan extends Model
{
    protected $table = 'periode_pencatatan';

    protected $fillable = [
        'periode',
        'tanggal_mulai',
        'tanggal_selesai',
        'jatuh_tempo_hari',
        'status',
        'is_aktif',
        'catatan',
        'diatur_oleh',
    ];

    protected function casts(): array
    {
        return [
            'tanggal_mulai' => 'date',
            'tanggal_selesai' => 'date',
            'jatuh_tempo_hari' => 'integer',
            'is_aktif' => 'boolean',
        ];
    }

    public function pengatur(): BelongsTo
    {
        return $this->belongsTo(User::class, 'diatur_oleh');
    }

    public function isOpen(): bool
    {
        return $this->status === 'dibuka';
    }

    public function toApiPayload(): array
    {
        return [
            'id' => $this->id,
            'periode' => $this->periode,
            'status' => $this->status,
            'is_open' => $this->isOpen(),
            'is_aktif' => (bool) $this->is_aktif,
            'tanggal_mulai' => $this->tanggal_mulai?->toDateString(),
            'tanggal_selesai' => $this->tanggal_selesai?->toDateString(),
            'jatuh_tempo_hari' => (int) $this->jatuh_tempo_hari,
            'catatan' => $this->catatan,
        ];
    }

    /**
     * Jika konfigurasi auto_period_rollover aktif dan bulan sudah berganti dari periode aktif lama,
     * otomatis tutup periode lama (< bulan berjalan) dan buka/aktifkan periode bulan berjalan.
     */
    public static function syncAutoRolloverIfEnabled(): void
    {
        if (! AppSetting::getBool(AppSetting::AUTO_PERIOD_ROLLOVER, true)) {
            return;
        }

        $current = now()->format('Y-m');
        $active = static::where('is_aktif', true)->first();

        // Hanya rollover maju saat periode aktif saat ini lebih lama dari bulan kalender sekarang
        if ($active && $active->periode < $current) {
            static::where('periode', '<', $current)
                ->where('status', 'dibuka')
                ->update(['status' => 'ditutup']);

            static::where('is_aktif', true)->update(['is_aktif' => false]);

            $existingCurrent = static::where('periode', $current)->first();
            if ($existingCurrent) {
                $existingCurrent->update([
                    'status' => 'dibuka',
                    'is_aktif' => true,
                ]);
            } else {
                static::create([
                    'periode' => $current,
                    'tanggal_mulai' => now()->startOfMonth()->toDateString(),
                    'tanggal_selesai' => now()->endOfMonth()->toDateString(),
                    'jatuh_tempo_hari' => 25,
                    'status' => 'dibuka',
                    'is_aktif' => true,
                    'catatan' => 'Dibuka otomatis saat pergantian bulan.',
                ]);
            }
        }
    }

    /**
     * Ambil periode pencatatan aktif yang diatur Admin.
     * Jika tabel belum memiliki periode aktif, otomatis buat bulan berjalan (dibuka).
     */
    public static function active(): self
    {
        static::syncAutoRolloverIfEnabled();

        $active = static::where('is_aktif', true)->first();
        if ($active) {
            return $active;
        }

        $current = now()->format('Y-m');
        $existing = static::where('periode', $current)->first();
        if ($existing) {
            $existing->update(['is_aktif' => true]);
            return $existing->fresh();
        }

        return static::create([
            'periode' => $current,
            'tanggal_mulai' => now()->startOfMonth()->toDateString(),
            'tanggal_selesai' => now()->endOfMonth()->toDateString(),
            'jatuh_tempo_hari' => 25,
            'status' => 'dibuka',
            'is_aktif' => true,
            'catatan' => 'Periode pencatatan meter otomatis bulan berjalan.',
        ]);
    }

    public function resolveJatuhTempoDate(): string
    {
        $base = Carbon::createFromFormat('Y-m', $this->periode)->startOfMonth();
        $day = min(max(1, (int) $this->jatuh_tempo_hari), $base->daysInMonth);

        return $base->copy()->day($day)->toDateString();
    }
}
