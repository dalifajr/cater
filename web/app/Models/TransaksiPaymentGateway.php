<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;
use Illuminate\Database\Eloquent\Relations\BelongsTo;

class TransaksiPaymentGateway extends Model
{
    protected $table = 'transaksi_payment_gateway';

    protected $fillable = [
        'tagihan_id',
        'pembayaran_id',
        'order_id',
        'snap_token',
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

    public function isSettled(): bool
    {
        return in_array($this->transaction_status, ['settlement', 'capture'], true);
    }

    public function isPending(): bool
    {
        return $this->transaction_status === 'pending';
    }
}
