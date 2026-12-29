<?php

namespace App\Services;

use App\Models\Pelanggan;
use App\Models\Pembayaran;
use App\Models\Tagihan;
use App\Models\TransaksiPaymentGateway;
use App\Models\User;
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

    private function coreChargeEndpoint(): string
    {
        return $this->isProduction()
            ? 'https://api.midtrans.com/v2/charge'
            : 'https://api.sandbox.midtrans.com/v2/charge';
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

    private function coreCancelEndpoint(string $orderId): string
    {
        return $this->isProduction()
            ? "https://api.midtrans.com/v2/{$orderId}/cancel"
            : "https://api.sandbox.midtrans.com/v2/{$orderId}/cancel";
    }

    /**
     * Best-effort menonaktifkan transaksi pending lama di sisi Midtrans (agar QRIS/VA lama tidak lagi bisa dibayar).
     * Mencoba /expire lalu fallback ke /cancel; tidak melempar exception bila 404 atau kunci belum memiliki izin.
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

            if ($res->successful() && (string) ($res->json('status_code') ?? '') !== '404') {
                return true;
            }

            $cancelRes = Http::withBasicAuth($this->serverKey(), '')
                ->acceptJson()
                ->timeout(5)
                ->post($this->coreCancelEndpoint($orderId));

            return $cancelRes->successful();
        } catch (\Throwable) {
            return false;
        }
    }

    /**
     * Batalkan transaksi QRIS Midtrans yang masih pending atas permintaan petugas Cater.
     * Sebelum membatalkan, selalu cek status terakhir di Midtrans agar pembayaran yang baru saja masuk tidak hilang.
     */
    public function cancelTransaction(
        TransaksiPaymentGateway $tx,
        ?User $actor = null,
        string $reason = 'Dibatalkan oleh petugas Cater',
        ?Request $request = null,
    ): array {
        if ($tx->isSettled()) {
            return [
                'ok' => false,
                'already_paid' => true,
                'http_status' => 409,
                'message' => 'Transaksi ini sudah berstatus LUNAS dan tidak dapat dibatalkan.',
                'transaksi' => $tx,
            ];
        }

        // Cek dulu ke Midtrans Status API (mencegah race-condition saat pelanggan baru saja scan & bayar 1 detik lalu)
        if ($tx->isPending() && $this->isConfigured()) {
            $syncRes = $this->syncTransactionStatus($tx, $request);
            $tx->refresh();
            if ($tx->isSettled()) {
                return [
                    'ok' => false,
                    'already_paid' => true,
                    'http_status' => 409,
                    'message' => 'Pembayaran baru saja diterima LUNAS oleh Midtrans sehingga tidak dibatalkan.',
                    'transaksi' => $tx,
                ];
            }
        }

        $remoteCancelled = false;
        if (! str_starts_with((string) $tx->snap_token, 'SIM-SNAP-') && ! str_starts_with((string) $tx->qr_string, 'SIM-QRIS-')) {
            $remoteCancelled = $this->expireRemoteTransaction($tx->order_id);
        }

        $meta = is_array($tx->raw_webhook_payload) ? $tx->raw_webhook_payload : [];
        $meta['cancelled_reason'] = $reason;
        $meta['cancelled_by'] = $actor?->id;
        $meta['cancelled_at'] = now()->toIso8601String();
        $meta['remote_expired'] = $remoteCancelled;

        $tx->update([
            'transaction_status' => 'cancel',
            'raw_webhook_payload' => $meta,
        ]);

        AuditLogger::log('cater_midtrans_qris_cancelled', $actor?->id, 'transaksi_payment_gateway', $tx->id, [
            'order_id' => $tx->order_id,
            'reason' => $reason,
            'remote_expired' => $remoteCancelled,
        ], $request);

        return [
            'ok' => true,
            'already_paid' => false,
            'remote_expired' => $remoteCancelled,
            'http_status' => 200,
            'message' => 'Transaksi QRIS berhasil dibatalkan. Tagihan tetap berstatus Belum Bayar.',
            'transaksi' => $tx->fresh(),
        ];
    }

    /**
     * Batalkan seluruh transaksi Midtrans yang masih pending untuk sebuah tagihan
     * (dipanggil saat nominal tagihan berubah akibat koreksi angka meter oleh Admin/Pimpinan).
     */
    public function invalidatePendingTransactionsForBill(Tagihan $tagihan, string $reason, ?Request $request = null): int
    {
        $pendingTxs = TransaksiPaymentGateway::where('transaction_status', 'pending')
            ->whereHas('tagihan', fn ($q) => $q->where('pelanggan_id', $tagihan->pelanggan_id))
            ->get()
            ->filter(fn (TransaksiPaymentGateway $tx) => in_array((int) $tagihan->id, $tx->targetTagihanIds(), true))
            ->values();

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
     * Batalkan di Midtrans (expire/cancel) dan HAPUS dari log rekonsiliasi seluruh transaksi Midtrans
     * yang belum lunas (pending/cancel/expire tanpa pembayaran) ketika tagihan dibayar tunai (Cash).
     *
     * @param  list<int>  $tagihanIds
     */
    public function purgeUnpaidTransactionsForBills(array $tagihanIds, string $reason, ?Request $request = null): int
    {
        $cleanIds = array_values(array_unique(array_map('intval', $tagihanIds)));
        if (empty($cleanIds)) {
            return 0;
        }

        $pelangganIds = Tagihan::whereIn('id', $cleanIds)->pluck('pelanggan_id')->unique()->all();
        if (empty($pelangganIds)) {
            return 0;
        }

        $unpaidTxs = TransaksiPaymentGateway::whereNull('pembayaran_id')
            ->whereNotIn('transaction_status', ['settlement', 'capture'])
            ->whereHas('tagihan', fn ($q) => $q->whereIn('pelanggan_id', $pelangganIds))
            ->get()
            ->filter(fn (TransaksiPaymentGateway $tx) => ! empty(array_intersect($tx->targetTagihanIds(), $cleanIds)))
            ->values();

        if ($unpaidTxs->isEmpty()) {
            return 0;
        }

        $supersededOrderIds = [];
        foreach ($unpaidTxs as $oldTx) {
            if ($oldTx->isPending()
                && ! str_starts_with((string) $oldTx->snap_token, 'SIM-SNAP-')
                && ! str_starts_with((string) $oldTx->qr_string, 'SIM-QRIS-')) {
                $this->expireRemoteTransaction($oldTx->order_id);
            }
            $supersededOrderIds[] = $oldTx->order_id;

            // Prinsip Non-Deletion (Proposal Bab 3.7.3): jangan hapus permanen baris riwayat gateway;
            // tandai 'cancel' + flag 'superseded_by_cash' agar disembunyikan di tampilan default Bendahara namun tetap teraudit.
            $meta = is_array($oldTx->raw_webhook_payload) ? $oldTx->raw_webhook_payload : [];
            $meta['superseded_by_cash'] = true;
            $meta['cancelled_reason'] = $reason;
            $meta['superseded_at'] = now()->toIso8601String();

            $oldTx->update([
                'transaction_status' => 'cancel',
                'expired_at' => now(),
                'raw_webhook_payload' => $meta,
            ]);
        }

        AuditLogger::log('midtrans_unpaid_superseded_on_cash_payment', $request?->user()?->id, 'transaksi_payment_gateway', null, [
            'reason' => $reason,
            'tagihan_ids' => $cleanIds,
            'superseded_orders' => $supersededOrderIds,
        ], $request);

        return count($supersededOrderIds);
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

        return $this->createSnapTransactionForBills($tagihan->pelanggan, [$tagihan->id], $request);
    }

    /**
     * Buat transaksi Snap untuk 1 atau beberapa tagihan sekaligus (termasuk "Bayar Semua Tagihan" di Portal Pelanggan).
     *
     * @param  list<int>  $tagihanIds
     */
    public function createSnapTransactionForBills(Pelanggan $pelanggan, array $tagihanIds, ?Request $request = null): array
    {
        $sortedIds = array_values(array_unique(array_map('intval', $tagihanIds)));
        sort($sortedIds);
        if (empty($sortedIds)) {
            throw new DomainException('Tidak ada tagihan belum bayar yang dipilih untuk dibayar.');
        }

        $staleOrderIdsToExpire = [];

        [$tx, $bills] = DB::transaction(function () use ($pelanggan, $sortedIds, &$staleOrderIdsToExpire): array {
            $bills = Tagihan::with('pelanggan')
                ->where('pelanggan_id', $pelanggan->id)
                ->whereIn('id', $sortedIds)
                ->orderBy('periode')
                ->lockForUpdate()
                ->get();

            if ($bills->count() !== count($sortedIds)) {
                throw new DomainException('Sebagian tagihan yang dipilih tidak ditemukan atau tidak cocok dengan ID Pelanggan.');
            }

            foreach ($bills as $b) {
                if ($b->status !== 'belum_bayar') {
                    throw new DomainException('Tagihan periode ' . $b->periode . ' sudah dibayar atau sedang diverifikasi. Tidak dapat membuat transaksi ganda.');
                }
            }

            $totalNominal = (int) $bills->sum('total_tagihan');
            $primaryBill = $bills->first();
            $isConfigured = $this->isConfigured();

            // Tandai transaksi pending lama milik pelanggan ini yang sudah lewat expired_at sebagai expire
            TransaksiPaymentGateway::where('transaction_status', 'pending')
                ->whereHas('tagihan', fn ($q) => $q->where('pelanggan_id', $pelanggan->id))
                ->whereNotNull('expired_at')
                ->where('expired_at', '<=', now())
                ->update(['transaction_status' => 'expire']);

            // Cek apakah sudah ada transaksi Snap pending aktif dengan daftar tagihan, mode, & total nominal identik
            $candidates = TransaksiPaymentGateway::where('transaction_status', 'pending')
                ->whereHas('tagihan', fn ($q) => $q->where('pelanggan_id', $pelanggan->id))
                ->where(function ($q) {
                    $q->whereNull('expired_at')->orWhere('expired_at', '>', now());
                })
                ->latest('id')
                ->get();

            foreach ($candidates as $cand) {
                $candIds = $cand->targetTagihanIds();
                sort($candIds);

                if ($cand->snap_token) {
                    $isSimToken = str_starts_with((string) $cand->snap_token, 'SIM-SNAP-');
                    $modeMatches = ($isConfigured && ! $isSimToken) || (! $isConfigured && $isSimToken);
                    $amountMatches = (int) $cand->gross_amount === $totalNominal;

                    if ($candIds === $sortedIds && $modeMatches && $amountMatches) {
                        return [$cand, $bills];
                    }
                }

                // Batalkan pending transaksi lama yang tumpang-tindih dengan salah satu tagihan target
                if (! empty(array_intersect($candIds, $sortedIds))) {
                    $meta = is_array($cand->raw_webhook_payload) ? $cand->raw_webhook_payload : [];
                    $meta['cancelled_reason'] = (int) $cand->gross_amount !== $totalNominal
                        ? 'nominal_atau_pilihan_tagihan_berubah'
                        : 'digantikan_transaksi_baru';
                    $meta['previous_amount'] = (int) $cand->gross_amount;
                    $meta['new_amount'] = $totalNominal;

                    $isSimToken = str_starts_with((string) $cand->snap_token, 'SIM-SNAP-');
                    $cand->update([
                        'transaction_status' => 'cancel',
                        'raw_webhook_payload' => $meta,
                    ]);

                    if (! $isSimToken && ! str_starts_with((string) $cand->qr_string, 'SIM-QRIS-')) {
                        $staleOrderIdsToExpire[] = $cand->order_id;
                    }
                }
            }

            $isMulti = $bills->count() > 1;
            $orderId = $isMulti
                ? sprintf(
                    'TT-ALL-%s-%s',
                    $pelanggan->nomor_id_pelanggan,
                    strtoupper(substr(bin2hex(random_bytes(3)), 0, 5))
                )
                : sprintf(
                    'TT-%s-%s-%s',
                    str_replace('-', '', $primaryBill->periode),
                    $pelanggan->nomor_id_pelanggan,
                    strtoupper(substr(bin2hex(random_bytes(3)), 0, 5))
                );

            $created = TransaksiPaymentGateway::create([
                'tagihan_id' => $primaryBill->id,
                'batch_tagihan_ids' => $sortedIds,
                'order_id' => $orderId,
                'gross_amount' => $totalNominal,
                'transaction_status' => 'pending',
                'idempotency_key' => (string) Str::uuid(),
                'signature_verified' => false,
                'expired_at' => now()->addHours(24),
            ]);

            return [$created, $bills];
        });

        // Expire transaksi basi di sisi Midtrans di luar DB::transaction agar tidak menahan lock database
        foreach (array_unique($staleOrderIdsToExpire) as $staleOrderId) {
            $this->expireRemoteTransaction($staleOrderId);
        }

        $isSimulation = ! $this->isConfigured();
        $redirectUrl = null;

        if (! $tx->snap_token) {
            if ($this->isConfigured()) {
                $itemDetails = $bills->map(fn (Tagihan $b) => [
                    'id' => $b->nomor_tagihan,
                    'price' => (int) $b->total_tagihan,
                    'quantity' => 1,
                    'name' => 'Tagihan Air ' . $b->periode . ' (' . $pelanggan->nomor_id_pelanggan . ')',
                ])->values()->all();

                $payload = [
                    'transaction_details' => [
                        'order_id' => $tx->order_id,
                        'gross_amount' => (int) $tx->gross_amount,
                    ],
                    'item_details' => $itemDetails,
                    'customer_details' => [
                        'first_name' => 'Pelanggan ' . $pelanggan->nomor_id_pelanggan,
                        'email' => 'pelanggan-' . $pelanggan->nomor_id_pelanggan . '@tirtatama.local',
                    ],
                    'callbacks' => [
                        'finish' => route('portal.check', ['id' => $pelanggan->nomor_id_pelanggan]),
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
                $tx->update([
                    'snap_token' => $snapToken,
                    'snap_redirect_url' => $redirectUrl !== '' ? $redirectUrl : null,
                ]);
            } else {
                // Mode Simulasi Sandbox (tanpa kunci eksternal — tetap memakai SHA-512 webhook yang sama)
                $snapToken = 'SIM-SNAP-' . strtoupper(Str::random(18));
                $tx->update(['snap_token' => $snapToken]);
            }
        }

        AuditLogger::log('midtrans_checkout_created', null, 'transaksi_payment_gateway', $tx->id, [
            'order_id' => $tx->order_id,
            'tagihan_ids' => $sortedIds,
            'jumlah_tagihan' => count($sortedIds),
            'gross_amount' => (int) $tx->gross_amount,
            'is_simulation' => $isSimulation,
        ], $request);

        return [
            'transaksi' => $tx->fresh(),
            'order_id' => $tx->order_id,
            'snap_token' => $tx->snap_token,
            'redirect_url' => $redirectUrl ?: $tx->snap_redirect_url,
            'client_key' => $this->clientKey(),
            'snap_script_url' => $this->snapScriptUrl(),
            'is_simulation' => $isSimulation,
            'gross_amount' => (int) $tx->gross_amount,
            'jumlah_tagihan' => count($sortedIds),
            'periodes' => $bills->pluck('periode')->values()->all(),
        ];
    }

    /**
     * Buat transaksi Midtrans QRIS langsung untuk layar HP Petugas Cater (mendukung 1 tagihan maupun multi-bulan).
     *
     * Strategi dua lapis:
     * 1. Mencoba Midtrans Core API QRIS (/v2/charge payment_type=qris) agar gambar QRIS & qr_string langsung tampil native di layar Cater.
     * 2. Jika Server Key hanya memiliki izin Snap Checkout (Core API 401/403), otomatis fallback ke Snap Checkout (/snap/v1/transactions)
     *    dengan kanal QRIS/VA agar layar QRIS Midtrans tetap bisa dibuka langsung dari aplikasi Cater.
     * 3. Jika kunci Midtrans belum dikonfigurasi (mode dev/simulasi), menyediakan QRIS simulasi SHA-512.
     *
     * @param  list<int>  $tagihanIds
     */
    public function createCaterQrisTransaction(User $cater, array $tagihanIds, ?Request $request = null): array
    {
        $sortedIds = array_values(array_unique(array_map('intval', $tagihanIds)));
        sort($sortedIds);
        if (empty($sortedIds)) {
            throw new DomainException('Pilih minimal satu tagihan belum bayar untuk pembayaran QRIS Midtrans.');
        }

        $staleOrderIdsToExpire = [];
        $activeJalurIds = $cater->activeJalurIds();

        [$tx, $bills] = DB::transaction(function () use ($cater, $sortedIds, $activeJalurIds, &$staleOrderIdsToExpire): array {
            $bills = Tagihan::with(['pelanggan', 'pembacaanMeter'])
                ->whereIn('id', $sortedIds)
                ->orderBy('periode')
                ->lockForUpdate()
                ->get();

            if ($bills->count() !== count($sortedIds)) {
                throw new DomainException('Sebagian tagihan yang dipilih tidak ditemukan.');
            }

            $pelangganIds = $bills->pluck('pelanggan_id')->unique();
            if ($pelangganIds->count() !== 1) {
                throw new DomainException('Semua tagihan dalam satu transaksi QRIS harus milik pelanggan yang sama.');
            }

            $pelanggan = $bills->first()->pelanggan;
            if (! in_array($pelanggan->jalur_id, $activeJalurIds, true)) {
                throw new DomainException('Akses ditolak: pelanggan di luar jalur penugasan Anda.');
            }

            foreach ($bills as $b) {
                if ($b->status !== 'belum_bayar') {
                    throw new DomainException("Tagihan periode {$b->periode} sudah dibayar atau sedang diverifikasi. Tidak dapat membuat QRIS ganda.");
                }
            }

            $totalNominal = (int) $bills->sum('total_tagihan');
            $primaryBill = $bills->first();
            $isConfigured = $this->isConfigured();

            // Cek apakah sudah ada transaksi QRIS pending aktif dengan daftar tagihan & total nominal identik
            $candidates = TransaksiPaymentGateway::where('transaction_status', 'pending')
                ->whereHas('tagihan', fn ($q) => $q->where('pelanggan_id', $pelanggan->id))
                ->where(function ($q) {
                    $q->whereNull('expired_at')->orWhere('expired_at', '>', now());
                })
                ->latest('id')
                ->get();

            foreach ($candidates as $cand) {
                $candIds = $cand->targetTagihanIds();
                sort($candIds);
                $isSim = str_starts_with((string) $cand->snap_token, 'SIM-SNAP-') || str_starts_with((string) $cand->qr_string, 'SIM-QRIS-');
                $modeMatches = ($isConfigured && ! $isSim) || (! $isConfigured && $isSim);
                $hasVisual = ($cand->qr_code_url !== null && $cand->qr_code_url !== '')
                    || ($cand->qr_string !== null && $cand->qr_string !== '')
                    || ($isSim && $cand->snap_token !== null);

                if ($candIds === $sortedIds && (int) $cand->gross_amount === $totalNominal && $modeMatches && $hasVisual) {
                    return [$cand, $bills];
                }

                // Batalkan pending transaksi lama yang tumpang-tindih dengan salah satu tagihan yang dipilih
                if (! empty(array_intersect($candIds, $sortedIds))) {
                    $cand->update(['transaction_status' => 'cancel']);
                    if (! $isSim) {
                        $staleOrderIdsToExpire[] = $cand->order_id;
                    }
                }
            }

            $orderId = sprintf(
                'TT-QR-%s-%s-%s',
                str_replace('-', '', $primaryBill->periode),
                $pelanggan->nomor_id_pelanggan,
                strtoupper(substr(bin2hex(random_bytes(3)), 0, 5))
            );

            $created = TransaksiPaymentGateway::create([
                'tagihan_id' => $primaryBill->id,
                'batch_tagihan_ids' => $sortedIds,
                'initiated_by' => $cater->id,
                'order_id' => $orderId,
                'payment_type' => 'qris',
                'gross_amount' => $totalNominal,
                'transaction_status' => 'pending',
                'idempotency_key' => (string) Str::uuid(),
                'signature_verified' => false,
                'expired_at' => now()->addMinutes(15),
            ]);

            return [$created, $bills];
        });

        foreach (array_unique($staleOrderIdsToExpire) as $staleOid) {
            $this->expireRemoteTransaction($staleOid);
        }

        $pelanggan = $bills->first()->pelanggan;
        $isSimulation = ! $this->isConfigured();
        $displayMode = 'simulation';
        $coreFallbackHint = null;

        $needsGatewayCall = empty($tx->qr_code_url) && empty($tx->snap_redirect_url) && empty($tx->qr_string);

        if ($needsGatewayCall) {
            $itemDetails = $bills->map(fn (Tagihan $b) => [
                'id' => $b->nomor_tagihan,
                'price' => (int) $b->total_tagihan,
                'quantity' => 1,
                'name' => 'Tagihan Air ' . $b->periode . ' (' . $pelanggan->nomor_id_pelanggan . ')',
            ])->values()->all();

            if ($this->isConfigured()) {
                $extractQr = static function (array $json): array {
                    $qrUrl = null;
                    foreach (($json['actions'] ?? []) as $act) {
                        if (is_array($act) && in_array($act['name'] ?? '', ['generate-qr-code', 'generate-qr-code-v2'], true) && ! empty($act['url'])) {
                            $qrUrl = (string) $act['url'];
                            break;
                        }
                    }
                    $qrStr = ! empty($json['qr_string']) ? (string) $json['qr_string'] : null;
                    return [$qrUrl, $qrStr];
                };

                // 1a. Coba Midtrans Core API QRIS standar (acquirer gopay) -> menghasilkan qr_string & gambar QRIS PNG langsung
                $coreRes = Http::withBasicAuth($this->serverKey(), '')
                    ->acceptJson()
                    ->timeout(12)
                    ->post($this->coreChargeEndpoint(), [
                        'payment_type' => 'qris',
                        'transaction_details' => [
                            'order_id' => $tx->order_id,
                            'gross_amount' => (int) $tx->gross_amount,
                        ],
                        'item_details' => $itemDetails,
                        'customer_details' => [
                            'first_name' => $pelanggan->nama_lengkap,
                            'email' => 'pelanggan-' . $pelanggan->nomor_id_pelanggan . '@tirtatama.local',
                        ],
                        'qris' => [
                            'acquirer' => 'gopay',
                        ],
                        'custom_expiry' => [
                            'expiry_duration' => 15,
                            'unit' => 'minute',
                        ],
                    ]);

                $coreJson = is_array($coreRes->json()) ? $coreRes->json() : [];
                $coreStatusCode = (string) ($coreJson['status_code'] ?? $coreRes->status());
                [$qrImageUrl, $qrString] = $extractQr($coreJson);

                // 1b. Jika kanal standalone 'qris' tidak aktif di Sandbox (status 402/500, bukan 401/403 permission),
                // otomatis coba Core API 'gopay' yang juga mengeluarkan QRIS PNG (generate-qr-code) di semua akun Midtrans!
                if (! ($coreRes->successful() && ($qrImageUrl || $qrString)) && ! in_array($coreRes->status(), [401, 403], true) && ! in_array($coreStatusCode, ['401', '403'], true)) {
                    $gopayRes = Http::withBasicAuth($this->serverKey(), '')
                        ->acceptJson()
                        ->timeout(12)
                        ->post($this->coreChargeEndpoint(), [
                            'payment_type' => 'gopay',
                            'transaction_details' => [
                                'order_id' => $tx->order_id,
                                'gross_amount' => (int) $tx->gross_amount,
                            ],
                            'item_details' => $itemDetails,
                            'customer_details' => [
                                'first_name' => $pelanggan->nama_lengkap,
                                'email' => 'pelanggan-' . $pelanggan->nomor_id_pelanggan . '@tirtatama.local',
                            ],
                            'custom_expiry' => [
                                'expiry_duration' => 15,
                                'unit' => 'minute',
                            ],
                        ]);

                    $gopayJson = is_array($gopayRes->json()) ? $gopayRes->json() : [];
                    [$gpQrUrl, $gpQrStr] = $extractQr($gopayJson);
                    if ($gopayRes->successful() && ($gpQrUrl || $gpQrStr)) {
                        $coreRes = $gopayRes;
                        $coreJson = $gopayJson;
                        $qrImageUrl = $gpQrUrl;
                        $qrString = $gpQrStr;
                    }
                }

                if ($coreRes->successful() && ($qrImageUrl || $qrString)) {
                    $tx->update([
                        'payment_type' => (string) ($coreJson['payment_type'] ?? 'qris'),
                        'qr_code_url' => $qrImageUrl,
                        'qr_string' => $qrString,
                        'expired_at' => ! empty($coreJson['expiry_time'])
                            ? \Carbon\Carbon::parse($coreJson['expiry_time'])
                            : now()->addMinutes(15),
                        'raw_webhook_payload' => $coreJson,
                    ]);
                    $displayMode = 'core_qris';
                } else {
                    // Catat alasan fallback agar mudah didiagnosis (umumnya Server Key Midtrans belum diberi izin Core API: Write)
                    $coreFallbackHint = in_array($coreRes->status(), [401, 403], true) || in_array($coreStatusCode, ['401', '403'], true)
                        ? 'Aktifkan izin "Core API: Write" pada Server Key Midtrans agar gambar QRIS tampil langsung di aplikasi tanpa membuka link.'
                        : (string) ($coreJson['status_message'] ?? ('Core API QRIS HTTP ' . $coreRes->status()));

                    // 2. Fallback otomatis ke Midtrans Snap (jika Server Key hanya memiliki izin Snap Checkout: Write)
                    $snapPayload = [
                        'transaction_details' => [
                            'order_id' => $tx->order_id,
                            'gross_amount' => (int) $tx->gross_amount,
                        ],
                        'item_details' => $itemDetails,
                        'customer_details' => [
                            'first_name' => $pelanggan->nama_lengkap,
                            'email' => 'pelanggan-' . $pelanggan->nomor_id_pelanggan . '@tirtatama.local',
                        ],
                        'enabled_payments' => ['other_qris', 'gopay', 'bca_va', 'bri_va', 'bni_va', 'permata_va'],
                        'callbacks' => [
                            'finish' => route('portal.check', ['id' => $pelanggan->nomor_id_pelanggan]),
                        ],
                        'expiry' => [
                            'unit' => 'minutes',
                            'duration' => 30,
                        ],
                    ];

                    $snapRes = Http::withBasicAuth($this->serverKey(), '')
                        ->acceptJson()
                        ->timeout(15)
                        ->post($this->snapEndpoint(), $snapPayload);

                    if (! $snapRes->successful() || ! $snapRes->json('token')) {
                        $tx->update([
                            'transaction_status' => 'failure',
                            'raw_webhook_payload' => [
                                'core_error' => $coreJson ?: $coreRes->body(),
                                'snap_error' => $snapRes->json() ?: $snapRes->body(),
                                'http_status' => $snapRes->status(),
                            ],
                        ]);
                        throw new DomainException('Midtrans gagal membuat QRIS/Snap (HTTP ' . $snapRes->status() . '). Periksa koneksi dan MIDTRANS_SERVER_KEY.');
                    }

                    $tx->update([
                        'snap_token' => (string) $snapRes->json('token'),
                        'snap_redirect_url' => (string) ($snapRes->json('redirect_url') ?? ''),
                        'expired_at' => now()->addMinutes(30),
                        'raw_webhook_payload' => [
                            'fallback_from_core_api' => true,
                            'core_http_status' => $coreRes->status(),
                            'core_status_code' => $coreStatusCode,
                            'core_message' => $coreJson['status_message'] ?? null,
                        ],
                    ]);
                    $displayMode = 'snap_redirect';
                }
            } else {
                // 3. Mode Simulasi Sandbox (tanpa kunci eksternal)
                $tx->update([
                    'snap_token' => 'SIM-SNAP-' . strtoupper(Str::random(16)),
                    'qr_string' => 'SIM-QRIS-' . $tx->order_id . '-' . $tx->gross_amount,
                ]);
                $displayMode = 'simulation';
            }
        } else {
            if ($tx->qr_code_url || ($tx->qr_string && ! str_starts_with((string) $tx->qr_string, 'SIM-QRIS-'))) {
                $displayMode = 'core_qris';
            } elseif ($tx->snap_redirect_url) {
                $displayMode = 'snap_redirect';
            } else {
                $displayMode = 'simulation';
            }
        }

        $tx = $tx->fresh();

        AuditLogger::log('cater_midtrans_qris_created', $cater->id, 'transaksi_payment_gateway', $tx->id, [
            'order_id' => $tx->order_id,
            'tagihan_ids' => $sortedIds,
            'gross_amount' => (int) $tx->gross_amount,
            'display_mode' => $displayMode,
            'core_fallback_hint' => $coreFallbackHint,
        ], $request);

        return [
            'transaksi' => $tx,
            'order_id' => $tx->order_id,
            'display_mode' => $displayMode,
            'is_simulation' => $isSimulation,
            'is_production' => $this->isProduction(),
            'gross_amount' => (int) $tx->gross_amount,
            'qr_code_url' => $tx->qr_code_url,
            'qr_string' => $tx->qr_string,
            'snap_token' => $tx->snap_token,
            'snap_redirect_url' => $tx->snap_redirect_url,
            'expired_at' => $tx->expired_at?->toIso8601String(),
            'core_fallback_hint' => $coreFallbackHint,
            'bills' => $bills->map(fn (Tagihan $b) => [
                'tagihan_id' => $b->id,
                'nomor_tagihan' => $b->nomor_tagihan,
                'periode' => $b->periode,
                'stan_lalu' => (int) ($b->pembacaanMeter?->stan_lalu ?? 0),
                'stan_kini' => (int) ($b->pembacaanMeter?->stan_kini ?? 0),
                'pemakaian_m3' => (int) $b->pemakaian_m3,
                'total_tagihan' => (int) $b->total_tagihan,
            ])->values()->all(),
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

            $targetIds = $tx->targetTagihanIds();
            $targetBills = Tagihan::with('pelanggan')
                ->whereIn('id', $targetIds)
                ->orderBy('periode')
                ->lockForUpdate()
                ->get();

            if ($targetBills->isEmpty()) {
                return [
                    'ok' => false,
                    'http_status' => 404,
                    'message' => 'Tagihan terkait transaksi Midtrans tidak ditemukan.',
                ];
            }

            $expectedBillsTotal = (int) $targetBills->sum('total_tagihan');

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
                if ((int) $tx->gross_amount !== $expectedBillsTotal) {
                    $flaggedPayload = $payload;
                    $flaggedPayload['amount_mismatch_alert'] = true;
                    $flaggedPayload['paid_gateway_amount'] = (int) $tx->gross_amount;
                    $flaggedPayload['current_bill_amount'] = $expectedBillsTotal;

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
                        'current_bill_amount' => $expectedBillsTotal,
                        'tagihan_ids' => $targetIds,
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

                $firstPembayaran = null;
                $createdCount = 0;
                $settledAt = now();

                foreach ($targetBills as $idx => $bill) {
                    // Pastikan tagihan belum punya pembayaran aktif dari kanal lain (anti double payment)
                    $existingActivePay = Pembayaran::where('tagihan_id', $bill->id)
                        ->where('status_dana', '!=', 'dibatalkan')
                        ->first();

                    if ($existingActivePay) {
                        $firstPembayaran ??= $existingActivePay;
                        continue;
                    }

                    $nomorBukti = sprintf(
                        'MT-%s-%s-%s',
                        str_replace('-', '', $bill->periode),
                        $bill->pelanggan->nomor_id_pelanggan,
                        strtoupper(substr(bin2hex(random_bytes(2)), 0, 4))
                    );

                    // UUID 36-karakter deterministik untuk tagihan kedua dst. dalam 1 QRIS multi-bulan
                    $submissionUuid = $idx === 0
                        ? $tx->idempotency_key
                        : preg_replace(
                            '/^(.{8})(.{4})(.{4})(.{4})(.{12})$/',
                            '$1-$2-$3-$4-$5',
                            md5($tx->idempotency_key . ':' . $bill->id)
                        );

                    $pembayaran = Pembayaran::create([
                        'client_submission_id' => $submissionUuid,
                        'nomor_bukti' => $nomorBukti,
                        'tagihan_id' => $bill->id,
                        'kanal_bayar' => 'midtrans',
                        'nominal_bayar' => (int) $bill->total_tagihan,
                        'tanggal_bayar' => $settledAt,
                        'diterima_oleh' => null,
                        'status_dana' => 'masuk_kas',
                        'is_locked' => true,
                    ]);

                    $bill->update(['status' => 'lunas']);
                    $firstPembayaran ??= $pembayaran;
                    $createdCount++;
                }

                $tx->update([
                    'pembayaran_id' => $firstPembayaran?->id,
                    'payment_type' => $paymentType,
                    'transaction_status' => $rawStatus,
                    'signature_verified' => true,
                    'raw_webhook_payload' => $payload,
                    'settled_at' => $tx->settled_at ?? $settledAt,
                ]);

                if ($createdCount === 0) {
                    return [
                        'ok' => true,
                        'http_status' => 200,
                        'idempotent_replay' => true,
                        'message' => 'Tagihan sudah tercatat lunas sebelumnya.',
                        'transaksi' => $tx->fresh(),
                    ];
                }

                AuditLogger::log('midtrans_payment_settled', $tx->initiated_by, 'pembayaran', $firstPembayaran?->id, [
                    'order_id' => $tx->order_id,
                    'nomor_bukti' => $firstPembayaran?->nomor_bukti,
                    'payment_type' => $paymentType,
                    'jumlah_tagihan' => $createdCount,
                    'nominal' => (int) $tx->gross_amount,
                    'initiated_by_cater' => $tx->initiated_by,
                ], $request);

                return [
                    'ok' => true,
                    'http_status' => 200,
                    'idempotent_replay' => false,
                    'message' => $createdCount > 1
                        ? "Pembayaran Midtrans terverifikasi dan {$createdCount} tagihan otomatis Lunas."
                        : 'Pembayaran Midtrans terverifikasi SHA-512 dan tagihan otomatis Lunas.',
                    'transaksi' => $tx->fresh(),
                ];
            }

            // Status pending / expire / cancel / deny / failure -> perbarui log transaksi, tagihan tetap belum_bayar
            $normalizedStatus = in_array($rawStatus, ['pending', 'expire', 'cancel', 'deny', 'failure'], true)
                ? $rawStatus
                : 'failure';

            // Jika order lama masih berstatus pending di Midtrans tetapi nominal tagihan sudah direvisi (atau sudah dibatalkan secara lokal),
            // tetap pertahankan status cancel agar order nominal basi tidak aktif kembali.
            if ($normalizedStatus === 'pending' && ((int) $tx->gross_amount !== $expectedBillsTotal || $tx->transaction_status === 'cancel')) {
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
                'message' => $normalizedStatus === 'cancel' && (int) $tx->gross_amount !== $expectedBillsTotal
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
