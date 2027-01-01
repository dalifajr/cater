<?php

namespace App\Services;

use App\Models\AppSetting;
use App\Models\Pembayaran;
use App\Models\Tagihan;
use App\Models\TransaksiPaymentGateway;
use App\Models\User;
use DomainException;
use Illuminate\Http\Request;
use Illuminate\Support\Collection;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Str;

/**
 * Payment Gateway Cashless berbasis Android Notification Listener + QRIS Dinamis EMVCo.
 *
 * Alur kerja:
 * 1. Saat checkout (Portal Pelanggan / Aplikasi Cater), sistem mengalokasikan kode unik 3 digit (1..999)
 *    yang belum dipakai transaksi pending lain, lalu mengubah QRIS Statis menjadi QRIS Dinamis
 *    dengan nominal tepat = total_tagihan + kode_unik.
 * 2. Pelanggan memindai QRIS Dinamis -> nominal tepat terisi otomatis di e-wallet/m-banking.
 * 3. Aplikasi Android Notification Listener di HP kas/merchant menangkap notifikasi dana masuk,
 *    lalu POST ke `/api/v1/webhooks/android-listener` dengan header `X-Listener-Secret`.
 * 4. Server mencocokkan nominal tepat dengan tepat 1 transaksi `pending` aktif -> otomatis melunasi
 *    tagihan (`status = 'lunas'`, `status_dana = 'masuk_kas'`, `nominal_bayar = tagihan pokok`).
 */
class AndroidListenerGatewayService
{
    public function __construct(
        private readonly QrisDynamicService $qrisService,
    ) {}

    public function isEnabled(): bool
    {
        return AppSetting::getBool(AppSetting::PAYMENT_GATEWAY_ENABLED, true);
    }

    public function isConfigured(): bool
    {
        $payload = AppSetting::getString(AppSetting::QRIS_STATIC_PAYLOAD);
        return $payload !== null && $payload !== '';
    }

    public function expireStaleTransactions(): int
    {
        return TransaksiPaymentGateway::where('transaction_status', 'pending')
            ->whereNotNull('expired_at')
            ->where('expired_at', '<', now())
            ->update(['transaction_status' => 'expire']);
    }

    /**
     * Membuat atau menggunakan kembali transaksi QRIS Dinamis + Kode Unik 3 Digit untuk 1 atau banyak tagihan.
     *
     * @param  Collection<int, Tagihan>  $bills
     */
    public function createQrisTransaction(
        Collection $bills,
        ?User $initiator = null,
        ?Request $request = null,
        string $source = 'cater',
    ): array {
        if (! $this->isEnabled()) {
            throw new DomainException('Pembayaran Cashless (Payment Gateway) saat ini dinonaktifkan oleh Admin.');
        }

        $this->expireStaleTransactions();

        $orderedBills = $bills->sortBy('periode')->values();
        if ($orderedBills->isEmpty()) {
            throw new DomainException('Pilih minimal 1 tagihan untuk dibayar.');
        }

        foreach ($orderedBills as $b) {
            if ($b->status !== 'belum_bayar') {
                throw new DomainException("Tagihan {$b->nomor_tagihan} ({$b->periode}) sudah berstatus {$b->status}.");
            }
        }

        $firstBill = $orderedBills->first();
        $pelanggan = $firstBill->pelanggan;
        $targetIds = $orderedBills->pluck('id')->map(fn ($id) => (int) $id)->values()->all();
        $baseAmount = (int) $orderedBills->sum('total_tagihan');
        if ($baseAmount <= 0) {
            throw new DomainException('Total tagihan harus lebih besar dari Rp 0.');
        }

        $staticPayload = AppSetting::getString(AppSetting::QRIS_STATIC_PAYLOAD);
        $isDemo = false;
        if ($staticPayload === null || $staticPayload === '') {
            if (app()->isProduction()) {
                throw new DomainException('Gambar QRIS statis belum dikonfigurasi oleh Admin pada menu Konfigurasi Sistem.');
            }
            $staticPayload = QrisDynamicService::demoStaticQris();
            $isDemo = true;
        }

        $merchantName = AppSetting::getString(AppSetting::QRIS_MERCHANT_NAME, 'KP-SPAMS Tirta Tama') ?? 'KP-SPAMS Tirta Tama';
        $merchantCity = AppSetting::getString(AppSetting::QRIS_MERCHANT_CITY, 'OKU') ?? 'OKU';
        $expiryMinutes = AppSetting::getInt(AppSetting::QRIS_EXPIRY_MINUTES, 30) ?? 30;

        // Cek apakah sudah ada transaksi pending aktif untuk kombinasi tagihan & nominal pokok yang sama
        $existingPending = TransaksiPaymentGateway::where('tagihan_id', $firstBill->id)
            ->where('payment_type', 'qris_android_listener')
            ->where('transaction_status', 'pending')
            ->where(function ($q) {
                $q->whereNull('expired_at')->orWhere('expired_at', '>', now());
            })
            ->latest('id')
            ->get()
            ->first(function (TransaksiPaymentGateway $tx) use ($targetIds, $baseAmount) {
                $meta = is_array($tx->raw_webhook_payload) ? $tx->raw_webhook_payload : [];
                return $tx->targetTagihanIds() === $targetIds
                    && (int) ($meta['base_amount'] ?? 0) === $baseAmount
                    && ! empty($tx->qr_string);
            });

        if ($existingPending) {
            $meta = is_array($existingPending->raw_webhook_payload) ? $existingPending->raw_webhook_payload : [];
            return $this->formatSessionPayload($existingPending, $orderedBills, $meta, $merchantName, $merchantCity, $isDemo);
        }

        // Batalkan pending lama milik tagihan pertama agar tidak menumpuk kode unik
        TransaksiPaymentGateway::where('tagihan_id', $firstBill->id)
            ->where('transaction_status', 'pending')
            ->update(['transaction_status' => 'cancel']);

        $tx = DB::transaction(function () use (
            $firstBill,
            $pelanggan,
            $targetIds,
            $baseAmount,
            $staticPayload,
            $merchantName,
            $merchantCity,
            $expiryMinutes,
            $initiator,
            $source,
            $isDemo
        ): TransaksiPaymentGateway {
            // Alokasi kode unik 3 digit (1..999) yang tidak bertabrakan dengan transaksi pending aktif mana pun
            $busyAmounts = TransaksiPaymentGateway::where('transaction_status', 'pending')
                ->where(function ($q) {
                    $q->whereNull('expired_at')->orWhere('expired_at', '>', now());
                })
                ->lockForUpdate()
                ->pluck('gross_amount')
                ->flip()
                ->all();

            $uniqueCode = null;
            for ($attempt = 0; $attempt < 300; $attempt++) {
                $code = random_int(1, 999);
                if (! isset($busyAmounts[$baseAmount + $code])) {
                    $uniqueCode = $code;
                    break;
                }
            }
            if ($uniqueCode === null) {
                for ($code = 1; $code <= 999; $code++) {
                    if (! isset($busyAmounts[$baseAmount + $code])) {
                        $uniqueCode = $code;
                        break;
                    }
                }
            }
            if ($uniqueCode === null) {
                throw new DomainException('Antrean kode unik pembayaran sedang penuh. Silakan coba beberapa menit lagi.');
            }

            $exactAmount = $baseAmount + $uniqueCode;
            $dynamicQris = $this->qrisService->convertStaticToDynamic($staticPayload, $exactAmount);

            $orderId = sprintf(
                'TT-AL-%s-%s-%s',
                str_replace('-', '', $firstBill->periode),
                $pelanggan?->nomor_id_pelanggan ?? '000000',
                strtoupper(Str::random(5))
            );

            $meta = [
                'provider' => 'android_listener',
                'source' => $source,
                'base_amount' => $baseAmount,
                'unique_code' => $uniqueCode,
                'exact_amount' => $exactAmount,
                'merchant_name' => $merchantName,
                'merchant_city' => $merchantCity,
                'is_demo' => $isDemo,
            ];

            return TransaksiPaymentGateway::create([
                'tagihan_id' => $firstBill->id,
                'batch_tagihan_ids' => $targetIds,
                'initiated_by' => $initiator?->id,
                'order_id' => $orderId,
                'qr_string' => $dynamicQris,
                'payment_type' => 'qris_android_listener',
                'gross_amount' => $exactAmount,
                'transaction_status' => 'pending',
                'idempotency_key' => (string) Str::uuid(),
                'signature_verified' => false,
                'raw_webhook_payload' => $meta,
                'expired_at' => now()->addMinutes($expiryMinutes),
            ]);
        });

        AuditLogger::log('qris_android_listener_created', $initiator?->id, 'transaksi_payment_gateway', $tx->id, [
            'order_id' => $tx->order_id,
            'source' => $source,
            'base_amount' => $baseAmount,
            'exact_amount' => (int) $tx->gross_amount,
            'tagihan_ids' => $targetIds,
        ], $request);

        $meta = is_array($tx->raw_webhook_payload) ? $tx->raw_webhook_payload : [];
        return $this->formatSessionPayload($tx, $orderedBills, $meta, $merchantName, $merchantCity, $isDemo);
    }

    /**
     * Memproses webhook notifikasi dana masuk dari aplikasi Android Notification Listener.
     */
    public function handleIncomingNotification(array $payload, Request $request): array
    {
        $this->expireStaleTransactions();

        $text = trim((string) ($payload['text'] ?? $payload['raw_text'] ?? $payload['message'] ?? $payload['body'] ?? ''));
        $title = trim((string) ($payload['title'] ?? ''));
        $combined = trim($title . ' ' . $text);
        $explicitAmount = isset($payload['amount']) && is_numeric($payload['amount'])
            ? (int) $payload['amount']
            : null;

        $amount = QrisDynamicService::parseAmountFromNotification($combined, $explicitAmount);
        if ($amount === null || $amount <= 0) {
            AuditLogger::log('android_listener_unparsed', null, 'transaksi_payment_gateway', null, [
                'package_name' => $payload['package_name'] ?? null,
                'title' => $title,
                'text' => $text,
            ], $request);

            return [
                'ok' => true,
                'matched' => false,
                'http_status' => 200,
                'message' => 'Notifikasi diterima, namun nominal pembayaran tidak terdeteksi.',
            ];
        }

        /** @var TransaksiPaymentGateway|null $tx */
        $tx = TransaksiPaymentGateway::where('transaction_status', 'pending')
            ->where('gross_amount', $amount)
            ->where(function ($q) {
                $q->whereNull('expired_at')->orWhere('expired_at', '>', now());
            })
            ->latest('id')
            ->first();

        if (! $tx) {
            AuditLogger::log('android_listener_unmatched', null, 'transaksi_payment_gateway', null, [
                'parsed_amount' => $amount,
                'package_name' => $payload['package_name'] ?? null,
                'title' => $title,
                'text' => $text,
            ], $request);

            return [
                'ok' => true,
                'matched' => false,
                'http_status' => 200,
                'parsed_amount' => $amount,
                'message' => "Tidak ada transaksi QRIS pending dengan nominal Rp " . number_format($amount, 0, ',', '.') . '.',
            ];
        }

        $settled = $this->settleTransaction($tx, null, $request, [
            'listener_package' => $payload['package_name'] ?? $payload['source_app'] ?? 'android_listener',
            'listener_app' => $payload['app_name'] ?? $payload['source_app'] ?? null,
            'listener_reference' => $payload['reference'] ?? null,
            'listener_title' => $title,
            'listener_text' => $text,
            'received_at' => $payload['received_at'] ?? now()->toIso8601String(),
        ]);

        return [
            'ok' => true,
            'matched' => true,
            'http_status' => 200,
            'order_id' => $tx->order_id,
            'parsed_amount' => $amount,
            'bills_paid' => $settled['bills_paid'],
            'message' => "Transaksi {$tx->order_id} (Rp " . number_format($amount, 0, ',', '.') . ') berhasil dilunasi otomatis.',
        ];
    }

    /**
     * Melunasi seluruh tagihan yang terikat pada transaksi QRIS secara atomik & idempoten.
     */
    public function settleTransaction(
        TransaksiPaymentGateway $tx,
        ?User $actor,
        Request $request,
        array $extraMeta = [],
    ): array {
        $result = DB::transaction(function () use ($tx, $actor, $extraMeta) {
            /** @var TransaksiPaymentGateway $lockedTx */
            $lockedTx = TransaksiPaymentGateway::lockForUpdate()->findOrFail($tx->id);
            if ($lockedTx->isSettled()) {
                return ['already_settled' => true, 'bills_paid' => count($lockedTx->targetTagihanIds())];
            }

            $targetIds = $lockedTx->targetTagihanIds();
            $bills = Tagihan::with('pelanggan')
                ->whereIn('id', $targetIds)
                ->orderBy('periode')
                ->lockForUpdate()
                ->get();

            $firstPayId = null;
            $paidCount = 0;

            foreach ($bills as $bill) {
                if ($bill->status === 'lunas' || $bill->status === 'menunggu_verifikasi_setoran') {
                    $paidCount++;
                    continue;
                }

                $nomorBukti = sprintf(
                    'KWQ-%s-%s-%s',
                    str_replace('-', '', $bill->periode),
                    $bill->pelanggan?->nomor_id_pelanggan ?? '000000',
                    strtoupper(substr(bin2hex(random_bytes(2)), 0, 4))
                );

                // Nilai kas yang dicatat pada buku besar adalah pokok tagihan (kode unik dicatat di metadata gateway)
                $pay = Pembayaran::create([
                    'nomor_bukti' => $nomorBukti,
                    'tagihan_id' => $bill->id,
                    'kanal_bayar' => 'midtrans', // dipertahankan untuk kompatibilitas laporan & analitik cashless
                    'nominal_bayar' => (int) $bill->total_tagihan,
                    'tanggal_bayar' => now(),
                    'diterima_oleh' => $actor?->id ?? $lockedTx->initiated_by,
                    'status_dana' => 'masuk_kas',
                    'is_locked' => true,
                ]);

                $bill->update(['status' => 'lunas']);
                $firstPayId ??= $pay->id;
                $paidCount++;
            }

            $existingMeta = is_array($lockedTx->raw_webhook_payload) ? $lockedTx->raw_webhook_payload : [];
            $lockedTx->update([
                'pembayaran_id' => $firstPayId ?? $lockedTx->pembayaran_id,
                'transaction_status' => 'settlement',
                'signature_verified' => true,
                'settled_at' => now(),
                'raw_webhook_payload' => array_merge($existingMeta, $extraMeta, [
                    'settled_via' => $actor ? 'manual_confirm' : 'android_listener_webhook',
                    'confirmed_by' => $actor?->name,
                ]),
            ]);

            return ['already_settled' => false, 'bills_paid' => $paidCount];
        });

        AuditLogger::log('qris_android_listener_settled', $actor?->id, 'transaksi_payment_gateway', $tx->id, [
            'order_id' => $tx->order_id,
            'exact_amount' => (int) $tx->gross_amount,
            'bills_paid' => $result['bills_paid'],
            'already_settled' => $result['already_settled'],
        ], $request);

        return $result;
    }

    public function cancelPending(TransaksiPaymentGateway $tx, ?User $actor = null, ?Request $request = null, string $reason = 'Dibatalkan'): void
    {
        if (! $tx->isPending()) {
            return;
        }
        $meta = is_array($tx->raw_webhook_payload) ? $tx->raw_webhook_payload : [];
        $tx->update([
            'transaction_status' => 'cancel',
            'raw_webhook_payload' => array_merge($meta, [
                'cancelled_reason' => $reason,
                'cancelled_by' => $actor?->name,
            ]),
        ]);

        AuditLogger::log('qris_android_listener_cancelled', $actor?->id, 'transaksi_payment_gateway', $tx->id, [
            'order_id' => $tx->order_id,
            'reason' => $reason,
        ], $request);
    }

    private function formatSessionPayload(
        TransaksiPaymentGateway $tx,
        Collection $bills,
        array $meta,
        string $merchantName,
        string $merchantCity,
        bool $isDemo,
    ): array {
        $baseAmount = (int) ($meta['base_amount'] ?? $bills->sum('total_tagihan'));
        $uniqueCode = (int) ($meta['unique_code'] ?? max(0, (int) $tx->gross_amount - $baseAmount));
        $exactAmount = (int) $tx->gross_amount;

        return [
            'provider' => 'android_listener',
            'order_id' => $tx->order_id,
            'mode' => 'qris_native',
            'payment_type' => $tx->payment_type,
            'transaction_status' => $tx->transaction_status,
            'base_amount' => $baseAmount,
            'unique_code' => $uniqueCode,
            'gross_amount' => $exactAmount,
            'qr_string' => $tx->qr_string,
            'qr_svg_data_uri' => $tx->qr_string ? $this->qrisService->renderSvgDataUri($tx->qr_string) : null,
            'merchant_name' => $meta['merchant_name'] ?? $merchantName,
            'merchant_city' => $meta['merchant_city'] ?? $merchantCity,
            'is_demo' => (bool) ($meta['is_demo'] ?? $isDemo),
            'is_simulation' => (bool) ($meta['is_demo'] ?? $isDemo),
            'expired_at' => $tx->expired_at?->toIso8601String(),
            'periods' => $bills->pluck('periode')->values()->all(),
            'tagihan_ids' => $tx->targetTagihanIds(),
            'status_url' => url("/api/v1/public/payments/{$tx->order_id}/status"),
            'simulate_url' => url("/api/v1/public/payments/{$tx->order_id}/simulate"),
        ];
    }
}
