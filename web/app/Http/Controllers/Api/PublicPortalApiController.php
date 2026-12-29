<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\Pelanggan;
use App\Models\Pembayaran;
use App\Models\Tagihan;
use App\Models\TransaksiPaymentGateway;
use App\Services\MidtransService;
use DomainException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;

class PublicPortalApiController extends Controller
{
    public function __construct(
        protected MidtransService $midtrans,
    ) {
    }

    /**
     * Privacy-by-design: samarkan sebagian nama & alamat pelanggan untuk portal publik tanpa login.
     */
    public static function maskName(string $name): string
    {
        $words = preg_split('/\s+/', trim($name)) ?: [];
        $masked = array_map(function (string $w): string {
            $len = mb_strlen($w);
            if ($len <= 2) {
                return mb_substr($w, 0, 1) . '*';
            }
            if (preg_match('/^\d/', $w)) {
                return $w; // Pertahankan kode seri seperti 01-0001
            }
            return mb_substr($w, 0, 2) . str_repeat('*', max(2, $len - 2));
        }, $words);

        return implode(' ', $masked);
    }

    public static function maskAddress(string $address): string
    {
        $clean = trim($address);
        if ($clean === '') {
            return 'Desa Tanjung Makmur';
        }
        $parts = array_map('trim', explode(',', $clean));
        if (count($parts) >= 2) {
            return 'Blok/RT tersamarkan, ' . end($parts);
        }
        return mb_substr($clean, 0, min(10, mb_strlen($clean))) . '****';
    }

    /**
     * GET /api/v1/public/bills/{nomor_id}
     * Mengembalikan info pelanggan tersamarkan (tanpa nomor telepon), daftar tagihan belum bayar (FIFO),
     * riwayat lunas, dan URL foto meter CORS-safe.
     */
    public function bills(Request $request, string $nomorId): JsonResponse
    {
        $cleanId = preg_replace('/\D/', '', $nomorId);
        if (strlen($cleanId) !== 6) {
            return response()->json([
                'success' => false,
                'message' => 'Nomor ID Pelanggan harus terdiri dari tepat 6 digit angka (contoh: 010001).',
            ], 422);
        }

        $pelanggan = Pelanggan::with(['jalur:id,kode_jalur,nama_jalur', 'golongan:id,nama_golongan'])
            ->where('nomor_id_pelanggan', $cleanId)
            ->first();

        if (! $pelanggan) {
            return response()->json([
                'success' => false,
                'message' => "Nomor ID Pelanggan {$cleanId} tidak ditemukan dalam sistem KP-SPAMS Tirta Tama.",
            ], 404);
        }

        $bills = Tagihan::with([
            'pembacaanMeter.fotoMeter',
            'pembayaran' => fn ($q) => $q->where('status_dana', '!=', 'dibatalkan')->latest('id'),
            'transaksiPaymentGateway' => fn ($q) => $q->latest('id'),
        ])
            ->where('pelanggan_id', $pelanggan->id)
            ->orderBy('periode')
            ->get();

        $host = rtrim($request->getSchemeAndHttpHost(), '/');
        $mapBill = function (Tagihan $t) use ($host, $pelanggan): array {
            $foto = $t->pembacaanMeter?->fotoMeter;
            $pay = $t->pembayaran->first();
            $lastTx = $t->transaksiPaymentGateway->first();
            $isPaid = in_array($t->status, ['lunas', 'menunggu_verifikasi_setoran'], true);

            return [
                'tagihan_id' => $t->id,
                'nomor_tagihan' => $t->nomor_tagihan,
                'periode' => $t->periode,
                'stan_lalu' => (int) ($t->pembacaanMeter?->stan_lalu ?? 0),
                'stan_kini' => (int) ($t->pembacaanMeter?->stan_kini ?? 0),
                'pemakaian_m3' => (int) $t->pemakaian_m3,
                'tarif_per_m3' => (int) $t->tarif_per_m3_snapshot,
                'biaya_pemakaian' => (int) $t->biaya_pemakaian,
                'biaya_abodemen' => (int) $t->biaya_abodemen,
                'total_tagihan' => (int) $t->total_tagihan,
                'status' => $isPaid ? 'lunas' : 'belum_bayar',
                'jatuh_tempo' => $t->jatuh_tempo?->toDateString(),
                'photo_url' => $foto && $foto->file_path ? ($host . '/api/v1/media/meter-photos/' . $foto->id) : null,
                'bukti_pdf_url' => route('portal.bukti-pdf', ['tagihan' => $t->id, 'id' => $pelanggan->nomor_id_pelanggan]),
                'pembayaran' => $pay ? [
                    'nomor_bukti' => $pay->nomor_bukti,
                    'kanal_bayar' => $pay->kanal_bayar,
                    'tanggal_bayar' => $pay->tanggal_bayar?->toIso8601String(),
                ] : null,
                'pending_order_id' => $lastTx && $lastTx->isPending() ? $lastTx->order_id : null,
            ];
        };

        $unpaid = $bills->where('status', 'belum_bayar')->values();
        $paid = $bills->whereIn('status', ['lunas', 'menunggu_verifikasi_setoran'])->sortByDesc('periode')->take(12)->values();

        return response()->json([
            'success' => true,
            'message' => 'Data tagihan pelanggan berhasil dimuat.',
            'data' => [
                'pelanggan' => [
                    'nomor_id_pelanggan' => $pelanggan->nomor_id_pelanggan,
                    'nama_tersamarkan' => self::maskName($pelanggan->nama_lengkap),
                    'alamat_tersamarkan' => self::maskAddress($pelanggan->alamat),
                    'jalur' => $pelanggan->jalur?->nama_jalur ?? ('Kode ' . $pelanggan->jalur?->kode_jalur),
                    'golongan' => $pelanggan->golongan?->nama_golongan ?? '-',
                    'status' => $pelanggan->status,
                ],
                'ringkasan' => [
                    'jumlah_belum_bayar' => $unpaid->count(),
                    'total_belum_bayar' => (int) $unpaid->sum('total_tagihan'),
                ],
                'midtrans_mode' => $this->midtrans->isConfigured()
                    ? ($this->midtrans->isProduction() ? 'production' : 'sandbox')
                    : 'sandbox_simulation',
                'tagihan_belum_bayar' => $unpaid->map($mapBill)->all(),
                'riwayat_lunas' => $paid->map($mapBill)->all(),
            ],
        ]);
    }

    /**
     * POST /api/v1/public/bills/{nomor_id}/checkout
     * Mendukung 1 tagihan (`tagihan_id`), beberapa tagihan (`tagihan_ids`), atau lunasi semua (`pay_all: true`).
     */
    public function checkout(Request $request, string $nomorId): JsonResponse
    {
        $validated = $request->validate([
            'tagihan_id' => ['nullable', 'integer', 'exists:tagihan,id'],
            'tagihan_ids' => ['nullable', 'array', 'min:1', 'max:36'],
            'tagihan_ids.*' => ['integer', 'exists:tagihan,id'],
            'pay_all' => ['nullable', 'boolean'],
        ]);

        $pelanggan = Pelanggan::where('nomor_id_pelanggan', $nomorId)->first();
        if (! $pelanggan) {
            return response()->json(['success' => false, 'message' => 'Pelanggan tidak ditemukan.'], 404);
        }

        $targetIds = [];
        if (! empty($validated['pay_all'])) {
            $targetIds = Tagihan::where('pelanggan_id', $pelanggan->id)
                ->where('status', 'belum_bayar')
                ->orderBy('periode')
                ->pluck('id')
                ->map(fn ($id) => (int) $id)
                ->all();

            if (empty($targetIds)) {
                return response()->json([
                    'success' => false,
                    'code' => 'ALREADY_PAID',
                    'message' => 'Semua tagihan untuk pelanggan ini sudah lunas.',
                ], 409);
            }
        } elseif (! empty($validated['tagihan_ids'])) {
            $targetIds = array_values(array_unique(array_map('intval', $validated['tagihan_ids'])));
            $ownedCount = Tagihan::where('pelanggan_id', $pelanggan->id)
                ->whereIn('id', $targetIds)
                ->count();
            if ($ownedCount !== count($targetIds)) {
                return response()->json([
                    'success' => false,
                    'message' => 'Sebagian tagihan tidak cocok dengan Nomor ID Pelanggan tersebut.',
                ], 404);
            }
        } elseif (! empty($validated['tagihan_id'])) {
            $tagihan = Tagihan::where('id', (int) $validated['tagihan_id'])
                ->where('pelanggan_id', $pelanggan->id)
                ->first();
            if (! $tagihan) {
                return response()->json(['success' => false, 'message' => 'Tagihan tidak cocok dengan Nomor ID Pelanggan tersebut.'], 404);
            }
            $targetIds = [$tagihan->id];
        } else {
            return response()->json([
                'success' => false,
                'message' => 'Pilih tagihan yang akan dibayar atau aktifkan bayar semua tagihan.',
            ], 422);
        }

        try {
            $snap = $this->midtrans->createSnapTransactionForBills($pelanggan, $targetIds, $request);

            return response()->json([
                'success' => true,
                'message' => $snap['is_simulation']
                    ? 'Transaksi Midtrans Simulasi Sandbox siap diselesaikan.'
                    : 'Token Midtrans Snap Sandbox berhasil dibuat.',
                'data' => [
                    'order_id' => $snap['order_id'],
                    'snap_token' => $snap['snap_token'],
                    'redirect_url' => $snap['redirect_url'],
                    'client_key' => $snap['client_key'],
                    'snap_script_url' => $snap['snap_script_url'],
                    'is_simulation' => $snap['is_simulation'],
                    'gross_amount' => $snap['gross_amount'],
                    'jumlah_tagihan' => $snap['jumlah_tagihan'],
                    'periodes' => $snap['periodes'],
                    'status_url' => route('api.v1.public.payment-status', ['order_id' => $snap['order_id']]),
                    'simulate_url' => route('api.v1.public.simulate-pay', ['order_id' => $snap['order_id']]),
                ],
            ], 201);
        } catch (DomainException $e) {
            return response()->json([
                'success' => false,
                'code' => 'ALREADY_PAID',
                'message' => $e->getMessage(),
            ], 409);
        }
    }

    /**
     * GET /api/v1/public/payments/{order_id}/status
     */
    public function paymentStatus(Request $request, string $orderId): JsonResponse
    {
        $tx = TransaksiPaymentGateway::with(['tagihan.pelanggan', 'pembayaran'])
            ->where('order_id', $orderId)
            ->first();

        if (! $tx) {
            return response()->json(['success' => false, 'message' => 'Transaksi tidak ditemukan.'], 404);
        }

        if ($tx->isPending() && $this->midtrans->isConfigured()) {
            $shouldSync = $request->boolean('force')
                || Cache::add('midtrans_poll_sync:' . $tx->order_id, true, 2);

            if ($shouldSync) {
                $this->midtrans->syncTransactionStatus($tx, $request);
                $tx->refresh();
                $tx->load(['tagihan.pelanggan', 'pembayaran']);
            }
        }

        $targetIds = $tx->targetTagihanIds();
        $payments = Pembayaran::with('tagihan.pelanggan')
            ->whereIn('tagihan_id', $targetIds)
            ->where('status_dana', '!=', 'dibatalkan')
            ->orderBy('id')
            ->get();

        $allBillsPaid = count($targetIds) > 0 && $payments->count() >= count($targetIds);
        $isPaid = $tx->isSettled()
            || $allBillsPaid
            || in_array($tx->tagihan?->status, ['lunas', 'menunggu_verifikasi_setoran'], true);

        $nomorIdPel = $tx->tagihan?->pelanggan?->nomor_id_pelanggan;

        return response()->json([
            'success' => true,
            'data' => [
                'order_id' => $tx->order_id,
                'transaction_status' => $tx->transaction_status,
                'payment_type' => $tx->payment_type,
                'gross_amount' => (int) $tx->gross_amount,
                'signature_verified' => (bool) $tx->signature_verified,
                'is_paid' => $isPaid,
                'jumlah_tagihan' => count($targetIds),
                'nomor_bukti' => $tx->pembayaran?->nomor_bukti ?? $payments->first()?->nomor_bukti,
                'settled_at' => $tx->settled_at?->toIso8601String(),
                'bukti_pdf_url' => $tx->tagihan && $nomorIdPel
                    ? route('portal.bukti-pdf', ['tagihan' => $tx->tagihan->id, 'id' => $nomorIdPel])
                    : null,
                'pembayaran' => $payments->map(fn (Pembayaran $p) => [
                    'periode' => $p->tagihan?->periode ?? '',
                    'nomor_bukti' => $p->nomor_bukti,
                    'nominal_bayar' => (int) $p->nominal_bayar,
                    'bukti_pdf_url' => $p->tagihan && $nomorIdPel
                        ? route('portal.bukti-pdf', ['tagihan' => $p->tagihan->id, 'id' => $nomorIdPel])
                        : null,
                ])->values()->all(),
            ],
        ]);
    }

    /**
     * POST /api/v1/public/payments/{order_id}/simulate-pay
     * Khusus mode Sandbox/non-production untuk menguji alur webhook SHA-512 secara penuh.
     */
    public function simulatePay(Request $request, string $orderId): JsonResponse
    {
        $tx = TransaksiPaymentGateway::where('order_id', $orderId)->first();
        if (! $tx) {
            return response()->json(['success' => false, 'message' => 'Order ID tidak ditemukan.'], 404);
        }

        $validated = $request->validate([
            'status' => ['nullable', 'in:settlement,expire,cancel'],
            'payment_type' => ['nullable', 'in:qris,bank_transfer,gopay,shopeepay'],
        ]);

        try {
            $res = $this->midtrans->simulateSandboxCallback(
                $tx,
                $validated['status'] ?? 'settlement',
                $validated['payment_type'] ?? 'qris',
                $request,
            );

            return response()->json([
                'success' => $res['ok'],
                'message' => $res['message'],
                'data' => [
                    'order_id' => $tx->order_id,
                    'transaction_status' => $res['transaksi']->transaction_status ?? $tx->transaction_status,
                    'signature_verified' => (bool) ($res['transaksi']->signature_verified ?? false),
                ],
            ], $res['http_status']);
        } catch (DomainException $e) {
            return response()->json(['success' => false, 'message' => $e->getMessage()], 403);
        }
    }

    /**
     * POST /api/v1/webhooks/midtrans (Bebas CSRF, Verifikasi SHA-512 & Idempoten)
     */
    public function webhookMidtrans(Request $request): JsonResponse
    {
        $payload = $request->all();
        $result = $this->midtrans->handleNotification($payload, $request);

        return response()->json([
            'success' => $result['ok'],
            'idempotent_replay' => $result['idempotent_replay'] ?? false,
            'message' => $result['message'],
        ], $result['http_status']);
    }
}
