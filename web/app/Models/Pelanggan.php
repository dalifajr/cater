<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Database\Eloquent\Relations\HasMany;
use Illuminate\Database\Eloquent\Relations\HasOne;

class Pelanggan extends Model
{
    protected $table = 'pelanggan';

    protected $fillable = [
        'nomor_id_pelanggan',
        'nomor_meter',
        'jalur_id',
        'urutan_jalur',
        'golongan_id',
        'nama_lengkap',
        'alamat',
        'nomor_telepon',
        'stan_awal',
        'status',
        'tanggal_bergabung',
    ];

    protected function casts(): array
    {
        return [
            'urutan_jalur' => 'integer',
            'stan_awal' => 'integer',
            'tanggal_bergabung' => 'date',
        ];
    }

    public function jalur(): BelongsTo
    {
        return $this->belongsTo(Jalur::class, 'jalur_id');
    }

    public function golongan(): BelongsTo
    {
        return $this->belongsTo(Golongan::class, 'golongan_id');
    }

    public function pembacaanMeter(): HasMany
    {
        return $this->hasMany(PembacaanMeter::class, 'pelanggan_id');
    }

    public function latestReading(): HasOne
    {
        return $this->hasOne(PembacaanMeter::class, 'pelanggan_id')
            ->latestOfMany('id');
    }

    public function tagihan(): HasMany
    {
        return $this->hasMany(Tagihan::class, 'pelanggan_id');
    }

    /**
     * Penyamaran nama untuk Portal Pelanggan Tanpa Login (Privasi Proposal Bab 2.11).
     */
    public function maskedName(): string
    {
        $parts = preg_split('/\s+/', trim($this->nama_lengkap)) ?: [];
        return implode(' ', array_map(function (string $word): string {
            $len = mb_strlen($word);
            if ($len <= 2) {
                return mb_substr($word, 0, 1) . '*';
            }
            return mb_substr($word, 0, 2) . str_repeat('*', min($len - 2, 5));
        }, $parts));
    }

    public function maskedAddress(): string
    {
        $addr = trim($this->alamat);
        if (mb_strlen($addr) <= 12) {
            return mb_substr($addr, 0, 6) . ' ***';
        }
        return mb_substr($addr, 0, 14) . ' ***';
    }

    /**
     * Data grafik riwayat pemakaian air (m³) & tagihan (Rp) pelanggan hingga N periode terakhir.
     */
    public function usageChartData(int $limit = 12): array
    {
        $readings = $this->pembacaanMeter()
            ->with('tagihan:id,pembacaan_meter_id,total_tagihan,status')
            ->orderByDesc('periode')
            ->orderByDesc('id')
            ->limit($limit)
            ->get()
            ->reverse()
            ->values();

        $monthNames = [
            '01' => 'Jan', '02' => 'Feb', '03' => 'Mar', '04' => 'Apr',
            '05' => 'Mei', '06' => 'Jun', '07' => 'Jul', '08' => 'Agu',
            '09' => 'Sep', '10' => 'Okt', '11' => 'Nov', '12' => 'Des',
        ];

        $labels = [];
        $periodes = [];
        $usage = [];
        $bills = [];
        $stans = [];

        foreach ($readings as $r) {
            $parts = explode('-', (string) $r->periode);
            $label = (count($parts) === 2 && isset($monthNames[$parts[1]]))
                ? ($monthNames[$parts[1]] . ' ' . $parts[0])
                : (string) $r->periode;

            $labels[] = $label;
            $periodes[] = (string) $r->periode;
            $usage[] = (int) $r->pemakaian_m3;
            $bills[] = (int) ($r->tagihan?->total_tagihan ?? 0);
            $stans[] = sprintf('%s → %s m³', number_format((int) $r->stan_lalu, 0, ',', '.'), number_format((int) $r->stan_kini, 0, ',', '.'));
        }

        $count = count($usage);
        $totalUsage = array_sum($usage);
        $avgUsage = $count > 0 ? round($totalUsage / $count, 1) : 0.0;
        $maxUsage = $count > 0 ? max($usage) : 0;
        $maxIdx = $count > 0 ? array_search($maxUsage, $usage, true) : false;
        $maxLabel = ($maxIdx !== false && isset($labels[$maxIdx])) ? $labels[$maxIdx] : null;

        return [
            'count' => $count,
            'labels' => $labels,
            'periodes' => $periodes,
            'usage' => $usage,
            'bills' => $bills,
            'stans' => $stans,
            'total_usage' => $totalUsage,
            'avg_usage' => $avgUsage,
            'max_usage' => $maxUsage,
            'max_label' => $maxLabel,
        ];
    }
}
