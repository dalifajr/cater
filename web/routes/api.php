<?php

use App\Http\Controllers\Api\HealthController;
use Illuminate\Support\Facades\Route;

/*
|--------------------------------------------------------------------------
| KP-SPAMS Tirta Tama — REST API v1
|--------------------------------------------------------------------------
*/
Route::prefix('v1')->group(function () {
    // System & Health Check
    Route::get('/health', [HealthController::class, 'index'])
        ->middleware('throttle:60,1')
        ->name('api.v1.health');
});
