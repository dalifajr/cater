<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class TransaksiPaymentGateway extends Model
{
    protected $table = 'transaksi_payment_gateway';

    protected $fillable = [
        'tagihan_id',
        'batch_tagihan_ids',
        'pembayaran_id',
        'initiated_by',
        'order_id',
        'snap_token',
        'qr_code_url',
        'qr_string',
        'snap_redirect_url',
        'payment_type',
        'gross_amount',
        'transaction_status',
        'idempotency_key',
        'signature_verified',
        'raw_webhook_payload',
        'expired_at',
        'settled_at',
    ];

    protected function casts(): array
    {
        return [
            'batch_tagihan_ids' => 'array',
            'gross_amount' => 'integer',
            'signature_verified' => 'boolean',
            'raw_webhook_payload' => 'array',
            'expired_at' => 'datetime',
            'settled_at' => 'datetime',
        ];
    }

    public function tagihan(): BelongsTo
    {
        return $this->belongsTo(Tagihan::class, 'tagihan_id');
    }

    public function pembayaran(): BelongsTo
    {
        return $this->belongsTo(Pembayaran::class, 'pembayaran_id');
    }

    public function initiator(): BelongsTo
    {
        return $this->belongsTo(User::class, 'initiated_by');
    }

    /**
     * Daftar ID tagihan target (mendukung 1 tagihan maupun batch multi-bulan dari aplikasi Cater).
     *
     * @return list<int>
     */
    public function targetTagihanIds(): array
    {
        if (is_array($this->batch_tagihan_ids) && ! empty($this->batch_tagihan_ids)) {
            return array_values(array_unique(array_map('intval', $this->batch_tagihan_ids)));
        }

        return [(int) $this->tagihan_id];
    }

    public function isSettled(): bool
    {
        return in_array($this->transaction_status, ['settlement', 'capture'], true);
    }

    public function isPending(): bool
    {
        return $this->transaction_status === 'pending';
    }
}
