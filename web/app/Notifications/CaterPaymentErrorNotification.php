<?php

namespace App\Notifications;

use App\Models\JejakKoreksi;
use App\Models\Pembayaran;
use App\Models\User;
use Illuminate\Bus\Queueable;
use Illuminate\Notifications\Notification;

class CaterPaymentErrorNotification extends Notification
{
    use Queueable;

    public function __construct(
        protected JejakKoreksi $koreksi,
        protected Pembayaran $pembayaran,
        protected User $cater,
    ) {
    }

    public function via(object $notifiable): array
    {
        return ['database'];
    }

    public function toArray(object $notifiable): array
    {
        $tagihan = $this->pembayaran->tagihan;
        $pelanggan = $tagihan?->pelanggan;

        return [
            'type' => 'cater_payment_error',
            'title' => sprintf(
                'Laporan Salah Input Bayar • %s (%s)',
                $pelanggan?->nomor_id_pelanggan ?? '-',
                $tagihan?->periode ?? '-'
            ),
            'message' => sprintf(
                '%s mengajukan pembatalan pembayaran tunai Rp %s (%s) atas nama %s. Alasan: %s',
                $this->cater->name,
                number_format((int) $this->pembayaran->nominal_bayar, 0, ',', '.'),
                $this->pembayaran->nomor_bukti,
                $pelanggan?->nama_lengkap ?? '-',
                $this->koreksi->alasan_koreksi
            ),
            'koreksi_id' => $this->koreksi->id,
            'pembayaran_id' => $this->pembayaran->id,
            'cater_id' => $this->cater->id,
            'action_url' => route('bendahara.setoran.index', ['cater' => $this->cater->id]),
        ];
    }
}
