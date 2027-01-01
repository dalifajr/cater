<?php

namespace App\Http\Controllers;

use App\Http\Controllers\Api\PublicPortalApiController;
use App\Models\AppSetting;
use App\Models\Pelanggan;
use App\Models\Tagihan;
use App\Models\TransaksiPaymentGateway;
use App\Services\AndroidListenerGatewayService;
use App\Services\QrisDynamicService;
use Barryvdh\DomPDF\Facade\Pdf;
use DomainException;
use Illuminate\Http\RedirectResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Response;
use Illuminate\View\View;

class PortalPelangganController extends Controller
{
    public function __construct(
        protected AndroidListenerGatewayService $gatewayService,
    ) {
    }

    public function check(Request $request): View
    {
        $rawId = trim((string) $request->query('id', ''));
        $orderId = trim((string) $request->query('order_id', ''));
        $paymentBanner = null;

        if ($orderId !== '') {
            $this->gatewayService->expireStaleTransactions();
            $redirectTx = TransaksiPaymentGateway::with('tagihan.pelanggan')
                ->where('order_id', $orderId)
                ->first();

            if ($redirectTx) {
                if ($rawId === '' && $redirectTx->tagihan?->pelanggan) {
                    $rawId = $redirectTx->tagihan->pelanggan->nomor_id_pelanggan;
                }

                if ($redirectTx->isSettled()) {
                    $paymentBanner = [
                        'type' => 'success',
                        'message' => "Pembayaran digital ({$redirectTx->order_id}) berhasil diverifikasi dan tagihan sudah berstatus LUNAS.",
                    ];
                } elseif ($redirectTx->isPending()) {
                    $paymentBanner = [
                        'type' => 'info',
                        'message' => "Transaksi {$redirectTx->order_id} masih menunggu penyelesaian pembayaran. Refresh halaman setelah membayar.",
                    ];
                }
            }
        }

        $cleanId = preg_replace('/\D/', '', $rawId);

        $pelanggan = null;
        $unpaidBills = collect();
        $paidBills = collect();
        $errorMsg = null;

        if ($rawId !== '') {
            if (strlen($cleanId) !== 6) {
                $errorMsg = 'Nomor ID Pelanggan harus terdiri dari tepat 6 digit angka (contoh: 010001).';
            } else {
                $pelanggan = Pelanggan::with(['jalur', 'golongan'])
                    ->where('nomor_id_pelanggan', $cleanId)
                    ->first();

                if (! $pelanggan) {
                    $errorMsg = "Nomor ID Pelanggan {$cleanId} tidak ditemukan. Periksa kembali kartu pelanggan atau struk terakhir Anda.";
                } else {
                    $allBills = Tagihan::with([
                        'pembacaanMeter.fotoMeter',
                        'pembayaran' => fn ($q) => $q->where('status_dana', '!=', 'dibatalkan')->latest('id'),
                    ])
                        ->where('pelanggan_id', $pelanggan->id)
                        ->orderBy('periode')
                        ->get();

                    $unpaidBills = $allBills->where('status', 'belum_bayar')->values();
                    $paidBills = $allBills->whereIn('status', ['lunas', 'menunggu_verifikasi_setoran'])
                        ->sortByDesc('periode')
                        ->take(12)
                        ->values();
                }
            }
        }

        $statusNotice = $pelanggan
            ? PublicPortalApiController::statusNoticeFor(
                $pelanggan,
                $unpaidBills->count(),
                (int) $unpaidBills->sum('total_tagihan')
            )
            : null;

        return view('portal.tagihan', [
            'queryId' => $rawId,
            'errorMsg' => $errorMsg,
            'paymentBanner' => $paymentBanner,
            'pelanggan' => $pelanggan,
            'statusNotice' => $statusNotice,
            'maskedName' => $pelanggan ? PublicPortalApiController::maskName($pelanggan->nama_lengkap) : null,
            'maskedAddress' => $pelanggan ? PublicPortalApiController::maskAddress($pelanggan->alamat) : null,
            'unpaidBills' => $unpaidBills,
            'paidBills' => $paidBills,
            'paymentGatewayEnabled' => $this->gatewayService->isEnabled(),
            'gatewayConfig' => AppSetting::gatewayConfigPayload(includeSecret: false),
        ]);
    }

    public function payQris(Request $request, QrisDynamicService $qrisService): View|RedirectResponse
    {
        $cleanId = preg_replace('/\D/', '', (string) $request->query('id', ''));
        $tagihanId = $request->query('tagihan_id') ? (int) $request->query('tagihan_id') : null;
        $payAll = $request->boolean('pay_all');
        $orderId = trim((string) $request->query('order_id', ''));

        if (strlen($cleanId) !== 6) {
            return redirect()->route('portal.check');
        }

        $pelanggan = Pelanggan::with(['jalur', 'golongan'])
            ->where('nomor_id_pelanggan', $cleanId)
            ->first();

        if (! $pelanggan) {
            return redirect()->route('portal.check', ['id' => $cleanId]);
        }

        if (! $this->gatewayService->isEnabled()) {
            return view('portal.bayar-qris', [
                'pelanggan' => $pelanggan,
                'maskedName' => PublicPortalApiController::maskName($pelanggan->nama_lengkap),
                'maskedAddress' => PublicPortalApiController::maskAddress($pelanggan->alamat),
                'errorMsg' => 'Pembayaran Cashless (QRIS) saat ini sedang dinonaktifkan oleh pengurus. Silakan lakukan pembayaran tunai melalui petugas Cater atau kantor Bendahara.',
                'session' => null,
                'bills' => collect(),
                'statusNotice' => null,
            ]);
        }

        $this->gatewayService->expireStaleTransactions();

        $session = null;
        $bills = collect();
        $errorMsg = null;

        // 1. Jika dibuka dengan order_id yang sudah ada (misal refresh halaman)
        if ($orderId !== '') {
            $tx = TransaksiPaymentGateway::with('tagihan')
                ->where('order_id', $orderId)
                ->first();

            if ($tx && $tx->tagihan && (int) $tx->tagihan->pelanggan_id === (int) $pelanggan->id) {
                $targetIds = $tx->targetTagihanIds();
                $bills = Tagihan::where('pelanggan_id', $pelanggan->id)
                    ->whereIn('id', $targetIds)
                    ->orderBy('periode')
                    ->get();

                $meta = is_array($tx->raw_webhook_payload) ? $tx->raw_webhook_payload : [];
                $qrString = (string) ($tx->qr_string ?? '');
                $session = [
                    'provider' => $meta['provider'] ?? 'android_listener',
                    'order_id' => $tx->order_id,
                    'transaction_status' => $tx->transaction_status,
                    'is_settled' => $tx->isSettled(),
                    'is_demo' => ! $this->gatewayService->isConfigured(),
                    'base_amount' => (int) ($meta['base_amount'] ?? $tx->gross_amount),
                    'unique_code' => (int) ($meta['unique_code'] ?? 0),
                    'gross_amount' => (int) $tx->gross_amount,
                    'merchant_name' => (string) ($meta['merchant_name'] ?? AppSetting::getString(AppSetting::QRIS_MERCHANT_NAME, 'KP-SPAMS Tirta Tama')),
                    'merchant_city' => (string) ($meta['merchant_city'] ?? AppSetting::getString(AppSetting::QRIS_MERCHANT_CITY, 'OKU')),
                    'qr_string' => $qrString,
                    'qr_svg_data_uri' => $qrString !== '' ? $qrisService->renderSvgDataUri($qrString) : null,
                    'expired_at' => $tx->expired_at?->toIso8601String(),
                    'status_url' => route('api.v1.public.payment-status', ['order_id' => $tx->order_id]),
                    'simulate_url' => route('api.v1.public.simulate-pay', ['order_id' => $tx->order_id]),
                ];
            } else {
                $errorMsg = 'Transaksi QRIS tidak ditemukan atau tidak sesuai dengan ID Pelanggan.';
            }
        } else {
            // 2. Buat / lanjutkan QRIS untuk tagihan tertentu atau seluruh tagihan belum bayar
            $billsQuery = Tagihan::with('pelanggan')
                ->where('pelanggan_id', $pelanggan->id)
                ->where('status', 'belum_bayar')
                ->orderBy('periode');

            if ($payAll) {
                $bills = $billsQuery->get();
            } elseif ($tagihanId) {
                $bills = $billsQuery->where('id', $tagihanId)->get();
            }

            if ($bills->isEmpty()) {
                return redirect()->route('portal.check', ['id' => $cleanId]);
            }

            try {
                $created = $this->gatewayService->createQrisTransaction($bills, null, $request, 'portal');
                $session = [
                    'provider' => $created['provider'],
                    'order_id' => $created['order_id'],
                    'transaction_status' => 'pending',
                    'is_settled' => false,
                    'is_demo' => $created['is_demo'],
                    'base_amount' => $created['base_amount'],
                    'unique_code' => $created['unique_code'],
                    'gross_amount' => $created['gross_amount'],
                    'merchant_name' => $created['merchant_name'],
                    'merchant_city' => $created['merchant_city'],
                    'qr_string' => $created['qr_string'],
                    'qr_svg_data_uri' => $created['qr_svg_data_uri'],
                    'expired_at' => $created['expired_at'],
                    'status_url' => route('api.v1.public.payment-status', ['order_id' => $created['order_id']]),
                    'simulate_url' => route('api.v1.public.simulate-pay', ['order_id' => $created['order_id']]),
                ];
            } catch (DomainException $e) {
                $errorMsg = $e->getMessage();
            }
        }

        $allUnpaid = Tagihan::where('pelanggan_id', $pelanggan->id)->where('status', 'belum_bayar');
        $statusNotice = PublicPortalApiController::statusNoticeFor(
            $pelanggan,
            (int) (clone $allUnpaid)->count(),
            (int) (clone $allUnpaid)->sum('total_tagihan')
        );

        return view('portal.bayar-qris', [
            'pelanggan' => $pelanggan,
            'maskedName' => PublicPortalApiController::maskName($pelanggan->nama_lengkap),
            'maskedAddress' => PublicPortalApiController::maskAddress($pelanggan->alamat),
            'session' => $session,
            'bills' => $bills,
            'statusNotice' => $statusNotice,
            'errorMsg' => $errorMsg,
            'payAll' => $payAll,
            'tagihanId' => $tagihanId,
        ]);
    }

    public function buktiPdf(Request $request, Tagihan $tagihan): Response
    {
        $nomorId = preg_replace('/\D/', '', (string) $request->query('id', ''));
        $tagihan->load([
            'pelanggan.jalur',
            'pelanggan.golongan',
            'pembacaanMeter',
            'pembayaran.penerima',
            'transaksiPaymentGateway',
        ]);

        if (! $tagihan->pelanggan || $tagihan->pelanggan->nomor_id_pelanggan !== $nomorId) {
            abort(403, 'Akses ditolak: Nomor ID Pelanggan tidak sesuai dengan dokumen tagihan ini.');
        }

        $maskPrivacy = true;
        $maskedName = PublicPortalApiController::maskName($tagihan->pelanggan->nama_lengkap);
        $maskedAddress = PublicPortalApiController::maskAddress($tagihan->pelanggan->alamat);

        $pdf = Pdf::loadView('pdf.bukti-tagihan', compact('tagihan', 'maskPrivacy', 'maskedName', 'maskedAddress'))
            ->setPaper('a5', 'portrait');

        return $pdf->download('bukti-' . $tagihan->nomor_tagihan . '.pdf');
    }
}
