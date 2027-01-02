<?php

namespace App\Http\Controllers\Api;

use App\Http\Controllers\Controller;
use App\Models\AppSetting;
use App\Models\AuditLog;
use App\Models\BiayaLain;
use App\Models\FotoMeter;
use App\Models\Golongan;
use App\Models\Jalur;
use App\Models\JejakKoreksi;
use App\Models\Pelanggan;
use App\Models\PembacaanMeter;
use App\Models\Pembayaran;
use App\Models\PenugasanCater;
use App\Models\PeriodePencatatan;
use App\Models\Role;
use App\Models\Tagihan;
use App\Models\TransaksiPaymentGateway;
use App\Models\User;
use App\Models\VersiTarif;
use App\Services\AuditLogger;
use App\Services\CustomerNumberService;
use App\Services\MidtransService;
use App\Services\QrisDynamicService;
use Barryvdh\DomPDF\Facade\Pdf;
use DomainException;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Response;
use Illuminate\Support\Facades\Artisan;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\File;
use Illuminate\Support\Facades\Hash;
use Illuminate\Support\Facades\Process;
use Illuminate\Support\Facades\Storage;
use Symfony\Component\HttpFoundation\BinaryFileResponse;

class AdminApiController extends Controller
{
    public function __construct(
        private readonly CustomerNumberService $customerNumberService,
        private readonly MidtransService $midtrans,
        private readonly QrisDynamicService $qrisService,
    ) {}

    // ── Pelanggan CRUD ──
    public function pelangganIndex(Request $request): JsonResponse
    {
        $search = trim((string) $request->query('q', ''));
        $jalurId = $request->query('jalur_id') ? (int) $request->query('jalur_id') : null;
        $status = trim((string) $request->query('status', ''));
        $joinedFrom = trim((string) $request->query('joined_from', ''));
        $joinedTo = trim((string) $request->query('joined_to', ''));

        $query = Pelanggan::with(['jalur', 'golongan'])
            ->withAvg('pembacaanMeter as avg_pemakaian_m3', 'pemakaian_m3');
        if ($search !== '') {
            $query->where(function ($q) use ($search) {
                $q->where('nomor_id_pelanggan', 'like', "%{$search}%")
                    ->orWhere('nama_lengkap', 'like', "%{$search}%")
                    ->orWhere('alamat', 'like', "%{$search}%")
                    ->orWhere('nomor_telepon', 'like', "%{$search}%");
            });
        }
        if ($jalurId) {
            $query->where('jalur_id', $jalurId);
        }
        if ($status !== '' && in_array($status, ['aktif', 'nonaktif', 'putus_sementara'], true)) {
            $query->where('status', $status);
        }
        if ($joinedFrom !== '') {
            $query->whereDate('tanggal_bergabung', '>=', $joinedFrom);
        }
        if ($joinedTo !== '') {
            $query->whereDate('tanggal_bergabung', '<=', $joinedTo);
        }

        $total = (clone $query)->count();
        $items = $query->orderBy('nomor_id_pelanggan')->limit(150)->get()->map(fn (Pelanggan $p) => [
            'id' => $p->id,
            'nomor_id_pelanggan' => $p->nomor_id_pelanggan,
            'nomor_meter' => $p->nomor_meter,
            'nama_lengkap' => $p->nama_lengkap,
            'alamat' => $p->alamat,
            'nomor_telepon' => $p->nomor_telepon,
            'stan_awal' => (int) $p->stan_awal,
            'status' => $p->status,
            'avg_pemakaian_m3' => round((float) ($p->avg_pemakaian_m3 ?? 0), 1),
            'tanggal_bergabung' => $p->tanggal_bergabung?->toDateString(),
            'jalur_id' => $p->jalur_id,
            'kode_jalur' => $p->jalur?->kode_jalur ?? '',
            'nama_jalur' => $p->jalur?->nama_jalur ?? '',
            'golongan_id' => $p->golongan_id,
            'nama_golongan' => $p->golongan?->nama_golongan ?? '-',
        ])->values()->all();

        return response()->json([
            'success' => true,
            'data' => [
                'total' => $total,
                'meter_unit_label' => AppSetting::billingConfigPayload()['meter_unit_label'],
                'items' => $items,
                'jalurs' => Jalur::orderBy('kode_jalur')->get(['id', 'kode_jalur', 'nama_jalur']),
                'golongans' => Golongan::orderBy('id')->get(['id', 'kode_golongan', 'nama_golongan']),
            ],
        ]);
    }

    public function pelangganExportPdf(Request $request): Response
    {
        @ini_set('memory_limit', '256M');
        $search = trim((string) $request->query('q', ''));
        $jalurId = $request->query('jalur_id') ? (int) $request->query('jalur_id') : null;
        $status = trim((string) $request->query('status', ''));

        $query = Pelanggan::with(['jalur', 'golongan']);
        if ($search !== '') {
            $query->where(function ($q) use ($search) {
                $q->where('nomor_id_pelanggan', 'like', "%{$search}%")
                    ->orWhere('nama_lengkap', 'like', "%{$search}%")
                    ->orWhere('alamat', 'like', "%{$search}%")
                    ->orWhere('nomor_telepon', 'like', "%{$search}%");
            });
        }
        $filterParts = [];
        if ($jalurId) {
            $query->where('jalur_id', $jalurId);
            $jalurObj = Jalur::find($jalurId);
            $filterParts[] = 'Jalur: ' . ($jalurObj?->nama_jalur ?? $jalurId);
        }
        if ($status !== '' && in_array($status, ['aktif', 'nonaktif', 'putus_sementara'], true)) {
            $query->where('status', $status);
            $filterParts[] = 'Status: ' . strtoupper($status);
        }
        if ($search !== '') {
            $filterParts[] = 'Kata kunci: ' . $search;
        }

        $items = $query->orderBy('nomor_id_pelanggan')->get();
        $filterSummary = empty($filterParts) ? 'Seluruh Jalur & Golongan' : implode(' • ', $filterParts);
        $generatedAt = now()->format('d M Y, H:i') . ' WIB';

        $pdf = Pdf::loadView('pdf.master-pelanggan', compact('items', 'filterSummary', 'generatedAt'))
            ->setPaper('a4', 'landscape');

        return $pdf->download('master-pelanggan-kpspams-' . now()->format('Ymd') . '.pdf');
    }

    public function nextCustomerNumber(Request $request): JsonResponse
    {
        $jalur = Jalur::findOrFail((int) $request->query('jalur_id'));
        $preview = $this->customerNumberService->previewNextForJalur($jalur);

        return response()->json([
            'success' => true,
            'data' => $preview,
        ]);
    }

    public function pelangganStore(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'jalur_id' => ['required', 'integer', 'exists:jalur,id'],
            'golongan_id' => ['required', 'integer', 'exists:golongan,id'],
            'nama_lengkap' => ['required', 'string', 'max:120'],
            'alamat' => ['required', 'string', 'max:255'],
            'nomor_telepon' => ['nullable', 'string', 'max:25'],
            'nomor_meter' => ['nullable', 'string', 'max:50'],
            'stan_awal' => ['required', 'integer', 'min:0'],
            'tanggal_bergabung' => ['nullable', 'date'],
        ]);

        $pelanggan = $this->customerNumberService->createCustomer($validated);

        /** @var User $actor */
        $actor = $request->user();
        AuditLogger::log('admin_create_pelanggan', $actor->id, 'pelanggan', $pelanggan->id, [
            'actor_roles' => $actor->roleNames(),
            'nomor_id_pelanggan' => $pelanggan->nomor_id_pelanggan,
            'nama_lengkap' => $pelanggan->nama_lengkap,
        ], $request);

        return response()->json([
            'success' => true,
            'message' => "Pelanggan {$pelanggan->nomor_id_pelanggan} ({$pelanggan->nama_lengkap}) berhasil ditambahkan.",
            'data' => [
                'id' => $pelanggan->id,
                'nomor_id_pelanggan' => $pelanggan->nomor_id_pelanggan,
            ],
        ], 201);
    }

    public function pelangganShow(Pelanggan $pelanggan): JsonResponse
    {
        $pelanggan->load(['jalur', 'golongan']);
        $tagihanList = Tagihan::with(['pembacaanMeter.fotoMeter', 'pembacaanMeter.cater:id,name', 'pembayaran.penerima'])
            ->where('pelanggan_id', $pelanggan->id)
            ->orderByDesc('periode')
            ->limit(24)
            ->get();

        $readingsList = PembacaanMeter::with(['cater:id,name', 'fotoMeter', 'tagihan'])
            ->where('pelanggan_id', $pelanggan->id)
            ->orderByDesc('periode')
            ->orderByDesc('id')
            ->limit(24)
            ->get();

        $paymentsList = Pembayaran::with(['tagihan.pembacaanMeter.fotoMeter', 'penerima:id,name'])
            ->whereHas('tagihan', fn ($q) => $q->where('pelanggan_id', $pelanggan->id))
            ->where('status_dana', '!=', 'dibatalkan')
            ->orderByDesc('tanggal_bayar')
            ->orderByDesc('id')
            ->limit(24)
            ->get();

        $avgUsage = (float) (PembacaanMeter::where('pelanggan_id', $pelanggan->id)->avg('pemakaian_m3') ?? 0);
        $unpaidBills = $tagihanList->where('status', 'belum_bayar')->values();

        return response()->json([
            'success' => true,
            'data' => [
                'pelanggan' => [
                    'id' => $pelanggan->id,
                    'nomor_id_pelanggan' => $pelanggan->nomor_id_pelanggan,
                    'nomor_meter' => $pelanggan->nomor_meter,
                    'nama_lengkap' => $pelanggan->nama_lengkap,
                    'alamat' => $pelanggan->alamat,
                    'nomor_telepon' => $pelanggan->nomor_telepon,
                    'stan_awal' => (int) $pelanggan->stan_awal,
                    'status' => $pelanggan->status,
                    'tanggal_bergabung' => $pelanggan->tanggal_bergabung?->toDateString(),
                    'jalur_id' => $pelanggan->jalur_id,
                    'nama_jalur' => $pelanggan->jalur?->nama_jalur ?? '-',
                    'golongan_id' => $pelanggan->golongan_id,
                    'nama_golongan' => $pelanggan->golongan?->nama_golongan ?? '-',
                    'has_history' => $readingsList->isNotEmpty() || $tagihanList->isNotEmpty(),
                    'can_manage_customer' => true,
                    'rata_rata_pemakaian_m3' => round($avgUsage, 1),
                    'jumlah_tunggakan' => $unpaidBills->count(),
                    'total_tunggakan' => (int) $unpaidBills->sum('total_tagihan'),
                ],
                'tunggakan' => $unpaidBills->map(fn (Tagihan $t) => [
                    'id' => $t->id,
                    'nomor_tagihan' => $t->nomor_tagihan,
                    'periode' => $t->periode,
                    'stan_lalu' => (int) ($t->pembacaanMeter?->stan_lalu ?? 0),
                    'stan_kini' => (int) ($t->pembacaanMeter?->stan_kini ?? 0),
                    'pemakaian_m3' => (int) $t->pemakaian_m3,
                    'biaya_abodemen' => (int) $t->biaya_abodemen,
                    'total_tagihan' => (int) $t->total_tagihan,
                    'tanggal_baca' => $t->pembacaanMeter?->tanggal_baca?->toIso8601String(),
                    'photo_url' => $t->pembacaanMeter?->fotoMeter?->mediaUrl(),
                ])->values()->all(),
                'usage_chart' => $tagihanList->reverse()->take(12)->map(fn (Tagihan $t) => [
                    'periode' => $t->periode,
                    'pemakaian_m3' => (int) $t->pemakaian_m3,
                    'total_tagihan' => (int) $t->total_tagihan,
                ])->values()->all(),
                'riwayat_cater' => $readingsList->map(fn (PembacaanMeter $r) => [
                    'id' => $r->id,
                    'periode' => $r->periode,
                    'tanggal_baca' => $r->tanggal_baca?->toIso8601String(),
                    'cater_name' => $r->cater?->name ?? '-',
                    'stan_lalu' => (int) $r->stan_lalu,
                    'stan_kini' => (int) $r->stan_kini,
                    'pemakaian_m3' => (int) $r->pemakaian_m3,
                    'tipe_pembacaan' => $r->tipe_pembacaan,
                    'status_validasi' => $r->status_validasi,
                    'total_tagihan' => (int) ($r->tagihan?->total_tagihan ?? 0),
                    'status_tagihan' => $r->tagihan?->status ?? '-',
                    'photo_url' => $r->fotoMeter?->mediaUrl(),
                ])->values()->all(),
                'riwayat_pembayaran' => $paymentsList->map(function (Pembayaran $pay) {
                    $t = $pay->tagihan;
                    $r = $t?->pembacaanMeter;
                    return [
                        'id' => $pay->id,
                        'tagihan_id' => $pay->tagihan_id,
                        'nomor_tagihan' => $t?->nomor_tagihan ?? '-',
                        'periode' => $t?->periode ?? '-',
                        'nomor_bukti' => $pay->nomor_bukti,
                        'kanal_bayar' => $pay->kanal_bayar,
                        'nominal_bayar' => (int) $pay->nominal_bayar,
                        'stan_lalu' => (int) ($r?->stan_lalu ?? 0),
                        'stan_kini' => (int) ($r?->stan_kini ?? 0),
                        'pemakaian_m3' => (int) ($t?->pemakaian_m3 ?? ($r?->pemakaian_m3 ?? 0)),
                        'biaya_pemakaian' => (int) ($t?->biaya_pemakaian ?? 0),
                        'biaya_abodemen' => (int) ($t?->biaya_abodemen ?? 0),
                        'total_tagihan' => (int) ($t?->total_tagihan ?? $pay->nominal_bayar),
                        'tanggal_baca' => $r?->tanggal_baca?->toIso8601String(),
                        'tanggal_bayar' => $pay->tanggal_bayar?->toIso8601String(),
                        'status_dana' => $pay->status_dana,
                        'penerima' => $pay->penerima?->name ?? 'Sistem',
                        'photo_url' => $r?->fotoMeter?->mediaUrl(),
                    ];
                })->values()->all(),
                'tagihan' => $tagihanList->map(function (Tagihan $t) {
                    $pay = $t->pembayaran->where('status_dana', '!=', 'dibatalkan')->first();
                    return [
                        'id' => $t->id,
                        'nomor_tagihan' => $t->nomor_tagihan,
                        'periode' => $t->periode,
                        'stan_lalu' => (int) ($t->pembacaanMeter?->stan_lalu ?? 0),
                        'stan_kini' => (int) ($t->pembacaanMeter?->stan_kini ?? 0),
                        'pemakaian_m3' => (int) $t->pemakaian_m3,
                        'total_tagihan' => (int) $t->total_tagihan,
                        'status' => $t->status,
                        'photo_url' => $t->pembacaanMeter?->fotoMeter?->mediaUrl(),
                        'pembayaran' => $pay ? [
                            'nomor_bukti' => $pay->nomor_bukti,
                            'kanal_bayar' => $pay->kanal_bayar,
                            'tanggal_bayar' => $pay->tanggal_bayar?->toIso8601String(),
                        ] : null,
                    ];
                })->values()->all(),
            ],
        ]);
    }

    public function pelangganUpdate(Request $request, Pelanggan $pelanggan): JsonResponse
    {
        $validated = $request->validate([
            'golongan_id' => ['required', 'integer', 'exists:golongan,id'],
            'nama_lengkap' => ['required', 'string', 'max:120'],
            'alamat' => ['required', 'string', 'max:255'],
            'nomor_telepon' => ['nullable', 'string', 'max:25'],
            'nomor_meter' => ['nullable', 'string', 'max:50'],
            'stan_awal' => ['required', 'integer', 'min:0'],
            'status' => ['required', 'in:aktif,nonaktif,putus_sementara'],
            'tanggal_bergabung' => ['nullable', 'date'],
        ]);

        $pelanggan->update($validated);
        /** @var User $actor */
        $actor = $request->user();
        AuditLogger::log('admin_update_pelanggan', $actor->id, 'pelanggan', $pelanggan->id, [
            'actor_roles' => $actor->roleNames(),
            'nomor_id_pelanggan' => $pelanggan->nomor_id_pelanggan,
        ], $request);

        return response()->json([
            'success' => true,
            'message' => "Data pelanggan {$pelanggan->nomor_id_pelanggan} berhasil diperbarui.",
        ]);
    }

    public function pelangganDestroy(Request $request, Pelanggan $pelanggan): JsonResponse
    {
        if ($pelanggan->tagihan()->exists() || $pelanggan->pembacaanMeter()->exists()) {
            return response()->json([
                'success' => false,
                'message' => 'Pelanggan sudah memiliki riwayat tagihan/meter. Ubah status menjadi Nonaktif alih-alih menghapus.',
            ], 422);
        }

        $nomor = $pelanggan->nomor_id_pelanggan;
        $id = $pelanggan->id;
        $pelanggan->delete();

        /** @var User $actor */
        $actor = $request->user();
        AuditLogger::log('admin_delete_pelanggan', $actor->id, 'pelanggan', $id, [
            'actor_roles' => $actor->roleNames(),
            'nomor_id_pelanggan' => $nomor,
        ], $request);

        return response()->json([
            'success' => true,
            'message' => "Pelanggan {$nomor} berhasil dihapus.",
        ]);
    }

    /**
     * POST /api/v1/pelanggan/{pelanggan}/status (Khusus Admin & Pimpinan)
     * Mengubah status sambungan pelanggan (aktif / putus_sementara / nonaktif) langsung dari menu tunggakan/detail.
     */
    public function pelangganUpdateStatus(Request $request, Pelanggan $pelanggan): JsonResponse
    {
        $validated = $request->validate([
            'status' => ['required', 'in:aktif,nonaktif,putus_sementara'],
            'alasan' => ['nullable', 'string', 'max:400'],
        ]);

        /** @var User $actor */
        $actor = $request->user();
        $oldStatus = $pelanggan->status;
        $newStatus = $validated['status'];
        $alasan = trim((string) ($validated['alasan'] ?? ''));

        DB::transaction(function () use ($pelanggan, $actor, $newStatus, $alasan): void {
            $pelanggan->update(['status' => $newStatus]);

            if ($newStatus === 'putus_sementara') {
                JejakKoreksi::where('entitas_tipe', 'putus_sementara')
                    ->where('entitas_id', $pelanggan->id)
                    ->where('status', 'menunggu')
                    ->update([
                        'penyetuju_id' => $actor->id,
                        'status' => 'disetujui',
                        'catatan_pimpinan' => $alasan !== '' ? $alasan : 'Status diubah menjadi Putus Sementara secara langsung.',
                        'disetujui_pada' => now(),
                    ]);
            }
        });

        AuditLogger::log('pelanggan_update_status', $actor->id, 'pelanggan', $pelanggan->id, [
            'actor_roles' => $actor->roleNames(),
            'nomor_id_pelanggan' => $pelanggan->nomor_id_pelanggan,
            'status_sebelum' => $oldStatus,
            'status_sesudah' => $newStatus,
            'alasan' => $alasan,
        ], $request);

        $label = match ($newStatus) {
            'putus_sementara' => 'Putus Sementara',
            'nonaktif' => 'Nonaktif',
            default => 'Aktif',
        };

        return response()->json([
            'success' => true,
            'message' => "Status pelanggan {$pelanggan->nomor_id_pelanggan} ({$pelanggan->nama_lengkap}) diubah menjadi {$label}.",
            'data' => [
                'id' => $pelanggan->id,
                'status' => $newStatus,
            ],
        ]);
    }

    public function tagihanBuktiPdf(Tagihan $tagihan): Response
    {
        $tagihan->load(['pelanggan.jalur', 'pelanggan.golongan', 'pembacaanMeter', 'pembayaran.penerima']);
        $pdf = Pdf::loadView('pdf.bukti-tagihan', compact('tagihan'))->setPaper('a5', 'portrait');
        return $pdf->download('bukti-' . $tagihan->nomor_tagihan . '.pdf');
    }

    // ── Jalur & Penugasan Cater (Mendukung Multi-Cater per Jalur) ──
    public function jalurIndex(): JsonResponse
    {
        $jalurs = Jalur::with(['activePenugasan.cater'])
            ->withCount('pelanggan')
            ->orderBy('kode_jalur')
            ->get()
            ->map(function (Jalur $j) {
                $assigned = $j->activePenugasan
                    ->filter(fn ($p) => $p->cater !== null)
                    ->values();
                $caterIds = $assigned->pluck('user_id')->map(fn ($id) => (int) $id)->values()->all();
                $caterNames = $assigned->map(fn ($p) => $p->cater->name)->values()->all();

                return [
                    'id' => $j->id,
                    'kode_jalur' => $j->kode_jalur,
                    'nama_jalur' => $j->nama_jalur,
                    'deskripsi' => $j->deskripsi,
                    'is_active' => (bool) $j->is_active,
                    'pelanggan_count' => (int) $j->pelanggan_count,
                    'cater_id' => $caterIds[0] ?? null,
                    'cater_name' => empty($caterNames) ? null : implode(', ', $caterNames),
                    'cater_ids' => $caterIds,
                    'cater_names' => $caterNames,
                ];
            })->values()->all();

        $caters = User::withRole(Role::CATER)
            ->where('is_active', true)
            ->orderBy('name')
            ->get(['id', 'name', 'username']);

        return response()->json([
            'success' => true,
            'data' => [
                'jalurs' => $jalurs,
                'caters' => $caters,
            ],
        ]);
    }

    public function jalurStore(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'kode_jalur' => ['required', 'digits:2', 'unique:jalur,kode_jalur'],
            'nama_jalur' => ['required', 'string', 'max:120'],
            'deskripsi' => ['nullable', 'string', 'max:255'],
        ]);

        $jalur = Jalur::create([
            'kode_jalur' => $validated['kode_jalur'],
            'nama_jalur' => $validated['nama_jalur'],
            'deskripsi' => $validated['deskripsi'] ?? null,
            'is_active' => true,
        ]);

        return response()->json([
            'success' => true,
            'message' => "Jalur {$jalur->kode_jalur} ({$jalur->nama_jalur}) berhasil ditambahkan.",
            'data' => ['id' => $jalur->id],
        ], 201);
    }

    public function jalurUpdate(Request $request, Jalur $jalur): JsonResponse
    {
        $validated = $request->validate([
            'nama_jalur' => ['required', 'string', 'max:120'],
            'deskripsi' => ['nullable', 'string', 'max:255'],
            'is_active' => ['required', 'boolean'],
        ]);

        $jalur->update($validated);
        return response()->json([
            'success' => true,
            'message' => "Jalur {$jalur->kode_jalur} berhasil diperbarui.",
        ]);
    }

    public function jalurDestroy(Jalur $jalur): JsonResponse
    {
        if ($jalur->pelanggan()->exists()) {
            return response()->json([
                'success' => false,
                'message' => 'Jalur masih memiliki pelanggan aktif dan tidak dapat dihapus.',
            ], 422);
        }

        PenugasanCater::where('jalur_id', $jalur->id)->delete();
        $jalur->delete();
        return response()->json(['success' => true, 'message' => 'Jalur berhasil dihapus.']);
    }

    public function jalurAssignCater(Request $request, Jalur $jalur): JsonResponse
    {
        $validated = $request->validate([
            'user_ids' => ['required_without:user_id', 'array'],
            'user_ids.*' => ['integer', 'distinct', 'exists:users,id'],
            'user_id' => ['nullable', 'integer', 'exists:users,id'],
        ]);

        $targetIds = array_key_exists('user_ids', $validated)
            ? array_values(array_unique(array_map('intval', $validated['user_ids'])))
            : [(int) $validated['user_id']];

        $caters = empty($targetIds)
            ? collect()
            : User::with(['role', 'roles'])->whereIn('id', $targetIds)->get();

        foreach ($caters as $cater) {
            if (! $cater->hasRole(Role::CATER)) {
                return response()->json([
                    'success' => false,
                    'message' => "Akun {$cater->name} tidak memiliki peran Cater.",
                ], 422);
            }
        }

        // Nonaktifkan penugasan lama yang tidak lagi dipilih
        PenugasanCater::where('jalur_id', $jalur->id)
            ->where('is_active', true)
            ->when(! empty($targetIds), fn ($q) => $q->whereNotIn('user_id', $targetIds))
            ->update(['is_active' => false, 'tanggal_selesai' => now()->toDateString()]);

        // Aktifkan atau tambahkan semua Cater terpilih (mendukung multi-Cater per jalur)
        foreach ($targetIds as $uid) {
            PenugasanCater::firstOrCreate(
                ['user_id' => $uid, 'jalur_id' => $jalur->id, 'is_active' => true],
                ['tanggal_mulai' => now()->toDateString()]
            );
        }

        /** @var User $actor */
        $actor = $request->user();
        AuditLogger::log('admin_assign_cater', $actor->id, 'jalur', $jalur->id, [
            'actor_roles' => $actor->roleNames(),
            'cater_ids' => $targetIds,
        ], $request);

        $names = $caters->pluck('name')->implode(', ');
        return response()->json([
            'success' => true,
            'message' => empty($targetIds)
                ? "Penugasan Cater pada Jalur {$jalur->kode_jalur} dikosongkan."
                : "Petugas {$names} ditugaskan ke Jalur {$jalur->kode_jalur}.",
        ]);
    }

    // ── Periode Pencatatan ──
    public function periodeIndex(Request $request): JsonResponse
    {
        PeriodePencatatan::syncAutoRolloverIfEnabled();

        $tahunFilter = trim((string) $request->query('tahun', ''));
        $allPeriodes = PeriodePencatatan::orderByDesc('periode')->get();
        $availableYears = $allPeriodes
            ->map(fn (PeriodePencatatan $p) => substr($p->periode, 0, 4))
            ->filter(fn ($y) => preg_match('/^\d{4}$/', $y) === 1)
            ->unique()
            ->values()
            ->all();

        $filtered = $tahunFilter !== ''
            ? $allPeriodes->filter(fn (PeriodePencatatan $p) => str_starts_with($p->periode, $tahunFilter . '-'))
            : $allPeriodes;

        $totalPelangganAktif = Pelanggan::where('status', 'aktif')->count();

        $readingAgg = DB::table('pembacaan_meter')
            ->selectRaw('periode, COUNT(DISTINCT pelanggan_id) as tercatat_count, COALESCE(SUM(pemakaian_m3), 0) as volume_m3')
            ->groupBy('periode')
            ->get()
            ->keyBy('periode');

        $billAgg = DB::table('tagihan')
            ->selectRaw("
                periode,
                COALESCE(SUM(total_tagihan), 0) as estimasi_pendapatan,
                COALESCE(SUM(CASE WHEN status IN ('lunas', 'menunggu_verifikasi_setoran') THEN total_tagihan ELSE 0 END), 0) as pendapatan_real,
                COALESCE(SUM(pemakaian_m3), 0) as bill_volume_m3
            ")
            ->groupBy('periode')
            ->get()
            ->keyBy('periode');

        $items = $filtered->map(function (PeriodePencatatan $p) use ($totalPelangganAktif, $readingAgg, $billAgg) {
            $rec = $readingAgg->get($p->periode);
            $bill = $billAgg->get($p->periode);

            return [
                'id' => $p->id,
                'periode' => $p->periode,
                'tanggal_mulai' => $p->tanggal_mulai?->toDateString(),
                'tanggal_selesai' => $p->tanggal_selesai?->toDateString(),
                'jatuh_tempo_hari' => (int) $p->jatuh_tempo_hari,
                'status' => $p->status,
                'is_open' => $p->isOpen(),
                'is_aktif' => (bool) $p->is_aktif,
                'catatan' => $p->catatan,
                'total_pelanggan' => $totalPelangganAktif,
                'tercatat_count' => (int) ($rec->tercatat_count ?? 0),
                'estimasi_pendapatan' => (int) ($bill->estimasi_pendapatan ?? 0),
                'pendapatan_real' => (int) ($bill->pendapatan_real ?? 0),
                'volume_air_m3' => (int) ($rec->volume_m3 ?? ($bill->bill_volume_m3 ?? 0)),
            ];
        })->values()->all();

        return response()->json([
            'success' => true,
            'data' => $items,
            'meta' => [
                'available_years' => $availableYears,
                'selected_year' => $tahunFilter !== '' ? $tahunFilter : null,
                'auto_period_rollover' => AppSetting::getBool(AppSetting::AUTO_PERIOD_ROLLOVER, true),
            ],
        ]);
    }

    public function periodeStore(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'periode' => ['required', 'regex:/^\d{4}-(0[1-9]|1[0-2])$/', 'unique:periode_pencatatan,periode'],
            'tanggal_mulai' => ['nullable', 'date'],
            'tanggal_selesai' => ['nullable', 'date'],
            'jatuh_tempo_hari' => ['nullable', 'integer', 'min:1', 'max:28'],
            'set_aktif' => ['nullable', 'boolean'],
            'catatan' => ['nullable', 'string', 'max:255'],
        ]);

        $setAktif = (bool) ($validated['set_aktif'] ?? true);
        if ($setAktif) {
            PeriodePencatatan::where('is_aktif', true)->update(['is_aktif' => false]);
        }

        $p = PeriodePencatatan::create([
            'periode' => $validated['periode'],
            'tanggal_mulai' => $validated['tanggal_mulai'] ?? ($validated['periode'] . '-01'),
            'tanggal_selesai' => $validated['tanggal_selesai'] ?? date('Y-m-t', strtotime($validated['periode'] . '-01')),
            'jatuh_tempo_hari' => (int) ($validated['jatuh_tempo_hari'] ?? 25),
            'status' => 'dibuka',
            'is_aktif' => $setAktif,
            'catatan' => $validated['catatan'] ?? null,
            'diatur_oleh' => $request->user()->id,
        ]);

        return response()->json([
            'success' => true,
            'message' => "Periode {$p->periode} berhasil dibuat.",
            'data' => ['id' => $p->id],
        ], 201);
    }

    public function periodeActivate(PeriodePencatatan $periode): JsonResponse
    {
        PeriodePencatatan::where('is_aktif', true)->update(['is_aktif' => false]);
        $periode->update(['is_aktif' => true]);

        return response()->json([
            'success' => true,
            'message' => "Periode {$periode->periode} ditetapkan sebagai periode aktif.",
        ]);
    }

    public function periodeToggleStatus(PeriodePencatatan $periode): JsonResponse
    {
        $next = $periode->status === 'dibuka' ? 'ditutup' : 'dibuka';
        $periode->update(['status' => $next]);

        return response()->json([
            'success' => true,
            'message' => "Status periode {$periode->periode} diubah menjadi {$next}.",
        ]);
    }

    public function periodeDestroy(PeriodePencatatan $periode): JsonResponse
    {
        if (PembacaanMeter::where('periode', $periode->periode)->exists() || Tagihan::where('periode', $periode->periode)->exists()) {
            return response()->json([
                'success' => false,
                'message' => 'Periode sudah memiliki data pencatatan/tagihan sehingga tidak dapat dihapus.',
            ], 422);
        }

        $code = $periode->periode;
        $periode->delete();
        return response()->json(['success' => true, 'message' => "Periode {$code} berhasil dihapus."]);
    }

    // ── Usulan Versi Tarif & Master Jenis Tarif (Golongan) ──
    public function tarifIndex(): JsonResponse
    {
        $tarifs = VersiTarif::with(['golongan', 'pengaju', 'penyetuju'])
            ->latest('id')
            ->get()
            ->map(fn (VersiTarif $t) => [
                'id' => $t->id,
                'golongan_id' => $t->golongan_id,
                'nama_golongan' => $t->golongan?->nama_golongan ?? '-',
                'nomor_versi' => (int) $t->nomor_versi,
                'tarif_per_m3' => (int) $t->tarif_per_m3,
                'biaya_abodemen' => (int) $t->biaya_abodemen,
                'berlaku_mulai' => $t->berlaku_mulai?->toDateString() ?? (string) $t->berlaku_mulai,
                'status' => $t->status,
                'diajukan_oleh' => $t->pengaju?->name ?? '-',
                'disetujui_oleh' => $t->penyetuju?->name,
                'catatan_persetujuan' => $t->catatan_persetujuan,
            ])->values()->all();

        $golongans = Golongan::with('activeTarif')
            ->withCount('pelanggan')
            ->orderBy('id')
            ->get()
            ->map(fn (Golongan $g) => [
                'id' => $g->id,
                'kode_golongan' => $g->kode_golongan,
                'nama_golongan' => $g->nama_golongan,
                'deskripsi' => $g->deskripsi,
                'pelanggan_count' => (int) $g->pelanggan_count,
                'active_tarif_per_m3' => (int) ($g->activeTarif?->tarif_per_m3 ?? 0),
                'active_biaya_abodemen' => BiayaLain::resolveAbodemen((int) $g->id, (int) ($g->activeTarif?->biaya_abodemen ?? 5000)),
            ])->values()->all();

        $biayaLain = BiayaLain::with(['golongan:id,kode_golongan,nama_golongan', 'golongans:id,kode_golongan,nama_golongan'])
            ->orderByRaw("CASE WHEN kategori = 'abodemen' THEN 0 WHEN kategori = 'admin_transfer' THEN 1 ELSE 2 END")
            ->orderBy('id')
            ->get()
            ->map(fn (BiayaLain $b) => $b->toApiPayload())
            ->values()->all();

        return response()->json([
            'success' => true,
            'data' => [
                'require_tarif_approval' => AppSetting::getBool(AppSetting::REQUIRE_TARIF_APPROVAL, false),
                'meter_unit' => AppSetting::billingConfigPayload()['meter_unit'],
                'meter_unit_label' => AppSetting::billingConfigPayload()['meter_unit_label'],
                'tarifs' => $tarifs,
                'golongans' => $golongans,
                'biaya_lain' => $biayaLain,
            ],
        ]);
    }

    public function biayaLainIndex(): JsonResponse
    {
        $items = BiayaLain::with(['golongan:id,kode_golongan,nama_golongan', 'golongans:id,kode_golongan,nama_golongan'])
            ->orderByRaw("CASE WHEN kategori = 'abodemen' THEN 0 WHEN kategori = 'admin_transfer' THEN 1 ELSE 2 END")
            ->orderBy('id')
            ->get()
            ->map(fn (BiayaLain $b) => $b->toApiPayload())
            ->values()->all();

        return response()->json([
            'success' => true,
            'data' => $items,
        ]);
    }

    public function biayaLainStore(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'kode' => ['required', 'string', 'max:40', 'unique:biaya_lain,kode'],
            'nama' => ['required', 'string', 'max:120'],
            'kategori' => ['required', 'in:abodemen,admin_transfer,lainnya'],
            'nominal' => ['required', 'integer', 'min:0'],
            'berlaku_untuk' => ['required', 'in:semua,cashless'],
            'golongan_id' => ['nullable', 'integer', 'exists:golongan,id'],
            'golongan_ids' => ['nullable', 'array'],
            'golongan_ids.*' => ['integer', 'distinct', 'exists:golongan,id'],
            'is_active' => ['sometimes', 'boolean'],
            'keterangan' => ['nullable', 'string', 'max:255'],
        ]);

        /** @var User $actor */
        $actor = $request->user();
        $golonganIds = array_key_exists('golongan_ids', $validated)
            ? array_values(array_unique(array_map('intval', $validated['golongan_ids'] ?? [])))
            : (! empty($validated['golongan_id']) ? [(int) $validated['golongan_id']] : []);

        $item = BiayaLain::create([
            'kode' => strtoupper(trim((string) preg_replace('/[^A-Za-z0-9_]/', '_', $validated['kode']))),
            'nama' => trim($validated['nama']),
            'kategori' => $validated['kategori'],
            'nominal' => (int) $validated['nominal'],
            'berlaku_untuk' => $validated['berlaku_untuk'],
            'golongan_id' => count($golonganIds) === 1 ? $golonganIds[0] : null,
            'is_active' => (bool) ($validated['is_active'] ?? true),
            'keterangan' => trim((string) ($validated['keterangan'] ?? '')) ?: null,
            'updated_by' => $actor->id,
        ]);
        $item->golongans()->sync($golonganIds);
        $item->load(['golongan:id,kode_golongan,nama_golongan', 'golongans:id,kode_golongan,nama_golongan']);

        AuditLogger::log('admin_create_biaya_lain', $actor->id, 'biaya_lain', $item->id, $item->toApiPayload(), $request);

        return response()->json([
            'success' => true,
            'message' => "Biaya {$item->nama} berhasil ditambahkan.",
            'data' => $item->toApiPayload(),
        ], 201);
    }

    public function biayaLainUpdate(Request $request, BiayaLain $biayaLain): JsonResponse
    {
        $validated = $request->validate([
            'nama' => ['sometimes', 'required', 'string', 'max:120'],
            'kategori' => ['sometimes', 'required', 'in:abodemen,admin_transfer,lainnya'],
            'nominal' => ['sometimes', 'required', 'integer', 'min:0'],
            'berlaku_untuk' => ['sometimes', 'required', 'in:semua,cashless'],
            'golongan_id' => ['sometimes', 'nullable', 'integer', 'exists:golongan,id'],
            'golongan_ids' => ['sometimes', 'nullable', 'array'],
            'golongan_ids.*' => ['integer', 'distinct', 'exists:golongan,id'],
            'is_active' => ['sometimes', 'boolean'],
            'keterangan' => ['sometimes', 'nullable', 'string', 'max:255'],
        ]);

        /** @var User $actor */
        $actor = $request->user();
        $updates = collect($validated)->except('golongan_ids')->all();
        if (array_key_exists('nama', $updates)) {
            $updates['nama'] = trim($updates['nama']);
        }
        if (array_key_exists('keterangan', $updates)) {
            $updates['keterangan'] = trim((string) ($updates['keterangan'] ?? '')) ?: null;
        }
        $hasMultiIds = array_key_exists('golongan_ids', $validated);
        $golonganIds = null;
        if ($hasMultiIds) {
            $golonganIds = array_values(array_unique(array_map('intval', $validated['golongan_ids'] ?? [])));
            $updates['golongan_id'] = count($golonganIds) === 1 ? $golonganIds[0] : null;
        } elseif (array_key_exists('golongan_id', $validated)) {
            $golonganIds = ! empty($validated['golongan_id']) ? [(int) $validated['golongan_id']] : [];
        }
        $updates['updated_by'] = $actor->id;

        $biayaLain->update($updates);
        if ($golonganIds !== null) {
            $biayaLain->golongans()->sync($golonganIds);
        }
        $biayaLain->load(['golongan:id,kode_golongan,nama_golongan', 'golongans:id,kode_golongan,nama_golongan']);

        AuditLogger::log('admin_update_biaya_lain', $actor->id, 'biaya_lain', $biayaLain->id, $biayaLain->toApiPayload(), $request);

        return response()->json([
            'success' => true,
            'message' => "Biaya {$biayaLain->nama} berhasil diperbarui.",
            'data' => $biayaLain->toApiPayload(),
        ]);
    }

    public function biayaLainDestroy(Request $request, BiayaLain $biayaLain): JsonResponse
    {
        $nama = $biayaLain->nama;
        $id = $biayaLain->id;
        $biayaLain->delete();

        AuditLogger::log('admin_delete_biaya_lain', $request->user()->id, 'biaya_lain', $id, [
            'nama' => $nama,
        ], $request);

        return response()->json([
            'success' => true,
            'message' => "Biaya {$nama} berhasil dihapus.",
        ]);
    }

    public function golonganStore(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'kode_golongan' => ['required', 'string', 'max:20', 'unique:golongan,kode_golongan'],
            'nama_golongan' => ['required', 'string', 'max:100'],
            'deskripsi' => ['nullable', 'string', 'max:255'],
            'tarif_per_m3' => ['required', 'integer', 'min:0'],
            'biaya_abodemen' => ['nullable', 'integer', 'min:0'],
        ]);

        /** @var User $actor */
        $actor = $request->user();
        $golongan = DB::transaction(function () use ($validated, $actor) {
            $g = Golongan::create([
                'kode_golongan' => strtoupper(trim($validated['kode_golongan'])),
                'nama_golongan' => trim($validated['nama_golongan']),
                'deskripsi' => trim((string) ($validated['deskripsi'] ?? '')) ?: null,
            ]);

            VersiTarif::create([
                'golongan_id' => $g->id,
                'nomor_versi' => 1,
                'tarif_per_m3' => (int) $validated['tarif_per_m3'],
                'biaya_abodemen' => (int) ($validated['biaya_abodemen'] ?? 5000),
                'biaya_admin' => 0,
                'denda_keterlambatan' => 0,
                'subsidi' => 0,
                'berlaku_mulai' => now()->toDateString(),
                'status' => 'aktif',
                'diajukan_oleh' => $actor->id,
                'disetujui_oleh' => $actor->id,
                'catatan_persetujuan' => 'Tarif awal saat penambahan jenis tarif baru.',
            ]);

            return $g;
        });

        AuditLogger::log('admin_create_golongan', $actor->id, 'golongan', $golongan->id, [
            'kode_golongan' => $golongan->kode_golongan,
            'nama_golongan' => $golongan->nama_golongan,
        ], $request);

        return response()->json([
            'success' => true,
            'message' => "Jenis tarif {$golongan->nama_golongan} ({$golongan->kode_golongan}) berhasil ditambahkan.",
            'data' => ['id' => $golongan->id],
        ], 201);
    }

    public function golonganUpdate(Request $request, Golongan $golongan): JsonResponse
    {
        $validated = $request->validate([
            'kode_golongan' => ['required', 'string', 'max:20', 'unique:golongan,kode_golongan,' . $golongan->id],
            'nama_golongan' => ['required', 'string', 'max:100'],
            'deskripsi' => ['nullable', 'string', 'max:255'],
        ]);

        $golongan->update([
            'kode_golongan' => strtoupper(trim($validated['kode_golongan'])),
            'nama_golongan' => trim($validated['nama_golongan']),
            'deskripsi' => trim((string) ($validated['deskripsi'] ?? '')) ?: null,
        ]);

        AuditLogger::log('admin_update_golongan', $request->user()->id, 'golongan', $golongan->id, [
            'kode_golongan' => $golongan->kode_golongan,
            'nama_golongan' => $golongan->nama_golongan,
        ], $request);

        return response()->json([
            'success' => true,
            'message' => "Jenis tarif {$golongan->nama_golongan} berhasil diperbarui.",
        ]);
    }

    public function golonganDestroy(Request $request, Golongan $golongan): JsonResponse
    {
        if ($golongan->pelanggan()->exists()) {
            return response()->json([
                'success' => false,
                'message' => 'Jenis tarif masih digunakan oleh pelanggan terdaftar sehingga tidak dapat dihapus.',
            ], 422);
        }

        $name = $golongan->nama_golongan;
        $id = $golongan->id;
        VersiTarif::where('golongan_id', $golongan->id)->delete();
        $golongan->delete();

        AuditLogger::log('admin_delete_golongan', $request->user()->id, 'golongan', $id, [
            'nama_golongan' => $name,
        ], $request);

        return response()->json([
            'success' => true,
            'message' => "Jenis tarif {$name} berhasil dihapus.",
        ]);
    }

    public function tarifPropose(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'golongan_id' => ['required', 'integer', 'exists:golongan,id'],
            'tarif_per_m3' => ['required', 'integer', 'min:500'],
            'biaya_abodemen' => ['nullable', 'integer', 'min:0'],
            'berlaku_mulai' => ['required', 'date'],
            'catatan_persetujuan' => ['nullable', 'string', 'max:300'],
        ]);

        $requireApproval = AppSetting::getBool(AppSetting::REQUIRE_TARIF_APPROVAL, false);
        $nextVersion = (int) VersiTarif::where('golongan_id', $validated['golongan_id'])->max('nomor_versi') + 1;

        if (! $requireApproval) {
            VersiTarif::where('golongan_id', $validated['golongan_id'])
                ->where('status', 'aktif')
                ->update(['status' => 'arsip']);
        }

        $tarif = VersiTarif::create([
            'golongan_id' => $validated['golongan_id'],
            'nomor_versi' => $nextVersion,
            'tarif_per_m3' => (int) $validated['tarif_per_m3'],
            'biaya_abodemen' => (int) ($validated['biaya_abodemen'] ?? 5000),
            'biaya_admin' => 0,
            'denda_keterlambatan' => 0,
            'subsidi' => 0,
            'berlaku_mulai' => $validated['berlaku_mulai'],
            'status' => $requireApproval ? 'menunggu_persetujuan' : 'aktif',
            'diajukan_oleh' => $request->user()->id,
            'disetujui_oleh' => $requireApproval ? null : $request->user()->id,
            'catatan_persetujuan' => $validated['catatan_persetujuan'] ?? ($requireApproval ? null : 'Ditetapkan langsung oleh Admin.'),
        ]);

        AuditLogger::log($requireApproval ? 'admin_propose_tarif' : 'admin_set_tarif_direct', $request->user()->id, 'versi_tarif', $tarif->id, [
            'golongan_id' => $tarif->golongan_id,
            'tarif_per_m3' => $tarif->tarif_per_m3,
            'biaya_abodemen' => $tarif->biaya_abodemen,
            'status' => $tarif->status,
        ], $request);

        return response()->json([
            'success' => true,
            'message' => $requireApproval
                ? "Usulan tarif v{$tarif->nomor_versi} berhasil diajukan ke Pimpinan."
                : "Tarif dasar v{$tarif->nomor_versi} langsung ditetapkan dan aktif berlaku.",
            'data' => ['id' => $tarif->id, 'status' => $tarif->status],
        ], 201);
    }

    public function tarifDestroy(VersiTarif $versiTarif): JsonResponse
    {
        if ($versiTarif->status !== 'menunggu_persetujuan') {
            return response()->json([
                'success' => false,
                'message' => 'Hanya usulan tarif berstatus menunggu persetujuan yang dapat dihapus.',
            ], 422);
        }

        $versiTarif->delete();
        return response()->json(['success' => true, 'message' => 'Usulan tarif berhasil dihapus.']);
    }

    // ── Manajemen Pengguna ──
    public function usersIndex(): JsonResponse
    {
        $users = User::with(['role', 'roles', 'penugasanCater' => fn ($q) => $q->where('is_active', true)->with('jalur')])
            ->orderBy('id')
            ->get()
            ->map(fn (User $u) => [
                'id' => $u->id,
                'name' => $u->name,
                'username' => $u->username,
                'email' => $u->email,
                'phone' => $u->phone,
                'is_active' => (bool) $u->is_active,
                'role_id' => $u->role_id,
                'role_ids' => $u->roles->isNotEmpty()
                    ? $u->roles->pluck('id')->map(fn ($id) => (int) $id)->values()->all()
                    : ($u->role_id ? [(int) $u->role_id] : []),
                'roles' => $u->roleNames(),
                'role_labels' => $u->roleLabels(),
                'is_multi_role' => $u->isMultiRole(),
                'avatar_url' => $u->avatarUrl(),
                'jalur_ids' => $u->penugasanCater->pluck('jalur_id')->map(fn ($id) => (int) $id)->values()->all(),
                'jalur_labels' => $u->penugasanCater->map(fn ($p) => $p->jalur?->nama_jalur)->filter()->values()->all(),
            ])->values()->all();

        $roles = Role::orderBy('id')->get(['id', 'name', 'label']);
        $jalurs = Jalur::where('is_active', true)->orderBy('kode_jalur')->get(['id', 'kode_jalur', 'nama_jalur']);

        return response()->json([
            'success' => true,
            'data' => [
                'users' => $users,
                'roles' => $roles,
                'jalurs' => $jalurs,
            ],
        ]);
    }

    public function usersStore(Request $request): JsonResponse
    {
        $normalizedPhone = User::normalizePhone($request->input('phone'));
        if ($normalizedPhone !== null) {
            $request->merge(['phone' => $normalizedPhone]);
        } else {
            $request->merge(['phone' => null]);
        }

        $validated = $request->validate([
            'name' => ['required', 'string', 'max:100'],
            'username' => ['required', 'alpha_dash', 'min:3', 'max:64', 'unique:users,username'],
            'email' => ['required', 'email', 'max:120', 'unique:users,email'],
            'phone' => ['nullable', 'string', 'min:9', 'max:25', 'unique:users,phone'],
            'role_ids' => ['required_without:role_id', 'array', 'min:1'],
            'role_ids.*' => ['integer', 'exists:roles,id'],
            'role_id' => ['nullable', 'integer', 'exists:roles,id'],
            'password' => ['required', 'string', 'min:8'],
            'jalur_id' => ['nullable', 'integer', 'exists:jalur,id'],
        ]);

        $roleIds = !empty($validated['role_ids'])
            ? array_values(array_unique(array_map('intval', $validated['role_ids'])))
            : [(int) $validated['role_id']];

        $user = User::create([
            'name' => $validated['name'],
            'username' => strtolower($validated['username']),
            'email' => strtolower($validated['email']),
            'phone' => $validated['phone'] ?? null,
            'role_id' => $roleIds[0],
            'password' => Hash::make($validated['password']),
            'is_active' => true,
        ]);
        $user->syncRoles($roleIds);

        if ($user->hasRole(Role::CATER) && !empty($validated['jalur_id'])) {
            PenugasanCater::firstOrCreate(
                ['user_id' => $user->id, 'jalur_id' => (int) $validated['jalur_id'], 'is_active' => true],
                ['tanggal_mulai' => now()->toDateString()]
            );
        }

        /** @var User $actor */
        $actor = $request->user();
        AuditLogger::log('admin_create_user', $actor->id, 'user', $user->id, [
            'actor_roles' => $actor->roleNames(),
            'username' => $user->username,
            'assigned_roles' => $user->roleNames(),
        ], $request);

        return response()->json([
            'success' => true,
            'message' => "Akun @{$user->username} berhasil dibuat dengan peran: " . implode(', ', $user->roleLabels()) . '.',
            'data' => ['id' => $user->id, 'roles' => $user->roleNames()],
        ], 201);
    }

    public function usersUpdate(Request $request, User $user): JsonResponse
    {
        if ($request->has('phone')) {
            $normalizedPhone = User::normalizePhone($request->input('phone'));
            $request->merge(['phone' => $normalizedPhone]);
        }

        $validated = $request->validate([
            'name' => ['required', 'string', 'max:100'],
            'username' => ['required', 'alpha_dash', 'min:3', 'max:64', 'unique:users,username,' . $user->id],
            'email' => ['required', 'email', 'max:120', 'unique:users,email,' . $user->id],
            'phone' => ['nullable', 'string', 'min:9', 'max:25', 'unique:users,phone,' . $user->id],
            'role_ids' => ['required_without:role_id', 'array', 'min:1'],
            'role_ids.*' => ['integer', 'exists:roles,id'],
            'role_id' => ['nullable', 'integer', 'exists:roles,id'],
            'password' => ['nullable', 'string', 'min:8'],
            'is_active' => ['required', 'boolean'],
        ]);

        $roleIds = !empty($validated['role_ids'])
            ? array_values(array_unique(array_map('intval', $validated['role_ids'])))
            : [(int) $validated['role_id']];

        /** @var User $actor */
        $actor = $request->user();
        if ($user->id === $actor->id) {
            $adminRoleId = Role::where('name', Role::ADMIN)->value('id');
            if ($adminRoleId && !in_array((int) $adminRoleId, $roleIds, true)) {
                return response()->json([
                    'success' => false,
                    'message' => 'Anda tidak dapat mencabut peran Admin dari akun Anda sendiri.',
                ], 422);
            }
            if (!$validated['is_active']) {
                return response()->json([
                    'success' => false,
                    'message' => 'Anda tidak dapat menonaktifkan akun Anda sendiri.',
                ], 422);
            }
        }

        $payload = [
            'name' => $validated['name'],
            'username' => strtolower($validated['username']),
            'email' => strtolower($validated['email']),
            'role_id' => $roleIds[0],
            'is_active' => (bool) $validated['is_active'],
        ];
        if (array_key_exists('phone', $validated)) {
            $payload['phone'] = $validated['phone'];
        }
        if (!empty($validated['password'])) {
            $payload['password'] = Hash::make($validated['password']);
        }

        $beforeRoles = $user->roleNames();
        $user->update($payload);
        $user->syncRoles($roleIds);

        AuditLogger::log('admin_update_user', $actor->id, 'user', $user->id, [
            'actor_roles' => $actor->roleNames(),
            'before_roles' => $beforeRoles,
            'after_roles' => $user->roleNames(),
            'password_reset' => !empty($validated['password']),
        ], $request);

        return response()->json([
            'success' => true,
            'message' => "Akun @{$user->username} diperbarui (" . implode(' + ', $user->roleLabels()) . ').',
            'data' => ['id' => $user->id, 'roles' => $user->roleNames()],
        ]);
    }

    public function usersImpersonate(Request $request, User $user): JsonResponse
    {
        /** @var User $admin */
        $admin = $request->user();
        if ($user->id === $admin->id) {
            return response()->json([
                'success' => false,
                'message' => 'Anda sudah masuk menggunakan akun ini.',
            ], 422);
        }
        if (! $user->is_active) {
            return response()->json([
                'success' => false,
                'message' => 'Tidak dapat masuk ke akun yang sedang nonaktif.',
            ], 422);
        }

        $user->load(['role', 'roles', 'penugasanCater' => fn ($q) => $q->where('is_active', true)->with('jalur')]);
        $validRoles = array_values(array_intersect($user->roleNames(), [Role::ADMIN, Role::BENDAHARA, Role::PIMPINAN, Role::CATER]));
        if (empty($validRoles)) {
            return response()->json([
                'success' => false,
                'message' => 'Akun target belum memiliki peran internal yang valid.',
            ], 422);
        }

        $tokenName = 'impersonate:' . $admin->id . ':' . $user->username;
        $token = $user->createToken($tokenName, $validRoles)->plainTextToken;
        $impersonator = [
            'id' => $admin->id,
            'name' => $admin->name,
            'username' => $admin->username,
        ];

        AuditLogger::log('admin_impersonate_user', $admin->id, 'user', $user->id, [
            'actor_roles' => $admin->roleNames(),
            'target_user_id' => $user->id,
            'target_username' => $user->username,
            'target_roles' => $validRoles,
        ], $request);

        return response()->json([
            'success' => true,
            'message' => "Anda sekarang masuk sebagai {$user->name} (@{$user->username}).",
            'data' => [
                'token' => $token,
                'token_type' => 'Bearer',
                'impersonated_by' => $impersonator,
                'user' => CaterAuthController::buildUserProfilePayload($user, $impersonator),
            ],
        ]);
    }

    public function usersToggleActive(Request $request, User $user): JsonResponse
    {
        if ($user->id === $request->user()->id) {
            return response()->json(['success' => false, 'message' => 'Tidak dapat menonaktifkan akun sendiri.'], 422);
        }
        $user->update(['is_active' => !$user->is_active]);
        return response()->json([
            'success' => true,
            'message' => "Status akun @{$user->username} diubah menjadi " . ($user->is_active ? 'Aktif' : 'Nonaktif') . '.',
        ]);
    }

    public function usersDestroy(Request $request, User $user): JsonResponse
    {
        if ($user->id === $request->user()->id) {
            return response()->json(['success' => false, 'message' => 'Tidak dapat menghapus akun sendiri.'], 422);
        }
        $hasHistory = PembacaanMeter::where('cater_id', $user->id)->exists()
            || JejakKoreksi::where('pemohon_id', $user->id)->orWhere('penyetuju_id', $user->id)->exists()
            || VersiTarif::where('diajukan_oleh', $user->id)->orWhere('disetujui_oleh', $user->id)->exists()
            || Pembayaran::where('diterima_oleh', $user->id)->exists();

        if ($hasHistory) {
            return response()->json([
                'success' => false,
                'message' => 'Akun sudah memiliki riwayat transaksi/audit. Nonaktifkan saja alih-alih menghapus.',
            ], 422);
        }

        $username = $user->username;
        $user->roles()->detach();
        $user->penugasanCater()->delete();
        $user->tokens()->delete();
        $user->delete();

        return response()->json(['success' => true, 'message' => "Akun @{$username} berhasil dihapus."]);
    }

    // ── Laporan Salah Catat (Verifikasi Admin -> Teruskan ke Pimpinan) ──
    public function koreksiIndex(): JsonResponse
    {
        $items = JejakKoreksi::with([
            'pemohon:id,name,username',
            'penyetuju:id,name,username',
            'pembacaanMeter.pelanggan.jalur',
            'pembacaanMeter.tagihan',
            'pembacaanMeter.fotoMeter',
        ])
            ->where('entitas_tipe', 'pembacaan_meter')
            ->latest('id')
            ->limit(50)
            ->get()
            ->map(fn (JejakKoreksi $k) => [
                'id' => $k->id,
                'status' => $k->status,
                'alasan_koreksi' => $k->alasan_koreksi,
                'pemohon_name' => $k->pemohon?->name ?? '-',
                'penyetuju_name' => $k->penyetuju?->name,
                'nilai_sebelum' => $k->nilai_sebelum,
                'nilai_sesudah' => $k->nilai_sesudah,
                'catatan_pimpinan' => $k->catatan_pimpinan,
                'created_at' => $k->created_at?->toIso8601String(),
                'reading' => $k->pembacaanMeter ? [
                    'id' => $k->pembacaanMeter->id,
                    'periode' => $k->pembacaanMeter->periode,
                    'stan_lalu' => (int) $k->pembacaanMeter->stan_lalu,
                    'stan_kini' => (int) $k->pembacaanMeter->stan_kini,
                    'pemakaian_m3' => (int) $k->pembacaanMeter->pemakaian_m3,
                    'nomor_id_pelanggan' => $k->pembacaanMeter->pelanggan?->nomor_id_pelanggan ?? '-',
                    'nama_pelanggan' => $k->pembacaanMeter->pelanggan?->nama_lengkap ?? '-',
                    'tagihan_status' => $k->pembacaanMeter->tagihan?->status ?? '-',
                    'total_tagihan' => (int) ($k->pembacaanMeter->tagihan?->total_tagihan ?? 0),
                    'photo_url' => $k->pembacaanMeter->fotoMeter?->mediaUrl(),
                ] : null,
            ])->values()->all();

        return response()->json(['success' => true, 'data' => $items]);
    }

    public function koreksiResolve(Request $request, JejakKoreksi $koreksi): JsonResponse
    {
        if ($koreksi->status !== 'menunggu') {
            return response()->json(['success' => false, 'message' => 'Laporan ini sudah diproses.'], 422);
        }

        $validated = $request->validate([
            'aksi' => ['required', 'in:koreksi,tolak'],
            'stan_kini_baru' => ['required_if:aksi,koreksi', 'nullable', 'integer', 'min:0'],
            'catatan_admin' => ['nullable', 'string', 'max:500'],
        ]);

        $reading = PembacaanMeter::with(['pelanggan', 'tagihan'])->findOrFail($koreksi->entitas_id);
        if ($validated['aksi'] === 'koreksi' && $reading->tagihan && $reading->tagihan->status !== 'belum_bayar') {
            return response()->json([
                'success' => false,
                'message' => 'Tagihan sudah berstatus ' . $reading->tagihan->status . '.',
            ], 422);
        }

        /** @var User $actor */
        $actor = $request->user();
        $nilaiSesudah = is_array($koreksi->nilai_sesudah) ? $koreksi->nilai_sesudah : [];
        $nilaiSesudah['rekomendasi_admin'] = $validated['aksi'];
        $nilaiSesudah['catatan_admin'] = trim((string) ($validated['catatan_admin'] ?? ''))
            ?: ($validated['aksi'] === 'koreksi'
                ? 'Diverifikasi Admin sesuai foto meter, diteruskan ke Pimpinan.'
                : 'Admin merekomendasikan penolakan.');
        $nilaiSesudah['diverifikasi_admin_oleh'] = $actor->name;
        $nilaiSesudah['diverifikasi_admin_pada'] = now()->toIso8601String();
        if ($validated['aksi'] === 'koreksi' && $validated['stan_kini_baru'] !== null) {
            $nilaiSesudah['stan_kini_rekomendasi_admin'] = (int) $validated['stan_kini_baru'];
        }
        $koreksi->update(['nilai_sesudah' => $nilaiSesudah]);

        AuditLogger::log('admin_forward_misread_to_pimpinan', $actor->id, 'jejak_koreksi', $koreksi->id, [
            'actor_roles' => $actor->roleNames(),
            'reading_id' => $reading->id,
            'rekomendasi_admin' => $validated['aksi'],
        ], $request);

        return response()->json([
            'success' => true,
            'message' => 'Verifikasi Admin disimpan & diteruskan ke Pimpinan untuk persetujuan final.',
        ]);
    }

    // ── Kesehatan Sistem & Backup VPS ──
    public function sistemIndex(): JsonResponse
    {
        $dbStart = microtime(true);
        $dbStatus = 'ok';
        try {
            DB::select('SELECT 1');
        } catch (\Throwable) {
            $dbStatus = 'error';
        }
        $dbLatencyMs = round((microtime(true) - $dbStart) * 1000, 1);

        $storageRoot = storage_path();
        $diskFree = @disk_free_space($storageRoot) ?: 0;
        $diskTotal = @disk_total_space($storageRoot) ?: 0;
        $diskUsedPct = $diskTotal > 0 ? round((($diskTotal - $diskFree) / $diskTotal) * 100, 1) : 0.0;

        $photoDir = storage_path('app/public/meter-photos');
        $photoBytes = 0;
        $photoFiles = 0;
        if (is_dir($photoDir)) {
            foreach (File::allFiles($photoDir) as $f) {
                $photoBytes += $f->getSize();
                $photoFiles++;
            }
        }

        return response()->json([
            'success' => true,
            'data' => [
                'stats' => [
                    'laravel_version' => app()->version(),
                    'php_version' => PHP_VERSION,
                    'os' => PHP_OS_FAMILY . ' (' . php_uname('m') . ')',
                    'environment' => app()->environment(),
                    'db_connection' => config('database.default'),
                    'db_status' => $dbStatus,
                    'db_latency_ms' => $dbLatencyMs,
                    'disk_free_gb' => round($diskFree / (1024 ** 3), 2),
                    'disk_total_gb' => round($diskTotal / (1024 ** 3), 2),
                    'disk_used_pct' => $diskUsedPct,
                    'photo_files' => $photoFiles,
                    'photo_mb' => round($photoBytes / (1024 * 1024), 2),
                    'midtrans_configured' => $this->midtrans->isConfigured(),
                    'midtrans_production' => $this->midtrans->isProduction(),
                    'counts' => [
                        'pelanggan' => Pelanggan::count(),
                        'pembacaan' => PembacaanMeter::count(),
                        'foto_meter' => FotoMeter::count(),
                        'tagihan' => Tagihan::count(),
                        'midtrans_tx' => TransaksiPaymentGateway::count(),
                        'audit_logs' => AuditLog::count(),
                    ],
                ],
                'backups' => $this->listBackups(),
            ],
        ]);
    }

    public function createBackup(Request $request): JsonResponse
    {
        $dir = $this->backupDir();
        $ts = now()->format('Ymd_His');
        $conn = config('database.default');

        try {
            if ($conn === 'mysql') {
                $dbName = (string) config('database.connections.mysql.database');
                $filename = "db_{$dbName}_{$ts}.sql.gz";
                $targetPath = $dir . DIRECTORY_SEPARATOR . $filename;
                $cmd = [
                    'mysqldump',
                    '--host=' . config('database.connections.mysql.host', '127.0.0.1'),
                    '--port=' . config('database.connections.mysql.port', '3306'),
                    '--user=' . config('database.connections.mysql.username'),
                    '--single-transaction', '--no-tablespaces', '--quick', $dbName,
                ];
                $res = Process::env(['MYSQL_PWD' => (string) config('database.connections.mysql.password', '')])->timeout(120)->run($cmd);
                if (!$res->successful() || $res->output() === '') {
                    return response()->json(['success' => false, 'message' => 'Backup MySQL gagal dijalankan di server.'], 500);
                }
                file_put_contents($targetPath, gzencode($res->output(), 9));
            } else {
                $filename = "snapshot_kpspams_{$ts}.json.gz";
                $targetPath = $dir . DIRECTORY_SEPARATOR . $filename;
                $snapshot = json_encode([
                    'generated_at' => now()->toIso8601String(),
                    'pelanggan_count' => Pelanggan::count(),
                    'tagihan_count' => Tagihan::count(),
                ], JSON_PRETTY_PRINT);
                file_put_contents($targetPath, gzencode((string) $snapshot, 9));
            }

            AuditLogger::log('admin_create_backup', $request->user()->id, 'system_backup', null, [
                'filename' => $filename,
                'driver' => $conn,
            ], $request);

            return response()->json([
                'success' => true,
                'message' => "Backup database {$filename} berhasil dibuat.",
                'data' => ['filename' => $filename],
            ]);
        } catch (\Throwable $e) {
            return response()->json(['success' => false, 'message' => 'Gagal membuat backup: ' . $e->getMessage()], 500);
        }
    }

    public function downloadBackup(string $filename): BinaryFileResponse
    {
        $clean = basename($filename);
        if ($clean !== $filename || !preg_match('/^[A-Za-z0-9._-]+\.(sql\.gz|sqlite\.gz|json\.gz|tar\.gz)$/', $clean)) {
            abort(404, 'File backup tidak valid.');
        }

        $localPath = $this->backupDir() . DIRECTORY_SEPARATOR . $clean;
        if (is_file($localPath)) {
            return response()->download($localPath, $clean);
        }
        $vpsPath = '/var/backups/cater-kpspams/' . $clean;
        if (is_file($vpsPath) && is_readable($vpsPath)) {
            return response()->download($vpsPath, $clean);
        }
        abort(404, 'Arsip backup tidak ditemukan.');
    }

    public function deleteBackup(Request $request, string $filename): JsonResponse
    {
        $clean = basename($filename);
        if ($clean !== $filename || !preg_match('/^[A-Za-z0-9._-]+\.(sql\.gz|sqlite\.gz|json\.gz|tar\.gz)$/', $clean)) {
            return response()->json(['success' => false, 'message' => 'Nama file tidak valid.'], 422);
        }
        $path = $this->backupDir() . DIRECTORY_SEPARATOR . $clean;
        if (!is_file($path)) {
            return response()->json(['success' => false, 'message' => 'Arsip backup tidak ditemukan di storage aplikasi.'], 404);
        }
        @unlink($path);
        return response()->json(['success' => true, 'message' => "Arsip {$clean} berhasil dihapus."]);
    }

    public function clearCache(Request $request): JsonResponse
    {
        Artisan::call('optimize:clear');
        AuditLogger::log('admin_clear_cache', $request->user()->id, 'system', null, [], $request);
        return response()->json(['success' => true, 'message' => 'Cache server Laravel berhasil dibersihkan.']);
    }

    // ── Konfigurasi Sistem Admin (Tarif Opsional, Auto Periode, Hak Read/Write Cater, Default TTD PDF, Payment Gateway QRIS) ──
    public function settingsIndex(): JsonResponse
    {
        return response()->json([
            'success' => true,
            'data' => array_merge(
                AppSetting::allFlags(),
                AppSetting::billingConfigPayload(),
                AppSetting::signatoryPayload(),
                [
                    'gateway' => AppSetting::gatewayConfigPayload(includeSecret: true),
                    'org_profile' => AppSetting::organizationProfilePayload(),
                ],
            ),
        ]);
    }

    public function orgProfileIndex(): JsonResponse
    {
        return response()->json([
            'success' => true,
            'data' => AppSetting::organizationProfilePayload(),
        ]);
    }

    public function orgProfileUpdate(Request $request): JsonResponse
    {
        $allowedPresets = array_column(AppSetting::presetOrgLogos(), 'id');
        $validated = $request->validate([
            'org_name' => ['required', 'string', 'max:120'],
            'org_address' => ['nullable', 'string', 'max:200'],
            'org_village' => ['nullable', 'string', 'max:120'],
            'org_village_id' => ['nullable', 'string', 'max:20'],
            'org_district' => ['nullable', 'string', 'max:120'],
            'org_district_id' => ['nullable', 'string', 'max:20'],
            'org_regency' => ['nullable', 'string', 'max:120'],
            'org_regency_id' => ['nullable', 'string', 'max:20'],
            'org_province' => ['nullable', 'string', 'max:120'],
            'org_province_id' => ['nullable', 'string', 'max:20'],
            'org_postal_code' => ['nullable', 'string', 'max:10'],
            'org_logo_mode' => ['nullable', 'in:preset,upload'],
            'org_logo_preset' => ['nullable', 'string', 'in:' . implode(',', $allowedPresets)],
        ]);

        /** @var User $actor */
        $actor = $request->user();
        foreach ([
            AppSetting::ORG_NAME => 'org_name',
            AppSetting::ORG_ADDRESS => 'org_address',
            AppSetting::ORG_VILLAGE => 'org_village',
            AppSetting::ORG_VILLAGE_ID => 'org_village_id',
            AppSetting::ORG_DISTRICT => 'org_district',
            AppSetting::ORG_DISTRICT_ID => 'org_district_id',
            AppSetting::ORG_REGENCY => 'org_regency',
            AppSetting::ORG_REGENCY_ID => 'org_regency_id',
            AppSetting::ORG_PROVINCE => 'org_province',
            AppSetting::ORG_PROVINCE_ID => 'org_province_id',
            AppSetting::ORG_POSTAL_CODE => 'org_postal_code',
            AppSetting::ORG_LOGO_MODE => 'org_logo_mode',
            AppSetting::ORG_LOGO_PRESET => 'org_logo_preset',
        ] as $settingKey => $field) {
            if (array_key_exists($field, $validated)) {
                AppSetting::setString($settingKey, $validated[$field] !== null ? (string) $validated[$field] : null, $actor->id);
            }
        }

        $payload = AppSetting::organizationProfilePayload();
        AuditLogger::log('admin_update_org_profile', $actor->id, 'system_settings', null, [
            'org_name' => $payload['org_name'],
            'org_village' => $payload['org_village'],
            'org_district' => $payload['org_district'],
            'org_regency' => $payload['org_regency'],
            'org_province' => $payload['org_province'],
            'org_logo_mode' => $payload['org_logo_mode'],
            'org_logo_preset' => $payload['org_logo_preset'],
        ], $request);

        return response()->json([
            'success' => true,
            'message' => 'Detail kelompok pengelola & kop surat berhasil disimpan.',
            'data' => $payload,
        ]);
    }

    public function uploadOrgLogo(Request $request): JsonResponse
    {
        $request->validate([
            'logo' => ['required', 'image', 'mimes:png,jpg,jpeg,webp', 'max:2048'],
        ]);

        /** @var User $actor */
        $actor = $request->user();
        $file = $request->file('logo');
        $raw = (string) file_get_contents($file->getRealPath());

        // Resize ringan maks 512px agar PDF & Excel hemat memori
        $ext = 'png';
        $saveBytes = $raw;
        if (function_exists('imagecreatefromstring')) {
            $src = @imagecreatefromstring($raw);
            if ($src !== false) {
                $sw = imagesx($src);
                $sh = imagesy($src);
                $maxSide = 512;
                $scale = min(1.0, $maxSide / max(1, $sw, $sh));
                $dw = max(1, (int) round($sw * $scale));
                $dh = max(1, (int) round($sh * $scale));
                $dst = imagecreatetruecolor($dw, $dh);
                imagealphablending($dst, false);
                imagesavealpha($dst, true);
                $transparent = imagecolorallocatealpha($dst, 255, 255, 255, 127);
                imagefilledrectangle($dst, 0, 0, $dw, $dh, $transparent);
                imagecopyresampled($dst, $src, 0, 0, 0, 0, $dw, $dh, $sw, $sh);
                ob_start();
                imagepng($dst, null, 6);
                $encoded = ob_get_clean();
                imagedestroy($dst);
                imagedestroy($src);
                if (is_string($encoded) && $encoded !== '') {
                    $saveBytes = $encoded;
                }
            }
        }

        $oldPath = AppSetting::getString(AppSetting::ORG_LOGO_PATH);
        $path = 'org-logo/kp_logo_' . time() . '.' . $ext;
        Storage::disk('public')->put($path, $saveBytes);
        if ($oldPath && $oldPath !== $path && Storage::disk('public')->exists($oldPath)) {
            Storage::disk('public')->delete($oldPath);
        }

        AppSetting::setString(AppSetting::ORG_LOGO_PATH, $path, $actor->id);
        AppSetting::setString(AppSetting::ORG_LOGO_MODE, 'upload', $actor->id);

        AuditLogger::log('admin_upload_org_logo', $actor->id, 'system_settings', null, ['path' => $path], $request);

        return response()->json([
            'success' => true,
            'message' => 'Logo kelompok pengelola berhasil diunggah.',
            'data' => AppSetting::organizationProfilePayload(),
        ]);
    }

    public function settingsUpdate(Request $request): JsonResponse
    {
        $validated = $request->validate([
            'require_tarif_approval' => ['sometimes', 'boolean'],
            'auto_period_rollover' => ['sometimes', 'boolean'],
            'cater_customer_write_enabled' => ['sometimes', 'boolean'],
            'payment_gateway_enabled' => ['sometimes', 'boolean'],
            'skip_setoran_approval' => ['sometimes', 'boolean'],
            'require_meter_photo' => ['sometimes', 'boolean'],
            'due_date_day' => ['sometimes', 'integer', 'min:1', 'max:31'],
            'due_date_month_offset' => ['sometimes', 'integer', 'in:0,1'],
            'meter_unit' => ['sometimes', 'in:m3,liter'],
            'qris_expiry_minutes' => ['sometimes', 'integer', 'min:5', 'max:180'],
            'android_listener_secret' => ['sometimes', 'nullable', 'string', 'min:4', 'max:128'],
            'ttd_pimpinan_user_id' => ['sometimes', 'nullable', 'integer', 'exists:users,id'],
            'ttd_bendahara_user_id' => ['sometimes', 'nullable', 'integer', 'exists:users,id'],
        ]);

        /** @var User $actor */
        $actor = $request->user();
        foreach ([
            AppSetting::REQUIRE_TARIF_APPROVAL,
            AppSetting::AUTO_PERIOD_ROLLOVER,
            AppSetting::CATER_CUSTOMER_WRITE_ENABLED,
            AppSetting::PAYMENT_GATEWAY_ENABLED,
            AppSetting::SKIP_SETORAN_APPROVAL,
            AppSetting::REQUIRE_METER_PHOTO,
        ] as $key) {
            if (array_key_exists($key, $validated)) {
                AppSetting::setBool($key, (bool) $validated[$key], $actor->id);
            }
        }
        foreach ([
            AppSetting::TTD_PIMPINAN_USER_ID,
            AppSetting::TTD_BENDAHARA_USER_ID,
            AppSetting::QRIS_EXPIRY_MINUTES,
            AppSetting::DUE_DATE_DAY,
        ] as $intKey) {
            if (array_key_exists($intKey, $validated)) {
                AppSetting::setInt($intKey, $validated[$intKey] !== null ? (int) $validated[$intKey] : null, $actor->id);
            }
        }
        if (array_key_exists('due_date_month_offset', $validated)) {
            AppSetting::setString(AppSetting::DUE_DATE_MONTH_OFFSET, (string) ((int) $validated['due_date_month_offset']), $actor->id);
        }
        if (array_key_exists('meter_unit', $validated)) {
            AppSetting::setString(AppSetting::METER_UNIT, (string) $validated['meter_unit'], $actor->id);
        }
        if (array_key_exists('android_listener_secret', $validated)) {
            $newSecret = trim((string) ($validated['android_listener_secret'] ?? ''));
            if ($newSecret !== '') {
                $oldSecret = AppSetting::getString(AppSetting::ANDROID_LISTENER_SECRET);
                AppSetting::setString(AppSetting::ANDROID_LISTENER_SECRET, $newSecret, $actor->id);
                if ($oldSecret !== $newSecret) {
                    AppSetting::clearListenerConnection($actor->id);
                }
            }
        }

        if (AppSetting::getBool(AppSetting::AUTO_PERIOD_ROLLOVER, true)) {
            PeriodePencatatan::syncAutoRolloverIfEnabled();
        }

        $payload = array_merge(
            AppSetting::allFlags(),
            AppSetting::billingConfigPayload(),
            AppSetting::signatoryPayload(),
            ['gateway' => AppSetting::gatewayConfigPayload(includeSecret: true)],
        );
        AuditLogger::log('admin_update_system_settings', $actor->id, 'system_settings', null, array_merge(AppSetting::allFlags(), AppSetting::billingConfigPayload()), $request);

        return response()->json([
            'success' => true,
            'message' => 'Konfigurasi sistem berhasil disimpan.',
            'data' => $payload,
        ]);
    }

    /**
     * POST /api/v1/admin/settings/qris-image
     * Admin cukup mengunggah gambar QRIS statis -> server otomatis decode payload EMVCo,
     * ekstrak nama & kota merchant, dan menyiapkan secret Android Listener.
     */
    public function uploadQrisImage(Request $request): JsonResponse
    {
        $request->validate([
            'qris_image' => ['required', 'file', 'image', 'mimes:png,jpg,jpeg,webp', 'max:4096'],
        ]);

        /** @var User $actor */
        $actor = $request->user();
        $file = $request->file('qris_image');
        $ext = strtolower($file->getClientOriginalExtension() ?: 'png');
        $filename = 'qris_static_' . time() . '.' . $ext;
        $storedRel = $file->storeAs('qris', $filename, 'public');
        $fullPath = Storage::disk('public')->path($storedRel);

        try {
            $decoded = $this->qrisService->decodeFromImage($fullPath);
        } catch (DomainException $e) {
            Storage::disk('public')->delete($storedRel);
            return response()->json([
                'success' => false,
                'message' => $e->getMessage(),
            ], 422);
        } catch (\Throwable $e) {
            Storage::disk('public')->delete($storedRel);
            report($e);
            return response()->json([
                'success' => false,
                'message' => 'Gagal memproses gambar QRIS. Pastikan format PNG/JPG/WebP jelas dan berukuran di bawah 4 MB.',
            ], 422);
        }

        $oldPath = AppSetting::getString(AppSetting::QRIS_IMAGE_PATH);
        if ($oldPath && $oldPath !== $storedRel && Storage::disk('public')->exists($oldPath)) {
            Storage::disk('public')->delete($oldPath);
        }

        AppSetting::setString(AppSetting::QRIS_STATIC_PAYLOAD, $decoded['raw_payload'], $actor->id);
        AppSetting::setString(AppSetting::QRIS_MERCHANT_NAME, $decoded['merchant_name'], $actor->id);
        AppSetting::setString(AppSetting::QRIS_MERCHANT_CITY, $decoded['merchant_city'], $actor->id);
        AppSetting::setString(AppSetting::QRIS_IMAGE_PATH, $storedRel, $actor->id);
        AppSetting::ensureListenerSecret($actor->id);

        $gateway = AppSetting::gatewayConfigPayload(includeSecret: true);

        AuditLogger::log('admin_upload_qris_static_image', $actor->id, 'system_settings', null, [
            'merchant_name' => $decoded['merchant_name'],
            'merchant_city' => $decoded['merchant_city'],
            'image_path' => $storedRel,
        ], $request);

        return response()->json([
            'success' => true,
            'message' => "QRIS statis berhasil diekstrak ({$decoded['merchant_name']} - {$decoded['merchant_city']}).",
            'data' => [
                'gateway' => $gateway,
            ],
        ]);
    }

    /**
     * POST /api/v1/admin/settings/listener-secret/regenerate
     */
    public function regenerateListenerSecret(Request $request): JsonResponse
    {
        /** @var User $actor */
        $actor = $request->user();
        $secret = 'tt_' . bin2hex(random_bytes(24));
        AppSetting::setString(AppSetting::ANDROID_LISTENER_SECRET, $secret, $actor->id);
        AppSetting::clearListenerConnection($actor->id);

        AuditLogger::log('admin_regenerate_listener_secret', $actor->id, 'system_settings', null, [], $request);

        return response()->json([
            'success' => true,
            'message' => 'Secret Android Notification Listener berhasil diperbarui.',
            'data' => [
                'gateway' => AppSetting::gatewayConfigPayload(includeSecret: true),
            ],
        ]);
    }

    private function backupDir(): string
    {
        $dir = storage_path('app/backups');
        if (!is_dir($dir)) {
            @mkdir($dir, 0775, true);
        }
        return $dir;
    }

    private function listBackups(): array
    {
        $dirs = [
            ['path' => $this->backupDir(), 'source' => 'Aplikasi', 'deletable' => true],
            ['path' => '/var/backups/cater-kpspams', 'source' => 'VPS Timer', 'deletable' => false],
        ];
        $items = [];
        foreach ($dirs as $d) {
            if (!is_dir($d['path']) || !is_readable($d['path'])) {
                continue;
            }
            foreach (File::files($d['path']) as $file) {
                $name = $file->getFilename();
                if (!preg_match('/\.(sql\.gz|sqlite\.gz|json\.gz|tar\.gz)$/', $name)) {
                    continue;
                }
                $items[] = [
                    'name' => $name,
                    'size_kb' => round($file->getSize() / 1024, 1),
                    'modified_at' => date('d M Y, H:i', $file->getMTime()),
                    'mtime' => $file->getMTime(),
                    'source' => $d['source'],
                    'deletable' => $d['deletable'],
                ];
            }
        }
        usort($items, fn ($a, $b) => $b['mtime'] <=> $a['mtime']);
        return $items;
    }
}
