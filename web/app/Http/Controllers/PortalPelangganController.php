<?php

namespace App\Http\Controllers;

use App\Http\Controllers\Api\PublicPortalApiController;
use App\Models\AppSetting;
use App\Models\Pelanggan;
use App\Models\Tagihan;
use App\Models\TransaksiPaymentGateway;
use App\Services\AndroidListenerGatewayService;
use Barryvdh\DomPDF\Facade\Pdf;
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
