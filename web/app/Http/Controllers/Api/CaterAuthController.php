<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\AppSetting;
use App\Models\Jalur;
use App\Models\JejakKoreksi;
use App\Models\Pelanggan;
use App\Models\Pembayaran;
use App\Models\PeriodePencatatan;
use App\Models\Role;
use App\Models\Tagihan;
use App\Models\TransaksiPaymentGateway;
use App\Models\User;
use App\Models\VersiTarif;
use App\Services\AuditLogger;
use App\Services\CaterCashLedgerService;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Storage;

class CaterAuthController extends Controller
{
    public function __construct(
        private readonly CaterCashLedgerService $ledgerService,
    ) {}

    public function login(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'username' => ['required', 'string', 'max:64'],
            'password' => ['required', 'string'],
            'device_name' => ['nullable', 'string', 'max:100'],
        ]);

        $identifier = trim($validated['username']);
        $phoneVariants = User::phoneLookupVariants($identifier);

        /** @var User|null $user */
        $user = User::with([
            'role',
            'roles',
            'penugasanCater' => fn ($q) => $q->where('is_active', true)->with('jalur'),
        ])
            ->where(function ($q) use ($identifier, $phoneVariants) {
                $q->where('username', $identifier)
                    ->orWhere('email', $identifier);
                if (! empty($phoneVariants)) {
                    $q->orWhereIn('phone', $phoneVariants);
                }
            })
            ->first();

        if (!$user || !Hash::check($validated['password'], $user->password)) {
            AuditLogger::recordLogin($user?->id, $identifier, 'android', false, 'Kredensial salah', $request);
            return response()->json([
                'success' => false,
                'message' => 'Username, email, nomor telepon, atau kata sandi tidak sesuai.',
            ], 401);
        }

        if (!$user->is_active) {
            AuditLogger::recordLogin($user->id, $identifier, 'android', false, 'Akun nonaktif', $request);
            return response()->json([
                'success' => false,
                'message' => 'Akun Anda sedang dinonaktifkan.',
            ], 403);
        }

        $assignedRoles = $user->roleNames();
        $allowedRoles = [Role::ADMIN, Role::BENDAHARA, Role::PIMPINAN, Role::CATER];
        $validRoles = array_values(array_intersect($assignedRoles, $allowedRoles));

        if (empty($validRoles)) {
            AuditLogger::recordLogin($user->id, $identifier, 'android', false, 'Akun tidak memiliki peran internal', $request);
            return response()->json([
                'success' => false,
                'message' => 'Akun Anda belum memiliki peran pengurus yang valid. Hubungi Admin Tata Usaha.',
            ], 403);
        }

        $deviceName = $validated['device_name'] ?? 'android-kpspams';
        $token = $user->createToken($deviceName, $validRoles)->plainTextToken;

        AuditLogger::recordLogin($user->id, $identifier, 'android', true, 'Login Android multi-role berhasil (' . implode(',', $validRoles) . ')', $request);

        return response()->json([
            'success' => true,
            'message' => 'Login berhasil.',
            'data' => [
                'token' => $token,
                'token_type' => 'Bearer',
                'user' => $this->formatUserProfile($user),
            ],
        ]);
    }

    public function me(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user()->load([
            'role',
            'roles',
            'penugasanCater' => fn ($q) => $q->where('is_active', true)->with('jalur'),
        ]);

        return response()->json([
            'success' => true,
            'message' => 'Profil pengguna aktif.',
            'data' => $this->formatUserProfile($user, $this->resolveImpersonatorFromRequest($request)),
        ]);
    }

    public function stopImpersonate(Request $request): JsonResponse
    {
        /** @var User $currentUser */
        $currentUser = $request->user();
        $impersonator = $this->resolveImpersonatorFromRequest($request);
        if (! $impersonator) {
            return response()->json([
                'success' => false,
                'message' => 'Sesi saat ini bukan sesi login-as (impersonasi).',
            ], 422);
        }

        /** @var User|null $admin */
        $admin = User::with([
            'role',
            'roles',
            'penugasanCater' => fn ($q) => $q->where('is_active', true)->with('jalur'),
        ])->find($impersonator['id']);

        if (! $admin || ! $admin->is_active || ! $admin->hasRole(Role::ADMIN)) {
            return response()->json([
                'success' => false,
                'message' => 'Akun Admin asal tidak valid atau sudah dinonaktifkan.',
            ], 403);
        }

        $currentUser->currentAccessToken()?->delete();
        $validRoles = array_values(array_intersect($admin->roleNames(), [Role::ADMIN, Role::BENDAHARA, Role::PIMPINAN, Role::CATER]));
        $newToken = $admin->createToken('android-kpspams-restored', $validRoles)->plainTextToken;

        AuditLogger::log('admin_stop_impersonate', $admin->id, 'user', $currentUser->id, [
            'impersonated_user_id' => $currentUser->id,
            'impersonated_username' => $currentUser->username,
        ], $request);

        return response()->json([
            'success' => true,
            'message' => "Kembali ke akun asli {$admin->name}.",
            'data' => [
                'token' => $newToken,
                'token_type' => 'Bearer',
                'user' => $this->formatUserProfile($admin),
            ],
        ]);
    }

    public function logout(Request $request): JsonResponse
    {
        $request->user()->currentAccessToken()?->delete();

        return response()->json([
            'success' => true,
            'message' => 'Logout berhasil.',
        ]);
    }

    public function changePassword(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'current_password' => ['required', 'string'],
            'new_password' => ['required', 'string', 'min:8', 'confirmed'],
        ]);

        /** @var User $user */
        $user = $request->user();
        if (!Hash::check($validated['current_password'], $user->password)) {
            return response()->json([
                'success' => false,
                'message' => 'Kata sandi lama tidak sesuai.',
            ], 422);
        }

        $user->forceFill(['password' => Hash::make($validated['new_password'])])->save();
        AuditLogger::log('user_change_password', $user->id, 'user', $user->id, [
            'actor_roles' => $user->roleNames(),
        ], $request);

        return response()->json([
            'success' => true,
            'message' => 'Kata sandi berhasil diperbarui.',
        ]);
    }

    public function uploadAvatar(Request $request): JsonResponse
    {
        $request->validate([
            'avatar' => ['required', 'file', 'image', 'mimes:jpg,jpeg,png,webp', 'max:2048'],
        ]);

        /** @var User $user */
        $user = $request->user();
        $oldPath = $user->avatar_path;

        $file = $request->file('avatar');
        $ext = strtolower($file->getClientOriginalExtension() ?: 'jpg');
        $path = $file->storeAs('avatars', 'user_' . $user->id . '_' . time() . '.' . $ext, 'public');

        $user->forceFill(['avatar_path' => $path])->save();

        if ($oldPath && $oldPath !== $path && Storage::disk('public')->exists($oldPath)) {
            Storage::disk('public')->delete($oldPath);
        }

        $user->load(['role', 'roles', 'penugasanCater' => fn ($q) => $q->where('is_active', true)->with('jalur')]);

        AuditLogger::log('user_update_avatar', $user->id, 'user', $user->id, [
            'actor_roles' => $user->roleNames(),
        ], $request);

        return response()->json([
            'success' => true,
            'message' => 'Foto profil berhasil diperbarui.',
            'data' => $this->formatUserProfile($user),
        ]);
    }

    public function deleteAvatar(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        $oldPath = $user->avatar_path;

        $user->forceFill(['avatar_path' => null])->save();
        if ($oldPath && Storage::disk('public')->exists($oldPath)) {
            Storage::disk('public')->delete($oldPath);
        }

        $user->load(['role', 'roles', 'penugasanCater' => fn ($q) => $q->where('is_active', true)->with('jalur')]);

        return response()->json([
            'success' => true,
            'message' => 'Foto profil dihapus.',
            'data' => $this->formatUserProfile($user),
        ]);
    }

    /**
     * Ringkasan terpadu lintas peran untuk Unified Beranda (Varian F) pada aplikasi Android.
     */
    public function hubSummary(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user()->loadMissing(['role', 'roles']);
        $activePeriode = PeriodePencatatan::active();
        $selectedPeriode = (string) ($request->query('periode') ?: ($activePeriode?->periode ?? now()->format('Y-m')));
        $periodes = PeriodePencatatan::orderByDesc('periode')->get();

        $summary = [
            'periode' => $selectedPeriode,
            'periode_aktif' => $activePeriode?->periode ?? $selectedPeriode,
            'periodes' => $periodes->map(fn (PeriodePencatatan $p) => [
                'id' => $p->id,
                'periode' => $p->periode,
                'status' => $p->status,
                'is_open' => $p->isOpen(),
                'is_aktif' => (bool) $p->is_aktif,
            ])->values()->all(),
            'unread_notifications_count' => $user->unreadNotifications()->count(),
            'roles' => $user->roleNames(),
            'app_settings' => AppSetting::allFlags(),
            'signatories' => AppSetting::signatoryPayload(),
            'impersonated_by' => $this->resolveImpersonatorFromRequest($request),
            'pimpinan' => null,
            'bendahara' => null,
            'admin' => null,
        ];

        // Ringkasan Section Pimpinan
        if ($user->hasRole(Role::PIMPINAN)) {
            $tagihanPeriode = Tagihan::where('periode', $selectedPeriode);
            $totalTagihan = (int) (clone $tagihanPeriode)->sum('total_tagihan');
            $pembayaranPeriode = Pembayaran::whereHas('tagihan', fn ($q) => $q->where('periode', $selectedPeriode));
            $totalBayarCash = (int) (clone $pembayaranPeriode)->whereIn('kanal_bayar', ['tunai_cater', 'tunai_bendahara'])->sum('nominal_bayar');
            $totalBayarCashless = (int) (clone $pembayaranPeriode)->where('kanal_bayar', 'midtrans')->sum('nominal_bayar');
            $totalDiterima = $totalBayarCash + $totalBayarCashless;

            $summary['pimpinan'] = [
                'tarif_menunggu' => VersiTarif::where('status', 'menunggu_persetujuan')->count(),
                'koreksi_menunggu' => JejakKoreksi::where('status', 'menunggu')->count(),
                'total_tagihan' => $totalTagihan,
                'total_diterima' => $totalDiterima,
                'total_cash' => $totalBayarCash,
                'total_cashless' => $totalBayarCashless,
                'rasio_penagihan' => $totalTagihan > 0 ? round(($totalDiterima / $totalTagihan) * 100, 1) : 0.0,
                'pelanggan_aktif' => Pelanggan::where('status', 'aktif')->count(),
            ];
        }

        // Ringkasan Section Bendahara
        if ($user->hasRole(Role::BENDAHARA)) {
            $caters = User::withRole(Role::CATER)->where('is_active', true)->get();
            $totalBelumDisetor = 0;
            $caterBelumSetor = 0;
            foreach ($caters as $cater) {
                $ledger = $this->ledgerService->getCaterSummary($cater->id, $selectedPeriode);
                $sisa = (int) ($ledger['total_sisa_belum_disetor'] ?? 0);
                if ($sisa > 0) {
                    $totalBelumDisetor += $sisa;
                    $caterBelumSetor++;
                }
            }

            $tunggakanQuery = Tagihan::where('status', 'belum_bayar');
            $summary['bendahara'] = [
                'total_belum_disetor' => $totalBelumDisetor,
                'cater_belum_setor' => $caterBelumSetor,
                'total_tunggakan' => (int) (clone $tunggakanQuery)->sum('total_tagihan'),
                'pelanggan_menunggak' => (int) (clone $tunggakanQuery)->distinct('pelanggan_id')->count('pelanggan_id'),
                'cashless_pending' => TransaksiPaymentGateway::where('transaction_status', 'pending')->count(),
                'koreksi_bayar_menunggu' => JejakKoreksi::where('status', 'menunggu')
                    ->whereIn('entitas_tipe', ['pembayaran', 'setoran_cater'])
                    ->count(),
            ];
        }

        // Ringkasan Section Admin
        if ($user->hasRole(Role::ADMIN)) {
            $summary['admin'] = [
                'total_pelanggan' => Pelanggan::count(),
                'pelanggan_aktif' => Pelanggan::where('status', 'aktif')->count(),
                'total_jalur' => Jalur::count(),
                'total_users' => User::count(),
                'koreksi_meter_menunggu' => JejakKoreksi::where('status', 'menunggu')
                    ->where('entitas_tipe', 'pembacaan_meter')
                    ->count(),
                'tarif_menunggu' => VersiTarif::where('status', 'menunggu_persetujuan')->count(),
            ];
        }

        return response()->json([
            'success' => true,
            'message' => 'Ringkasan hub lintas peran.',
            'data' => $summary,
        ]);
    }

    public function notifications(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user()->loadMissing(['role', 'roles']);
        $limit = min(50, max(5, (int) $request->query('limit', 30)));
        $items = $user->notifications()->latest()->limit($limit)->get();

        return response()->json([
            'success' => true,
            'data' => [
                'unread_count' => $user->unreadNotifications()->count(),
                'items' => $items->map(function ($n) use ($user) {
                    $data = is_array($n->data) ? $n->data : [];
                    return [
                        'id' => $n->id,
                        'type' => class_basename($n->type),
                        'title' => (string) ($data['title'] ?? 'Notifikasi'),
                        'message' => (string) ($data['message'] ?? ''),
                        'category' => (string) ($data['category'] ?? ($data['type'] ?? 'umum')),
                        'target_route' => $this->resolveNotificationTargetRoute($user, class_basename($n->type), $data),
                        'read_at' => $n->read_at?->toIso8601String(),
                        'created_at' => $n->created_at?->toIso8601String(),
                        'data' => $data,
                    ];
                })->values()->all(),
            ],
        ]);
    }

    public function notificationMarkRead(Request $request, string $notificationId): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        $notification = $user->notifications()->where('id', $notificationId)->first();
        if (! $notification) {
            return response()->json([
                'success' => false,
                'message' => 'Notifikasi tidak ditemukan.',
            ], 404);
        }

        if ($notification->read_at === null) {
            $notification->markAsRead();
        }

        return response()->json([
            'success' => true,
            'message' => 'Notifikasi ditandai sudah dibaca.',
            'data' => [
                'id' => $notification->id,
                'read_at' => $notification->read_at?->toIso8601String(),
                'unread_count' => $user->unreadNotifications()->count(),
            ],
        ]);
    }

    public function notificationsReadAll(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user();
        $user->unreadNotifications->markAsRead();

        return response()->json([
            'success' => true,
            'message' => 'Semua notifikasi ditandai sudah dibaca.',
        ]);
    }

    private function resolveNotificationTargetRoute(User $user, string $classBase, array $data): ?string
    {
        $type = strtolower((string) ($data['type'] ?? $classBase));
        $actionUrl = trim((string) ($data['action_url'] ?? ''));

        if (str_contains($type, 'misread') || $classBase === 'CaterMisreadReportNotification') {
            if ($user->hasRole(Role::ADMIN)) {
                return '/admin/koreksi';
            }
            if ($user->hasRole(Role::PIMPINAN)) {
                return '/pimpinan/audit';
            }
        }

        if (str_contains($type, 'payment_error') || $classBase === 'CaterPaymentErrorNotification') {
            if ($user->hasRole(Role::BENDAHARA)) {
                return '/bendahara/setoran';
            }
            if ($user->hasRole(Role::PIMPINAN)) {
                return '/pimpinan/audit';
            }
        }

        if (str_contains($type, 'setoran_parsial') || $classBase === 'SetoranPartialAlertNotification') {
            if ($user->hasRole(Role::BENDAHARA) && ! empty($data['cater_id'])) {
                return '/bendahara/setoran/' . (int) $data['cater_id'];
            }
            if ($user->hasRole(Role::PIMPINAN)) {
                return '/pimpinan/dashboard';
            }
            if ($user->hasRole(Role::BENDAHARA)) {
                return '/bendahara/setoran';
            }
        }

        if (str_contains($type, 'putus_sementara') || str_contains($type, 'disconnect')) {
            if ($user->hasRole(Role::PIMPINAN)) {
                return '/pimpinan/audit';
            }
            if ($user->hasRole(Role::BENDAHARA)) {
                return '/bendahara/tunggakan';
            }
        }

        if (str_contains($type, 'tarif')) {
            if ($user->hasRole(Role::PIMPINAN)) {
                return '/pimpinan/tarif';
            }
            if ($user->hasRole(Role::ADMIN)) {
                return '/admin/tarif';
            }
        }

        if (! empty($data['pelanggan_id'])) {
            if ($user->hasRole(Role::ADMIN)) {
                return '/admin/pelanggan/' . (int) $data['pelanggan_id'];
            }
            if ($user->hasRole(Role::BENDAHARA)) {
                return '/bendahara/pelanggan/' . (int) $data['pelanggan_id'];
            }
        }

        if ($actionUrl !== '' && str_starts_with($actionUrl, '/')) {
            return $actionUrl;
        }

        return null;
    }

    public function quickSearch(Request $request): JsonResponse
    {
        /** @var User $user */
        $user = $request->user()->loadMissing(['role', 'roles']);
        $q = trim((string) $request->query('q', ''));
        if (mb_strlen($q) < 2) {
            return response()->json(['success' => true, 'data' => []]);
        }

        $query = Pelanggan::with(['jalur', 'golongan'])
            ->where(function ($w) use ($q) {
                $w->where('nomor_id_pelanggan', 'like', "%{$q}%")
                    ->orWhere('nama_lengkap', 'like', "%{$q}%")
                    ->orWhere('alamat', 'like', "%{$q}%")
                    ->orWhere('nomor_telepon', 'like', "%{$q}%");
            });

        // Jika HANYA Cater (tanpa Admin/Bendahara/Pimpinan), tetap isolasi jalur penugasan & hanya tampilkan pelanggan aktif
        if (!$user->hasRole(Role::ADMIN, Role::BENDAHARA, Role::PIMPINAN)) {
            $jalurIds = $user->activeJalurIds();
            $query->whereIn('jalur_id', $jalurIds ?: [-1])
                ->where('status', 'aktif');
        }

        $results = $query->orderBy('nomor_id_pelanggan')->limit(15)->get();

        return response()->json([
            'success' => true,
            'data' => $results->map(fn (Pelanggan $p) => [
                'id' => $p->id,
                'nomor_id_pelanggan' => $p->nomor_id_pelanggan,
                'nama_lengkap' => $p->nama_lengkap,
                'alamat' => $p->alamat,
                'status' => $p->status,
                'jalur_id' => $p->jalur_id,
                'kode_jalur' => $p->jalur?->kode_jalur ?? '',
                'nama_jalur' => $p->jalur?->nama_jalur ?? '',
                'golongan' => $p->golongan?->nama_golongan ?? '-',
            ])->values()->all(),
        ]);
    }

    private function resolveImpersonatorFromRequest(Request $request): ?array
    {
        $tokenName = (string) ($request->user()?->currentAccessToken()?->name ?? '');
        if (! str_starts_with($tokenName, 'impersonate:')) {
            return null;
        }
        $parts = explode(':', $tokenName);
        $adminId = (int) ($parts[1] ?? 0);
        if ($adminId <= 0) {
            return null;
        }
        $admin = User::find($adminId);
        if (! $admin) {
            return null;
        }

        return [
            'id' => $admin->id,
            'name' => $admin->name,
            'username' => $admin->username,
        ];
    }

    public static function buildUserProfilePayload(User $user, ?array $impersonatedBy = null): array
    {
        $roles = $user->roleNames();
        $roleLabels = $user->roleLabels();

        if ($user->hasRole(Role::ADMIN)) {
            $jalurPenugasan = Jalur::where('is_active', true)
                ->orderBy('kode_jalur')
                ->get(['id', 'kode_jalur', 'nama_jalur'])
                ->map(fn (Jalur $j) => [
                    'jalur_id' => $j->id,
                    'kode_jalur' => $j->kode_jalur,
                    'nama_jalur' => $j->nama_jalur,
                ])->values()->all();
        } else {
            $jalurPenugasan = $user->penugasanCater->map(fn ($p) => [
                'jalur_id' => $p->jalur_id,
                'kode_jalur' => $p->jalur?->kode_jalur,
                'nama_jalur' => $p->jalur?->nama_jalur,
            ])->values()->all();
        }

        return [
            'id' => $user->id,
            'name' => $user->name,
            'username' => $user->username,
            'email' => $user->email,
            'phone' => $user->phone,
            'role' => $roles[0] ?? $user->role?->name,
            'role_label' => $roleLabels[0] ?? $user->role?->label,
            'roles' => $roles,
            'role_labels' => $roleLabels,
            'is_multi_role' => count($roles) > 1,
            'avatar_url' => $user->avatarUrl(),
            'app_settings' => AppSetting::allFlags(),
            'signatories' => AppSetting::signatoryPayload(),
            'impersonated_by' => $impersonatedBy,
            'unread_notifications_count' => $user->unreadNotifications()->count(),
            'jalur_penugasan' => $jalurPenugasan,
        ];
    }

    private function formatUserProfile(User $user, ?array $impersonatedBy = null): array
    {
        return self::buildUserProfilePayload($user, $impersonatedBy);
    }
}
