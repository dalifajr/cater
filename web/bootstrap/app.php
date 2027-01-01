<?php

use App\Http\Middleware\EnsureSingleRole;
use App\Http\Middleware\SecurityHeaders;
use Illuminate\Foundation\Application;
use Illuminate\Foundation\Configuration\Exceptions;
use Illuminate\Foundation\Configuration\Middleware;

return Application::configure(basePath: dirname(__DIR__))
    ->withRouting(
        web: __DIR__.'/../routes/web.php',
        api: __DIR__.'/../routes/api.php',
        apiPrefix: 'api',
        commands: __DIR__.'/../routes/console.php',
        health: '/up',
    )
    ->withMiddleware(function (Middleware $middleware) {
        $middleware->trustProxies(at: '*');
        $middleware->append(SecurityHeaders::class);

        $middleware->alias([
            'role' => EnsureSingleRole::class,
        ]);

        $middleware->validateCsrfTokens(except: [
            'api/v1/webhooks/midtrans',
            'api/v1/webhooks/android-listener',
        ]);
    })
    ->withExceptions(function (Exceptions $exceptions) {
        //
    })->create();
