<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\AppSetting;
use App\Models\TransaksiPaymentGateway;
use App\Services\AndroidListenerGatewayService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

class AndroidListenerWebhookController extends Controller
{
    public function __construct(
        private readonly AndroidListenerGatewayService $gatewayService,
    ) {}

    /**
     * POST /api/v1/webhooks/android-listener (Bebas CSRF)
     * Menerima notifikasi dana masuk dari aplikasi Android Notification Listener.
     * Autentikasi: header `X-Listener-Secret` atau `Authorization: Bearer <secret>` atau body `secret`.
     */
    public function receive(Request $request): JsonResponse
    {
        if (! $this->gatewayService->isEnabled()) {
            return response()->json([
                'success' => false,
                'message' => 'Payment Gateway sedang dinonaktifkan oleh Admin.',
            ], 403);
        }

        $expectedSecret = AppSetting::ensureListenerSecret();
        $provided = trim((string) (
            $request->header('X-Listener-Secret')
            ?: $request->bearerToken()
            ?: $request->input('secret', '')
        ));

        if ($provided === '' || ! hash_equals($expectedSecret, $provided)) {
            return response()->json([
                'success' => false,
                'message' => 'Unauthorized: secret listener tidak valid.',
            ], 401);
        }

        $validated = $request->validate([
            'package_name' => ['nullable', 'string', 'max:160'],
            'app_name' => ['nullable', 'string', 'max:100'],
            'title' => ['nullable', 'string', 'max:255'],
            'text' => ['nullable', 'string', 'max:1000'],
            'message' => ['nullable', 'string', 'max:1000'],
            'body' => ['nullable', 'string', 'max:1000'],
            'amount' => ['nullable', 'integer', 'min:1'],
            'received_at' => ['nullable', 'string', 'max:60'],
        ]);

        $result = $this->gatewayService->handleIncomingNotification($validated, $request);

        return response()->json([
            'success' => $result['ok'],
            'matched' => $result['matched'] ?? false,
            'order_id' => $result['order_id'] ?? null,
            'parsed_amount' => $result['parsed_amount'] ?? null,
            'bills_paid' => $result['bills_paid'] ?? 0,
            'message' => $result['message'],
        ], $result['http_status']);
    }

    /**
     * POST /api/v1/admin/settings/qris-test (Khusus Admin)
     * Menguji pipeline webhook Android Listener (cocokkan ke order_id pending atau nominal tertentu).
     */
    public function testWebhook(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'order_id' => ['nullable', 'string', 'max:80'],
            'amount' => ['nullable', 'integer', 'min:500'],
            'text' => ['nullable', 'string', 'max:500'],
        ]);

        $amount = $validated['amount'] ?? null;
        if (! empty($validated['order_id'])) {
            $tx = TransaksiPaymentGateway::where('order_id', $validated['order_id'])->first();
            if (! $tx) {
                return response()->json([
                    'success' => false,
                    'message' => 'Transaksi QRIS dengan Order ID tersebut tidak ditemukan.',
                ], 404);
            }
            $amount = (int) $tx->gross_amount;
        }

        $text = trim((string) ($validated['text'] ?? ''));
        if ($text === '' && $amount !== null) {
            $text = 'Dana masuk QRIS sebesar Rp ' . number_format($amount, 0, ',', '.') . ' dari Uji Webhook Admin';
        } elseif ($text === '') {
            $text = 'Uji koneksi webhook Android Listener berhasil (tanpa transaksi pending).';
        }

        $result = $this->gatewayService->handleIncomingNotification([
            'package_name' => 'id.tirtatama.listener.test',
            'app_name' => 'Uji Webhook Admin',
            'title' => 'Pembayaran QRIS Masuk',
            'text' => $text,
            'amount' => $amount,
        ], $request);

        return response()->json([
            'success' => true,
            'matched' => $result['matched'] ?? false,
            'order_id' => $result['order_id'] ?? null,
            'parsed_amount' => $result['parsed_amount'] ?? null,
            'message' => $result['message'],
        ]);
    }
}
