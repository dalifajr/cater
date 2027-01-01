<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\AppSetting;
use App\Models\Pelanggan;
use App\Models\Pembayaran;
use App\Models\Tagihan;
use App\Models\TransaksiPaymentGateway;
use App\Services\AndroidListenerGatewayService;
use App\Services\MidtransService;
use DomainException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class PublicPortalApiController extends Controller
{
    public function __construct(
        protected MidtransService $midtrans,
        protected AndroidListenerGatewayService $gatewayService,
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
            if ($len <= 1) {
                return $w;
            }
            if ($len === 2) {
                return mb_substr($w, 0, 1) . '*';
            }
            if (preg_match('/^\d/', $w)) {
                return $w; // Pertahankan kode seri seperti 01-0001
            }
            return mb_substr($w, 0, 1) . str_repeat('*', $len - 2) . mb_substr($w, -1);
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
     * Pesan informasi status sambungan bagi pelanggan pada Portal Pembayaran (khususnya Putus Sementara / Nonaktif).
     */
    public static function statusNoticeFor(Pelanggan $pelanggan, int $unpaidCount = 0, int $totalUnpaid = 0): ?array
    {
        if ($pelanggan->status === 'putus_sementara') {
            $amountText = $unpaidCount > 0
                ? ' (' . $unpaidCount . ' bulan • Rp ' . number_format($totalUnpaid, 0, ',', '.') . ')'
                : '';

            return [
                'code' => 'putus_sementara',
                'label' => 'Putus Sementara',
                'title' => 'Sambungan Air Telah Dilakukan Pemutusan Sementara',
                'message' => $unpaidCount > 0
                    ? "Sambungan air Anda telah dilakukan pemutusan sementara. Untuk pengajuan pengaktifan kembali, dimohon untuk melunasi tunggakan tersisa{$amountText} terlebih dahulu, kemudian hubungi pengurus KP-SPAMS Tirta Tama."
                    : 'Sambungan air Anda telah dilakukan pemutusan sementara. Seluruh tunggakan telah lunas, silakan hubungi pengurus KP-SPAMS Tirta Tama untuk pengajuan pengaktifan kembali.',
                'post_payment_message' => 'Sambungan air Anda berstatus Pemutusan Sementara. Setelah seluruh tunggakan tersisa lunas, silakan hubungi pengurus KP-SPAMS Tirta Tama untuk pengajuan pengaktifan kembali.',
            ];
        }

        if ($pelanggan->status === 'nonaktif') {
            $amountText = $unpaidCount > 0
                ? ' (' . $unpaidCount . ' bulan • Rp ' . number_format($totalUnpaid, 0, ',', '.') . ')'
                : '';

            return [
                'code' => 'nonaktif',
                'label' => 'Nonaktif',
                'title' => 'Sambungan Air Berstatus Nonaktif',
                'message' => $unpaidCount > 0
                    ? "Sambungan air Anda saat ini berstatus nonaktif. Dimohon untuk melunasi tunggakan tersisa{$amountText} dan menghubungi pengurus KP-SPAMS Tirta Tama untuk pengajuan pengaktifan kembali."
                    : 'Sambungan air Anda saat ini berstatus nonaktif. Silakan hubungi pengurus KP-SPAMS Tirta Tama untuk informasi pengaktifan kembali.',
                'post_payment_message' => 'Sambungan air Anda berstatus Nonaktif. Setelah tunggakan tersisa lunas, silakan hubungi pengurus KP-SPAMS Tirta Tama untuk pengajuan pengaktifan kembali.',
            ];
        }

        return null;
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
            ->orderByDesc('periode')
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
        $totalUnpaid = (int) $unpaid->sum('total_tagihan');
        $statusNotice = self::statusNoticeFor($pelanggan, $unpaid->count(), $totalUnpaid);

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
                'status_notice' => $statusNotice,
                'ringkasan' => [
                    'jumlah_belum_bayar' => $unpaid->count(),
                    'total_belum_bayar' => $totalUnpaid,
                ],
                'payment_gateway_enabled' => $this->gatewayService->isEnabled(),
                'payment_provider' => 'android_listener',
                'midtrans_mode' => $this->gatewayService->isConfigured() ? 'android_listener_qris' : 'demo_qris',
                'tagihan_belum_bayar' => $unpaid->map($mapBill)->all(),
                'riwayat_lunas' => $paid->map($mapBill)->all(),
            ],
        ]);
    }

    /**
     * POST /api/v1/public/bills/{nomor_id}/checkout
     * Mendukung 1 tagihan (`tagihan_id`), beberapa tagihan (`tagihan_ids`), atau lunasi semua (`pay_all: true`).
     * Menghasilkan QRIS Dinamis EMVCo + Kode Unik 3 Digit (Android Listener Payment Gateway).
     */
    public function checkout(Request $request, string $nomorId): JsonResponse
    {
        if (! $this->gatewayService->isEnabled()) {
            return response()->json([
                'success' => false,
                'message' => 'Pembayaran Cashless (Payment Gateway) saat ini sedang dinonaktifkan oleh pengurus.',
            ], 403);
        }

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

        $bills = Tagihan::with('pelanggan')
            ->where('pelanggan_id', $pelanggan->id)
            ->whereIn('id', $targetIds)
            ->orderBy('periode')
            ->get();

        try {
            $session = $this->gatewayService->createQrisTransaction($bills, null, $request, 'portal');
            $allUnpaidQuery = Tagihan::where('pelanggan_id', $pelanggan->id)->where('status', 'belum_bayar');
            $statusNotice = self::statusNoticeFor(
                $pelanggan,
                (int) (clone $allUnpaidQuery)->count(),
                (int) (clone $allUnpaidQuery)->sum('total_tagihan')
            );

            return response()->json([
                'success' => true,
                'message' => $statusNotice
                    ? $statusNotice['message']
                    : ($session['is_demo']
                        ? 'QRIS Cashless (Mode Demo) siap dipindai.'
                        : 'QRIS Dinamis siap dipindai menggunakan E-Wallet atau Mobile Banking.'),
                'data' => [
                    'provider' => $session['provider'],
                    'pelanggan_status' => $pelanggan->status,
                    'status_notice' => $statusNotice,
                    'order_id' => $session['order_id'],
                    'is_simulation' => $session['is_demo'],
                    'is_demo' => $session['is_demo'],
                    'base_amount' => $session['base_amount'],
                    'unique_code' => $session['unique_code'],
                    'gross_amount' => $session['gross_amount'],
                    'merchant_name' => $session['merchant_name'],
                    'merchant_city' => $session['merchant_city'],
                    'qr_string' => $session['qr_string'],
                    'qr_svg_data_uri' => $session['qr_svg_data_uri'],
                    'expired_at' => $session['expired_at'],
                    'jumlah_tagihan' => $bills->count(),
                    'periodes' => $session['periods'],
                    'status_url' => route('api.v1.public.payment-status', ['order_id' => $session['order_id']]),
                    'simulate_url' => route('api.v1.public.simulate-pay', ['order_id' => $session['order_id']]),
                ],
            ], 201);
        } catch (DomainException $e) {
            $msg = $e->getMessage();
            $code = str_contains($msg, 'dinonaktifkan') ? 403 : 409;
            return response()->json([
                'success' => false,
                'code' => $code === 403 ? 'GATEWAY_DISABLED' : 'ALREADY_PAID',
                'message' => $msg,
            ], $code);
        }
    }

    /**
     * GET /api/v1/public/payments/{order_id}/status
     */
    public function paymentStatus(Request $request, string $orderId): JsonResponse
    {
        $this->gatewayService->expireStaleTransactions();

        $tx = TransaksiPaymentGateway::with(['tagihan.pelanggan', 'pembayaran'])
            ->where('order_id', $orderId)
            ->first();

        if (! $tx) {
            return response()->json(['success' => false, 'message' => 'Transaksi tidak ditemukan.'], 404);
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
        $meta = is_array($tx->raw_webhook_payload) ? $tx->raw_webhook_payload : [];

        return response()->json([
            'success' => true,
            'data' => [
                'provider' => $meta['provider'] ?? 'android_listener',
                'order_id' => $tx->order_id,
                'transaction_status' => $tx->transaction_status,
                'payment_type' => $tx->payment_type,
                'base_amount' => (int) ($meta['base_amount'] ?? $tx->gross_amount),
                'unique_code' => (int) ($meta['unique_code'] ?? 0),
                'gross_amount' => (int) $tx->gross_amount,
                'signature_verified' => (bool) $tx->signature_verified,
                'is_paid' => $isPaid,
                'jumlah_tagihan' => count($targetIds),
                'nomor_bukti' => $tx->pembayaran?->nomor_bukti ?? $payments->first()?->nomor_bukti,
                'settled_at' => $tx->settled_at?->toIso8601String(),
                'expired_at' => $tx->expired_at?->toIso8601String(),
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
     * Khusus non-production / mode demo untuk menguji pelunasan QRIS Android Listener.
     */
    public function simulatePay(Request $request, string $orderId): JsonResponse
    {
        if (app()->isProduction()) {
            return response()->json([
                'success' => false,
                'message' => 'Simulasi pembayaran tidak diizinkan pada lingkungan produksi.',
            ], 403);
        }

        $tx = TransaksiPaymentGateway::where('order_id', $orderId)->first();
        if (! $tx) {
            return response()->json(['success' => false, 'message' => 'Order ID tidak ditemukan.'], 404);
        }

        $validated = $request->validate([
            'status' => ['nullable', 'in:settlement,expire,cancel'],
        ]);

        $targetStatus = $validated['status'] ?? 'settlement';
        if ($targetStatus === 'settlement') {
            $this->gatewayService->settleTransaction($tx, null, $request, ['simulated_portal' => true]);
        } else {
            $tx->update(['transaction_status' => $targetStatus]);
        }

        $tx->refresh();

        return response()->json([
            'success' => true,
            'message' => $targetStatus === 'settlement'
                ? 'Simulasi pelunasan QRIS berhasil diproses.'
                : 'Simulasi status ' . strtoupper($targetStatus) . ' berhasil diterapkan.',
            'data' => [
                'order_id' => $tx->order_id,
                'transaction_status' => $tx->transaction_status,
                'signature_verified' => (bool) $tx->signature_verified,
            ],
        ]);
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
