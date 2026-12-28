<?php

namespace App\Notifications;

use App\Models\SetoranCater;
use App\Models\User;
use Illuminate\Bus\Queueable;
use Illuminate\Notifications\Notification;

class SetoranPartialAlertNotification extends Notification
{
    use Queueable;

    public function __construct(
        protected SetoranCater $setoran,
        protected User $cater,
        protected User $bendahara,
    ) {
    }

    public function via(object $notifiable): array
    {
        return ['database'];
    }

    public function toArray(object $notifiable): array
    {
        return [
            'type' => 'setoran_parsial_alert',
            'title' => sprintf('Setoran Sebagian / Sisa Kas • %s', $this->cater->name),
            'message' => sprintf(
                'Setoran %s sebesar Rp %s diverifikasi %s, masih menyisakan tanggungan kas Rp %s. Catatan: %s',
                $this->setoran->kode_setoran,
                number_format((int) $this->setoran->total_nominal_fisik, 0, ',', '.'),
                $this->bendahara->name,
                number_format((int) $this->setoran->sisa_sesudah_setor, 0, ',', '.'),
                $this->setoran->catatan ?: '-'
            ),
            'setoran_id' => $this->setoran->id,
            'cater_id' => $this->cater->id,
            'sisa_sesudah_setor' => (int) $this->setoran->sisa_sesudah_setor,
            'action_url' => route('pimpinan.dashboard'),
        ];
    }
}
