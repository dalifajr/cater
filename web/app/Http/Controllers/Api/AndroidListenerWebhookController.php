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
     * Memverifikasi autentikasi webhook dari Android Notification Listener.
     * Mendukung 2 mode:
     * 1. HMAC-SHA256 (Jualan Notification Listener): `X-Timestamp` + `X-Signature = hmac_sha256("$timestamp.$rawBody", $secret)`
     * 2. Secret langsung: header `X-Listener-Secret`, `Authorization: Bearer <secret>`, atau body `secret`.
     */
    private function isAuthenticatedListener(Request $request, string $expectedSecret): bool
    {
        $timestamp = trim((string) $request->header('X-Timestamp', ''));
        $signature = strtolower(trim((string) $request->header('X-Signature', '')));
        if ($timestamp !== '' && $signature !== '') {
            $rawBody = (string) $request->getContent();
            $computed = hash_hmac('sha256', $timestamp . '.' . $rawBody, $expectedSecret);
            if (hash_equals($computed, $signature)) {
                return true;
            }
        }

        $provided = trim((string) (
            $request->header('X-Listener-Secret')
            ?: $request->bearerToken()
            ?: $request->input('secret', '')
        ));

        return $provided !== '' && hash_equals($expectedSecret, $provided);
    }

    /**
     * POST /api/v1/webhooks/android-listener/listener/test-connection
     * POST /api/v1/webhooks/android-listener/test-connection
     * POST /api/v1/listener/test-connection
     * Handshake resmi tombol "Test Koneksi" dari aplikasi Android Notification Listener.
     */
    public function testConnection(Request $request): JsonResponse
    {
        if (! $this->gatewayService->isEnabled()) {
            return response()->json([
                'success' => false,
                'message' => 'Payment Gateway sedang dinonaktifkan oleh Admin.',
            ], 403);
        }

        $expectedSecret = AppSetting::ensureListenerSecret();
        if (! $this->isAuthenticatedListener($request, $expectedSecret)) {
            return response()->json([
                'success' => false,
                'message' => 'Unauthorized: Shared Secret / X-Signature tidak cocok dengan konfigurasi SiTirta.',
            ], 401);
        }

        $deviceId = trim((string) $request->input('device_id', 'android-device'));
        $appVersion = trim((string) $request->input('app_version', ''));
        $appLabel = 'Android Notification Listener' . ($appVersion !== '' ? " v{$appVersion}" : '') . ($deviceId !== '' && $deviceId !== 'android-device' ? " ({$deviceId})" : '');

        AppSetting::recordListenerCommunication($appLabel);

        return response()->json([
            'success' => true,
            'connected' => true,
            'message' => 'Koneksi Android Notification Listener dengan SiTirta berhasil terhubung!',
            'data' => [
                'listener_connected' => true,
                'listener_last_ping_at' => AppSetting::getString(AppSetting::ANDROID_LISTENER_LAST_PING_AT),
                'listener_last_app' => AppSetting::getString(AppSetting::ANDROID_LISTENER_LAST_APP),
            ],
        ]);
    }

    /**
     * POST /api/v1/webhooks/android-listener (Bebas CSRF)
     * POST /api/v1/listener/payment (Alias kompatibel Jualan Notification Listener)
     * Menerima notifikasi dana masuk dari aplikasi Android Notification Listener.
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
        if (! $this->isAuthenticatedListener($request, $expectedSecret)) {
            return response()->json([
                'success' => false,
                'message' => 'Unauthorized: Shared Secret / X-Signature listener tidak valid.',
            ], 401);
        }

        $validated = $request->validate([
            'type' => ['nullable', 'string', 'max:40'],
            'action' => ['nullable', 'string', 'max:40'],
            'event' => ['nullable', 'string', 'max:40'],
            'package_name' => ['nullable', 'string', 'max:160'],
            'source_app' => ['nullable', 'string', 'max:160'],
            'app_name' => ['nullable', 'string', 'max:100'],
            'title' => ['nullable', 'string', 'max:255'],
            'text' => ['nullable', 'string', 'max:1000'],
            'raw_text' => ['nullable', 'string', 'max:1000'],
            'message' => ['nullable', 'string', 'max:1000'],
            'body' => ['nullable', 'string', 'max:1000'],
            'reference' => ['nullable', 'string', 'max:160'],
            'amount' => ['nullable', 'integer', 'min:1'],
            'received_at' => ['nullable', 'string', 'max:60'],
            'metadata' => ['nullable', 'array'],
        ]);

        // Normalisasi field dari Jualan Notification Listener (`source_app`, `raw_text`)
        if (empty($validated['package_name']) && ! empty($validated['source_app'])) {
            $validated['package_name'] = $validated['source_app'];
        }
        if (empty($validated['text']) && ! empty($validated['raw_text'])) {
            $validated['text'] = $validated['raw_text'];
        }

        // Catat komunikasi real dari aplikasi Android Notification Listener ke SiTirta
        $appLabel = trim((string) (
            $validated['app_name']
            ?? $validated['source_app']
            ?? $validated['package_name']
            ?? 'Android Notification Listener'
        ));
        AppSetting::recordListenerCommunication($appLabel);

        // Mode handshake / heartbeat dari aplikasi Android Notification Listener
        $signal = strtolower(trim((string) (
            $validated['type']
            ?? $validated['action']
            ?? $validated['event']
            ?? ''
        )));
        if (in_array($signal, ['ping', 'heartbeat', 'handshake', 'connect'], true)) {
            return response()->json([
                'success' => true,
                'connected' => true,
                'matched' => false,
                'message' => 'Koneksi Android Notification Listener dengan SiTirta berhasil diverifikasi.',
                'data' => [
                    'listener_connected' => true,
                    'listener_last_ping_at' => AppSetting::getString(AppSetting::ANDROID_LISTENER_LAST_PING_AT),
                    'listener_last_app' => AppSetting::getString(AppSetting::ANDROID_LISTENER_LAST_APP),
                ],
            ]);
        }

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
     * Menguji pipeline webhook Android Listener (hanya berfungsi setelah ada komunikasi real dari aplikasi Notif Listener).
     */
    public function testWebhook(Request $request): JsonResponse
    {
        $lastPingAt = AppSetting::getString(AppSetting::ANDROID_LISTENER_LAST_PING_AT);
        if ($lastPingAt === null || $lastPingAt === '') {
            return response()->json([
                'success' => false,
                'listener_connected' => false,
                'message' => 'Belum ada komunikasi dari aplikasi Notification Listener. Hubungkan aplikasi listener ke URL webhook & secret ini terlebih dahulu.',
            ], 422);
        }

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
