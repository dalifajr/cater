<?php

namespace Tests\Feature;

use App\Models\User;
use Illuminate\Foundation\Testing\RefreshDatabase;
use Illuminate\Support\Facades\Hash;
use Tests\TestCase;

class HealthAndFoundationTest extends TestCase
{
    use RefreshDatabase;

    public function test_home_page_renders_flat_material_you_layout(): void
    {
        $response = $this->get('/');

        $response->assertOk();
        $response->assertSee('SiTirta');
        $response->assertSee('Portal Cek Tagihan');

        $this->get('/panduan')
            ->assertOk()
            ->assertSee('Panduan Cek')
            ->assertDontSee('Diterima Petugas');
        $this->get('/kontak')
            ->assertOk()
            ->assertSee('Kontak')
            ->assertDontSee('6281200000000');
        $this->get('/aplikasi-pengurus')
            ->assertOk()
            ->assertSee('Akses Pengurus Tersedia di Aplikasi Android')
            ->assertSee('kp-mob-item');

        // Rute web pengurus lama dialihkan ke halaman informasi aplikasi Android
        $this->get('/login')->assertRedirect('/aplikasi-pengurus');
        $this->get('/admin')->assertRedirect('/aplikasi-pengurus');
        $this->get('/bendahara')->assertRedirect('/aplikasi-pengurus');
        $this->get('/pimpinan')->assertRedirect('/aplikasi-pengurus');
    }

    public function test_api_v1_health_returns_expected_json_contract(): void
    {
        $response = $this->getJson('/api/v1/health');

        $response->assertOk()
            ->assertJson([
                'success' => true,
                'data' => [
                    'status' => 'ok',
                    'database' => 'ok',
                    'api_version' => 'v1',
                ],
            ])
            ->assertJsonStructure([
                'success',
                'message',
                'data' => [
                    'app',
                    'status',
                    'database',
                    'environment',
                    'timezone',
                    'server_time',
                    'api_version',
                    'apk_min_version',
                    'arch',
                    'php_version',
                    'git_commit',
                ],
            ]);
    }

    public function test_apk_download_returns_404_when_file_not_present(): void
    {
        $path = public_path('downloads/cater-app.apk');
        if (file_exists($path)) {
            $this->markTestSkipped('File APK sudah ada di public/downloads.');
        }

        $this->get('/downloads/cater-app.apk')->assertNotFound();
    }

    public function test_app_admin_artisan_command_can_list_and_reset_password(): void
    {
        $user = User::factory()->create([
            'name' => 'Admin Tata Usaha',
            'email' => 'admin@tirtatama.local',
            'password' => Hash::make('OldPassword123!'),
        ]);

        $this->artisan('app:admin', ['action' => 'status', '--json' => true])
            ->assertSuccessful();

        $this->artisan('app:admin', [
            'action' => 'reset',
            'identifier' => 'admin@tirtatama.local',
            '--password' => 'NewSecurePass2026!',
            '--json' => true,
        ])->assertSuccessful();

        $user->refresh();
        $this->assertTrue(Hash::check('NewSecurePass2026!', $user->password));
    }
}
