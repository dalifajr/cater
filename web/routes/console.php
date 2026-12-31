<?php

use App\Models\PeriodePencatatan;
use Illuminate\Foundation\Inspiring;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\Schedule;

Artisan::command('inspire', function () {
    $this->comment(Inspiring::quote());
})->purpose('Display an inspiring quote');

Artisan::command('kpspams:period-rollover', function () {
    PeriodePencatatan::syncAutoRolloverIfEnabled();
    $this->info('Sinkronisasi periode otomatis selesai.');
})->purpose('Buka periode bulan baru & tutup periode lama secara otomatis bila diaktifkan');

Schedule::command('kpspams:period-rollover')->dailyAt('00:05');
