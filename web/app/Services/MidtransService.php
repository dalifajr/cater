<?php

namespace App\Services;

use App\Models\Pembayaran;
use App\Models\Tagihan;
use App\Models\TransaksiPaymentGateway;
use DomainException;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Str;

/**
 * Integrasi Payment Gateway Midtrans (Mode Sandbox & Simulasi Sandbox SHA-512).
 *
 * - Mendukung Midtrans Snap Sandbox API live ketika MIDTRANS_SERVER_KEY & MIDTRANS_CLIENT_KEY diisi di .env.
 * - Mendukung Mode Simulasi Sandbox SHA-512 bawaan ketika kunci Midtrans belum diisi (khusus non-production),
 *   sehingga seluruh alur checkout -> webhook SHA-512 -> lunas otomatis -> rekonsiliasi Bendahara dapat diuji kapan saja.
 * - Menerapkan DB::transaction + lockForUpdate() + idempotency key agar mustahil terjadi pembayaran ganda.
 */
class MidtransService
{
    public function isProduction(): bool
    {
        return (bool) config('services.midtrans.is_production', false);
    }

    public function clientKey(): string
    {
        return trim((string) config('services.midtrans.client_key', ''));
    }

    public function serverKey(): string
    {
        return trim((string) config('services.midtrans.server_key', ''));
    }

    public function webhookServerKey(): string
    {
        return trim((string) config('services.midtrans.webhook_server_key', ''));
    }

    public function isConfigured(): bool
    {
        return $this->serverKey() !== '' && $this->clientKey() !== '';
    }

    public function snapScriptUrl(): string
    {
        return $this->isProduction()
            ? 'https://app.midtrans.com/snap/snap.js'
            : 'https://app.sandbox.midtrans.com/snap/snap.js';
    }

    private function snapEndpoint(): string
    {
        return $this->isProduction()
            ? 'https://app.midtrans.com/snap/v1/transactions'
            : 'https://app.sandbox.midtrans.com/snap/v1/transactions';
    }

    private function coreStatusEndpoint(string $orderId): string
    {
        return $this->isProduction()
            ? "https://api.midtrans.com/v2/{$orderId}/status"
            : "https://api.sandbox.midtrans.com/v2/{$orderId}/status";
    }

    private function coreExpireEndpoint(string $orderId): string
    {
        return $this->isProduction()
            ? "https://api.midtrans.com/v2/{$orderId}/expire"
            : "https://api.sandbox.midtrans.com/v2/{$orderId}/expire";
    }

    /**
     * Best-effort menonaktifkan transaksi pending lama di sisi Midtrans (agar QRIS/VA lama tidak lagi bisa dibayar).
     * Tidak melempar exception bila Midtrans mengembalikan 404 (belum pilih kanal) atau kunci tidak memiliki izin Expire.
     */
    public function expireRemoteTransaction(string $orderId): bool
    {
        if (! $this->isConfigured() || $orderId === '') {
            return false;
        }

        try {
            $res = Http::withBasicAuth($this->serverKey(), '')
                ->acceptJson()
                ->timeout(5)
                ->post($this->coreExpireEndpoint($orderId));

            return $res->successful();
        } catch (\Throwable) {
            return false;
        }
    }

    /**
     * Batalkan seluruh transaksi Midtrans yang masih pending untuk sebuah tagihan
     * (dipanggil saat nominal tagihan berubah akibat koreksi angka meter oleh Admin/Pimpinan).
     */
    public function invalidatePendingTransactionsForBill(Tagihan $tagihan, string $reason, ?Request $request = null): int
    {
        $pendingTxs = TransaksiPaymentGateway::where('tagihan_id', $tagihan->id)
            ->where('transaction_status', 'pending')
            ->get();

        if ($pendingTxs->isEmpty()) {
            return 0;
        }

        $orderIdsToExpire = [];
        foreach ($pendingTxs as $oldTx) {
            $meta = is_array($oldTx->raw_webhook_payload) ? $oldTx->raw_webhook_payload : [];
            $meta['cancelled_reason'] = $reason;
            $meta['cancelled_at'] = now()->toIso8601String();
            $meta['new_bill_amount'] = (int) $tagihan->total_tagihan;

            $oldTx->update([
                'transaction_status' => 'cancel',
                'raw_webhook_payload' => $meta,
            ]);

            if (! str_starts_with((string) $oldTx->snap_token, 'SIM-SNAP-')) {
                $orderIdsToExpire[] = $oldTx->order_id;
            }
        }

        foreach ($orderIdsToExpire as $oid) {
            $this->expireRemoteTransaction($oid);
        }

        AuditLogger::log('midtrans_pending_invalidated_on_bill_change', $request?->user()?->id, 'tagihan', $tagihan->id, [
            'reason' => $reason,
            'cancelled_orders' => $pendingTxs->pluck('order_id')->all(),
            'new_total_tagihan' => (int) $tagihan->total_tagihan,
        ], $request);

        return $pendingTxs->count();
    }

    /**
     * Kunci efektif untuk penandatanganan & verifikasi SHA-512 (kunci asli Midtrans bila ada,
     * atau fallback kunci simulasi deterministik khusus non-production).
     */
    public function effectiveServerKey(): string
    {
        $configured = $this->serverKey();
        if ($configured !== '') {
            return $configured;
        }
        return 'SIM-SB-Mid-server-' . hash('sha256', (string) config('app.key', 'tirta-tama-sandbox'));
    }

    /**
     * Hitung SHA-512 Signature Key resmi sesuai spesifikasi Midtrans:
     * SHA512(order_id + status_code + gross_amount + ServerKey)
     */
    public function computeSignature(string $orderId, string $statusCode, string $grossAmount): string
    {
        return hash('sha512', $orderId . $statusCode . $grossAmount . $this->effectiveServerKey());
    }

    public function verifySignature(array $payload): bool
    {
        $orderId = (string) ($payload['order_id'] ?? '');
        $statusCode = (string) ($payload['status_code'] ?? '');
        $grossAmount = (string) ($payload['gross_amount'] ?? '');
        $received = (string) ($payload['signature_key'] ?? '');

        if ($orderId === '' || $statusCode === '' || $grossAmount === '' || $received === '') {
            return false;
        }

        $candidateKeys = array_values(array_unique(array_filter([
            $this->effectiveServerKey(),
            $this->webhookServerKey(),
        ], fn (string $k): bool => $k !== '')));

        foreach ($candidateKeys as $key) {
            $expected = hash('sha512', $orderId . $statusCode . $grossAmount . $key);
            if (hash_equals($expected, strtolower($received)) || hash_equals($expected, $received)) {
                return true;
            }
        }

        return false;
    }

    /**
     * Buat transaksi Snap untuk 1 tagihan pelanggan (anti-double-payment & idempoten).
     */
    public function createSnapTransaction(Tagihan $tagihan, ?Request $request = null): array
    {
        $tagihan->loadMissing('pelanggan');

        $staleOrderIdsToExpire = [];

        $tx = DB::transaction(function () use ($tagihan, &$staleOrderIdsToExpire): TransaksiPaymentGateway {
            /** @var Tagihan $locked */
            $locked = Tagihan::with('pelanggan')->lockForUpdate()->findOrFail($tagihan->id);

            if ($locked->status !== 'belum_bayar') {
                throw new DomainException('Tagihan periode ' . $locked->periode . ' sudah dibayar atau sedang diverifikasi. Tidak dapat membuat transaksi ganda.');
            }

            $isConfigured = $this->isConfigured();

            // Cek apakah sudah ada transaksi pending yang masih aktif, cocok modenya (live vs simulasi),
            // DAN nominal gross_amount-nya masih persis sama dengan nominal tagihan terbaru (anti nominal basi pasca revisi meter!)
            $existingPending = TransaksiPaymentGateway::where('tagihan_id', $locked->id)
                ->where('transaction_status', 'pending')
                ->where(function ($q) {
                    $q->whereNull('expired_at')->orWhere('expired_at', '>', now());
                })
                ->latest('id')
                ->first();

            if ($existingPending && $existingPending->snap_token) {
                $isSimToken = str_starts_with((string) $existingPending->snap_token, 'SIM-SNAP-');
                $modeMatches = ($isConfigured && ! $isSimToken) || (! $isConfigured && $isSimToken);
                $amountMatches = (int) $existingPending->gross_amount === (int) $locked->total_tagihan;

                if ($modeMatches && $amountMatches) {
                    return $existingPending;
                }

                // Token lama sudah tidak cocok (mode berubah atau nominal tagihan telah direvisi) -> batalkan transaksi lama
                $meta = is_array($existingPending->raw_webhook_payload) ? $existingPending->raw_webhook_payload : [];
                $meta['cancelled_reason'] = ! $amountMatches
                    ? 'nominal_tagihan_berubah_pasca_koreksi'
                    : 'mode_midtrans_berubah';
                $meta['previous_amount'] = (int) $existingPending->gross_amount;
                $meta['new_amount'] = (int) $locked->total_tagihan;

                $existingPending->update([
                    'transaction_status' => ! $amountMatches ? 'cancel' : 'expire',
                    'raw_webhook_payload' => $meta,
                ]);

                if (! $isSimToken) {
                    $staleOrderIdsToExpire[] = $existingPending->order_id;
                }
            }

            // Pastikan seluruh sisa transaksi pending lain pada tagihan ini yang berbeda nominal juga dibatalkan
            $otherMismatch = TransaksiPaymentGateway::where('tagihan_id', $locked->id)
                ->where('transaction_status', 'pending')
                ->where('gross_amount', '!=', (int) $locked->total_tagihan)
                ->get();
            foreach ($otherMismatch as $mTx) {
                $mTx->update(['transaction_status' => 'cancel']);
                if (! str_starts_with((string) $mTx->snap_token, 'SIM-SNAP-')) {
                    $staleOrderIdsToExpire[] = $mTx->order_id;
                }
            }

            // Tandai transaksi pending lama yang sudah lewat expired_at sebagai expire
            TransaksiPaymentGateway::where('tagihan_id', $locked->id)
                ->where('transaction_status', 'pending')
                ->whereNotNull('expired_at')
                ->where('expired_at', '<=', now())
                ->update(['transaction_status' => 'expire']);

            $orderId = sprintf(
                'TT-%s-%s-%s',
                str_replace('-', '', $locked->periode),
                $locked->pelanggan->nomor_id_pelanggan,
                strtoupper(substr(bin2hex(random_bytes(3)), 0, 5))
            );

            return TransaksiPaymentGateway::create([
                'tagihan_id' => $locked->id,
                'order_id' => $orderId,
                'gross_amount' => (int) $locked->total_tagihan,
                'transaction_status' => 'pending',
                'idempotency_key' => (string) Str::uuid(),
                'signature_verified' => false,
                'expired_at' => now()->addHours(24),
            ]);
        });

        // Expire transaksi basi di sisi Midtrans di luar DB::transaction agar tidak menahan lock database
        foreach (array_unique($staleOrderIdsToExpire) as $staleOrderId) {
            $this->expireRemoteTransaction($staleOrderId);
        }

        $isSimulation = ! $this->isConfigured();
        $redirectUrl = null;

        if (! $tx->snap_token) {
            if ($this->isConfigured()) {
                $payload = [
                    'transaction_details' => [
                        'order_id' => $tx->order_id,
                        'gross_amount' => (int) $tx->gross_amount,
                    ],
                    'item_details' => [
                        [
                            'id' => $tagihan->nomor_tagihan,
                            'price' => (int) $tx->gross_amount,
                            'quantity' => 1,
                            'name' => 'Tagihan Air ' . $tagihan->periode . ' (' . $tagihan->pelanggan->nomor_id_pelanggan . ')',
                        ],
                    ],
                    'customer_details' => [
                        'first_name' => 'Pelanggan ' . $tagihan->pelanggan->nomor_id_pelanggan,
                        'email' => 'pelanggan-' . $tagihan->pelanggan->nomor_id_pelanggan . '@tirtatama.local',
                    ],
                    'callbacks' => [
                        'finish' => route('portal.check', ['id' => $tagihan->pelanggan->nomor_id_pelanggan]),
                    ],
                    'expiry' => [
                        'unit' => 'hours',
                        'duration' => 24,
                    ],
                ];

                $response = Http::withBasicAuth($this->serverKey(), '')
                    ->acceptJson()
                    ->timeout(15)
                    ->post($this->snapEndpoint(), $payload);

                if (! $response->successful() || ! $response->json('token')) {
                    $tx->update([
                        'transaction_status' => 'failure',
                        'raw_webhook_payload' => [
                            'error' => $response->json() ?: $response->body(),
                            'http_status' => $response->status(),
                        ],
                    ]);
                    throw new DomainException('Midtrans Snap gagal membuat token pembayaran (HTTP ' . $response->status() . '). Periksa MIDTRANS_SERVER_KEY Sandbox.');
                }

                $snapToken = (string) $response->json('token');
                $redirectUrl = (string) ($response->json('redirect_url') ?? '');
                $tx->update(['snap_token' => $snapToken]);
            } else {
                // Mode Simulasi Sandbox (tanpa kunci eksternal — tetap memakai SHA-512 webhook yang sama)
                $snapToken = 'SIM-SNAP-' . strtoupper(Str::random(18));
                $tx->update(['snap_token' => $snapToken]);
            }
        }

        AuditLogger::log('midtrans_checkout_created', null, 'transaksi_payment_gateway', $tx->id, [
            'order_id' => $tx->order_id,
            'tagihan_id' => $tagihan->id,
            'gross_amount' => (int) $tx->gross_amount,
            'is_simulation' => $isSimulation,
        ], $request);

        return [
            'transaksi' => $tx->fresh(),
            'order_id' => $tx->order_id,
            'snap_token' => $tx->snap_token,
            'redirect_url' => $redirectUrl,
            'client_key' => $this->clientKey(),
            'snap_script_url' => $this->snapScriptUrl(),
            'is_simulation' => $isSimulation,
            'gross_amount' => (int) $tx->gross_amount,
        ];
    }

    /**
     * Memproses notifikasi webhook Midtrans secara aman, terverifikasi SHA-512, dan idempoten.
     *
     * Parameter $trustedFromApi hanya boleh bernilai true saat dipanggil dari syncTransactionStatus()
     * yang mengambil status langsung dari Midtrans Core Status API melalui HTTPS Basic Auth
     * (menghindari false-mismatch SHA-512 saat merchant memakai Secondary Server Key di Midtrans).
     */
    public function handleNotification(array $payload, ?Request $request = null, bool $trustedFromApi = false): array
    {
        $signatureMatched = $this->verifySignature($payload);

        if (! $trustedFromApi && ! $signatureMatched) {
            AuditLogger::log('midtrans_webhook_invalid_signature', null, 'transaksi_payment_gateway', null, [
                'order_id' => $payload['order_id'] ?? null,
                'status_code' => $payload['status_code'] ?? null,
            ], $request);

            return [
                'ok' => false,
                'http_status' => 403,
                'message' => 'Signature SHA-512 webhook tidak valid.',
            ];
        }

        $orderId = (string) ($payload['order_id'] ?? '');
        if ($orderId === '') {
            return [
                'ok' => false,
                'http_status' => 422,
                'message' => 'Payload transaksi Midtrans tidak memiliki order_id.',
            ];
        }

        if ($trustedFromApi) {
            $payload['_verification_source'] = $signatureMatched ? 'midtrans_api_sha512' : 'midtrans_status_api_basic_auth';
        }

        // Tangani ping resmi "Test notification URL" dari Dashboard Midtrans (order_id: payment_notif_test_*)
        // setelah signature SHA-512 terbukti valid, tanpa mengubah data tagihan/pembayaran.
        if (str_starts_with($orderId, 'payment_notif_test_')) {
            AuditLogger::log('midtrans_webhook_test_ping', null, 'transaksi_payment_gateway', null, [
                'order_id' => $orderId,
                'status_code' => $payload['status_code'] ?? null,
            ], $request);

            return [
                'ok' => true,
                'http_status' => 200,
                'test_ping' => true,
                'message' => 'Test notification URL Midtrans berhasil diverifikasi (SHA-512 valid).',
            ];
        }

        $rawStatus = strtolower((string) ($payload['transaction_status'] ?? 'pending'));
        $fraudStatus = strtolower((string) ($payload['fraud_status'] ?? 'accept'));
        $paymentType = strtolower((string) ($payload['payment_type'] ?? 'qris'));
        $grossNumeric = (int) round((float) ($payload['gross_amount'] ?? 0));

        return DB::transaction(function () use ($orderId, $rawStatus, $fraudStatus, $paymentType, $grossNumeric, $payload, $request): array {
            /** @var TransaksiPaymentGateway|null $tx */
            $tx = TransaksiPaymentGateway::where('order_id', $orderId)->lockForUpdate()->first();
            if (! $tx) {
                return [
                    'ok' => false,
                    'http_status' => 404,
                    'message' => "Transaksi order_id {$orderId} tidak ditemukan.",
                ];
            }

            if ($grossNumeric > 0 && $grossNumeric !== (int) $tx->gross_amount) {
                return [
                    'ok' => false,
                    'http_status' => 422,
                    'message' => 'Nominal gross_amount tidak sesuai dengan tagihan.',
                ];
            }

            /** @var Tagihan $tagihan */
            $tagihan = Tagihan::with('pelanggan')->lockForUpdate()->findOrFail($tx->tagihan_id);

            // Idempotency guard: bila transaksi ini sudah settlement sebelumnya -> langsung 200 OK tanpa membuat pembayaran ganda
            if ($tx->isSettled() && $tx->pembayaran_id !== null) {
                $tx->update([
                    'signature_verified' => true,
                    'raw_webhook_payload' => $payload,
                ]);
                return [
                    'ok' => true,
                    'http_status' => 200,
                    'idempotent_replay' => true,
                    'message' => 'Notifikasi sudah diproses sebelumnya (idempotent).',
                    'transaksi' => $tx->fresh(),
                ];
            }

            $isPaidNow = $rawStatus === 'settlement' || ($rawStatus === 'capture' && $fraudStatus === 'accept');

            if ($isPaidNow) {
                // Guard selisih nominal pasca revisi tagihan (misal pelanggan tetap membayar QRIS/VA lama sebelum sempat dibatalkan):
                // Jangan melunasi tagihan secara diam-diam dengan nominal berbeda — catat status settlement + flag audit untuk rekonsiliasi Bendahara.
                if ((int) $tx->gross_amount !== (int) $tagihan->total_tagihan) {
                    $flaggedPayload = $payload;
                    $flaggedPayload['amount_mismatch_alert'] = true;
                    $flaggedPayload['paid_gateway_amount'] = (int) $tx->gross_amount;
                    $flaggedPayload['current_bill_amount'] = (int) $tagihan->total_tagihan;

                    $tx->update([
                        'payment_type' => $paymentType,
                        'transaction_status' => $rawStatus,
                        'signature_verified' => true,
                        'raw_webhook_payload' => $flaggedPayload,
                        'settled_at' => now(),
                    ]);

                    AuditLogger::log('midtrans_amount_mismatch_after_bill_revision', null, 'transaksi_payment_gateway', $tx->id, [
                        'order_id' => $tx->order_id,
                        'paid_gateway_amount' => (int) $tx->gross_amount,
                        'current_bill_amount' => (int) $tagihan->total_tagihan,
                        'tagihan_id' => $tagihan->id,
                    ], $request);

                    return [
                        'ok' => true,
                        'http_status' => 200,
                        'idempotent_replay' => false,
                        'amount_mismatch' => true,
                        'message' => 'Pembayaran diterima untuk order nominal lama yang berbeda dengan tagihan hasil revisi. Ditandai untuk rekonsiliasi Bendahara.',
                        'transaksi' => $tx->fresh(),
                    ];
                }

                // Pastikan tagihan belum punya pembayaran aktif dari kanal lain (anti double payment)
                $existingActivePay = Pembayaran::where('tagihan_id', $tagihan->id)
                    ->where('status_dana', '!=', 'dibatalkan')
                    ->first();

                if ($existingActivePay) {
                    $tx->update([
                        'transaction_status' => $rawStatus,
                        'payment_type' => $paymentType,
                        'pembayaran_id' => $existingActivePay->id,
                        'signature_verified' => true,
                        'raw_webhook_payload' => $payload,
                        'settled_at' => $tx->settled_at ?? now(),
                    ]);
                    return [
                        'ok' => true,
                        'http_status' => 200,
                        'idempotent_replay' => true,
                        'message' => 'Tagihan sudah tercatat lunas sebelumnya.',
                        'transaksi' => $tx->fresh(),
                    ];
                }

                $nomorBukti = sprintf(
                    'MT-%s-%s-%s',
                    str_replace('-', '', $tagihan->periode),
                    $tagihan->pelanggan->nomor_id_pelanggan,
                    strtoupper(substr(bin2hex(random_bytes(2)), 0, 4))
                );

                $pembayaran = Pembayaran::create([
                    'client_submission_id' => $tx->idempotency_key,
                    'nomor_bukti' => $nomorBukti,
                    'tagihan_id' => $tagihan->id,
                    'kanal_bayar' => 'midtrans',
                    'nominal_bayar' => (int) $tx->gross_amount,
                    'tanggal_bayar' => now(),
                    'diterima_oleh' => null,
                    'status_dana' => 'masuk_kas',
                    'is_locked' => true,
                ]);

                $tagihan->update(['status' => 'lunas']);

                $tx->update([
                    'pembayaran_id' => $pembayaran->id,
                    'payment_type' => $paymentType,
                    'transaction_status' => $rawStatus,
                    'signature_verified' => true,
                    'raw_webhook_payload' => $payload,
                    'settled_at' => now(),
                ]);

                AuditLogger::log('midtrans_payment_settled', null, 'pembayaran', $pembayaran->id, [
                    'order_id' => $tx->order_id,
                    'nomor_bukti' => $pembayaran->nomor_bukti,
                    'payment_type' => $paymentType,
                    'nominal' => (int) $pembayaran->nominal_bayar,
                ], $request);

                return [
                    'ok' => true,
                    'http_status' => 200,
                    'idempotent_replay' => false,
                    'message' => 'Pembayaran Midtrans terverifikasi SHA-512 dan tagihan otomatis Lunas.',
                    'transaksi' => $tx->fresh(),
                ];
            }

            // Status pending / expire / cancel / deny / failure -> perbarui log transaksi, tagihan tetap belum_bayar
            $normalizedStatus = in_array($rawStatus, ['pending', 'expire', 'cancel', 'deny', 'failure'], true)
                ? $rawStatus
                : 'failure';

            // Jika order lama masih berstatus pending di Midtrans tetapi nominal tagihan sudah direvisi (atau sudah dibatalkan secara lokal),
            // tetap pertahankan status cancel agar order nominal basi tidak aktif kembali.
            if ($normalizedStatus === 'pending' && ((int) $tx->gross_amount !== (int) $tagihan->total_tagihan || $tx->transaction_status === 'cancel')) {
                $normalizedStatus = 'cancel';
                $payload['cancelled_reason'] = 'nominal_tagihan_berubah_pasca_koreksi';
            }

            $tx->update([
                'payment_type' => $paymentType ?: $tx->payment_type,
                'transaction_status' => $normalizedStatus,
                'signature_verified' => true,
                'raw_webhook_payload' => $payload,
            ]);

            return [
                'ok' => true,
                'http_status' => 200,
                'idempotent_replay' => false,
                'message' => $normalizedStatus === 'cancel' && (int) $tx->gross_amount !== (int) $tagihan->total_tagihan
                    ? 'Order lama dibatalkan karena nominal tagihan telah direvisi.'
                    : "Status transaksi diperbarui menjadi {$normalizedStatus}.",
                'transaksi' => $tx->fresh(),
            ];
        });
    }

    /**
     * Simulasi pembayaran Sandbox (khusus non-production) dengan membangun payload webhook SHA-512 valid
     * dan menjalankannya lewat handleNotification() yang sama dengan Midtrans live.
     */
    public function simulateSandboxCallback(
        TransaksiPaymentGateway $tx,
        string $targetStatus = 'settlement',
        string $paymentType = 'qris',
        ?Request $request = null,
    ): array {
        if ($this->isProduction()) {
            throw new DomainException('Simulasi pembayaran dilarang pada mode produksi.');
        }

        $statusCode = match ($targetStatus) {
            'settlement', 'capture' => '200',
            'pending' => '201',
            default => '202',
        };
        $grossStr = number_format((float) $tx->gross_amount, 2, '.', '');
        $signature = $this->computeSignature($tx->order_id, $statusCode, $grossStr);

        $payload = [
            'order_id' => $tx->order_id,
            'status_code' => $statusCode,
            'gross_amount' => $grossStr,
            'transaction_status' => $targetStatus,
            'fraud_status' => 'accept',
            'payment_type' => $paymentType,
            'signature_key' => $signature,
            'simulated' => true,
            'transaction_time' => now()->format('Y-m-d H:i:s'),
        ];

        return $this->handleNotification($payload, $request);
    }

    /**
     * Sinkronisasi status transaksi langsung ke Midtrans Status API (bila kunci dikonfigurasi).
     */
    public function syncTransactionStatus(TransaksiPaymentGateway $tx, ?Request $request = null): array
    {
        if (! $this->isConfigured()) {
            // Cek apakah sudah kedaluwarsa secara lokal
            if ($tx->isPending() && $tx->expired_at && $tx->expired_at->isPast()) {
                $tx->update(['transaction_status' => 'expire']);
            }
            return [
                'ok' => true,
                'synced_remote' => false,
                'message' => 'Mode simulasi Sandbox aktif (status diambil dari basis data lokal).',
                'transaksi' => $tx->fresh(),
            ];
        }

        $res = Http::withBasicAuth($this->serverKey(), '')
            ->acceptJson()
            ->timeout(12)
            ->get($this->coreStatusEndpoint($tx->order_id));

        if (! $res->successful() || ! is_array($res->json())) {
            return [
                'ok' => false,
                'synced_remote' => false,
                'message' => 'Gagal menghubungi Midtrans Status API (HTTP ' . $res->status() . ').',
                'transaksi' => $tx,
            ];
        }

        $data = $res->json();
        $apiStatusCode = (string) ($data['status_code'] ?? '');

        // Midtrans Core Status API mengembalikan HTTP 200 dengan status_code 404 bila pelanggan belum memilih kanal bayar di popup Snap
        if ($apiStatusCode === '404') {
            if ($tx->isPending() && $tx->expired_at && $tx->expired_at->isPast()) {
                $tx->update(['transaction_status' => 'expire']);
                return [
                    'ok' => true,
                    'synced_remote' => true,
                    'message' => 'Transaksi telah kedaluwarsa (belum dibayar melewati batas waktu).',
                    'transaksi' => $tx->fresh(),
                ];
            }

            return [
                'ok' => true,
                'synced_remote' => true,
                'message' => 'Menunggu pelanggan memilih metode dan menyelesaikan pembayaran di Midtrans.',
                'transaksi' => $tx->fresh(),
            ];
        }

        if ((string) ($data['order_id'] ?? '') !== $tx->order_id) {
            return [
                'ok' => false,
                'synced_remote' => true,
                'message' => 'Respons Midtrans Status API tidak cocok dengan order_id transaksi.',
                'transaksi' => $tx,
            ];
        }

        // Response berasal langsung dari Midtrans Status API via HTTPS Basic Auth Server Key
        $handled = $this->handleNotification($data, $request, trustedFromApi: true);
        $handled['synced_remote'] = true;
        return $handled;
    }
}
