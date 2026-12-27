<?php

namespace App\Notifications;

use App\Models\JejakKoreksi;
use App\Models\PembacaanMeter;
use App\Models\User;
use Illuminate\Bus\Queueable;
use Illuminate\Notifications\Notification;

class CaterMisreadReportNotification extends Notification
{
    use Queueable;

    public function __construct(
        protected JejakKoreksi $koreksi,
        protected PembacaanMeter $reading,
        protected User $cater,
    ) {
    }

    public function via(object $notifiable): array
    {
        return ['database'];
    }

    public function toArray(object $notifiable): array
    {
        $pelanggan = $this->reading->pelanggan;
        $usulan = $this->koreksi->nilai_sesudah['stan_kini_usulan'] ?? null;

        return [
            'type' => 'cater_misread_report',
            'title' => sprintf(
                'Laporan Salah Catat • %s (%s)',
                $pelanggan?->nomor_id_pelanggan ?? '-',
                $this->reading->periode
            ),
            'message' => sprintf(
                '%s melaporkan salah catat pada %s (stan tercatat: %d m³%s). Alasan: %s',
                $this->cater->name,
                $pelanggan?->nama_lengkap ?? '-',
                (int) $this->reading->stan_kini,
                $usulan !== null ? ", usulan: {$usulan} m³" : '',
                $this->koreksi->alasan_koreksi
            ),
            'koreksi_id' => $this->koreksi->id,
            'reading_id' => $this->reading->id,
            'nomor_id_pelanggan' => $pelanggan?->nomor_id_pelanggan,
            'periode' => $this->reading->periode,
            'action_url' => route('admin.koreksi.show', $this->koreksi),
        ];
    }
}
