@extends('bendahara.layout')

@section('title', 'Daftar Pelanggan & Pembayaran Bulanan')
@section('breadcrumb', 'Pelanggan')
@section('page_heading', 'Daftar Pelanggan & Pembayaran Bulanan')

@section('page_cta')
    <a href="{{ route('bendahara.tunggakan.index') }}" class="btn btn-kp-outline btn-sm">
        <i class="fa-solid fa-triangle-exclamation me-1"></i>Lihat Semua Tunggakan
    </a>
@endsection

@section('content')
@if(session('receipt_pdf_url'))
    <div class="kp-banner-info mb-3 d-flex justify-content-between align-items-center flex-wrap gap-2">
        <span><i class="fa-solid fa-file-pdf me-1"></i>Pembayaran tersimpan <strong>LUNAS &amp; MASUK KAS</strong>. Kuitansi PDF siap diunduh.</span>
        <a href="{{ session('receipt_pdf_url') }}" class="btn btn-kp-primary btn-sm">Unduh Bukti PDF</a>
    </div>
@endif

{{-- 4 KPI Ringkasan Status Pembayaran Bulanan Pelanggan --}}
<div class="row g-3 mb-4">
    <div class="col-6 col-xl-3">
        <div class="kp-kpi-card">
            <div class="d-flex align-items-center gap-2 mb-2">
                <span class="kp-kpi-icon is-blue"><i class="fa-solid fa-users"></i></span>
                <span class="kp-kpi-label">Pelanggan Aktif</span>
            </div>
            <div class="kp-kpi-value font-mono-tabular">{{ number_format($summary['pelanggan_aktif']) }}</div>
            <div class="kp-kpi-meta mt-1">Periode pantau: <strong class="font-mono-tabular">{{ $periode }}</strong></div>
        </div>
    </div>
    <div class="col-6 col-xl-3">
        <div class="kp-kpi-card">
            <div class="d-flex align-items-center gap-2 mb-2">
                <span class="kp-kpi-icon is-green"><i class="fa-regular fa-circle-check"></i></span>
                <span class="kp-kpi-label">Lunas ({{ $periode }})</span>
            </div>
            <div class="kp-kpi-value font-mono-tabular">{{ number_format($summary['lunas_periode']) }}</div>
            <div class="kp-kpi-meta mt-1">
                @if($summary['di_cater_periode'] > 0)
                    + {{ number_format($summary['di_cater_periode']) }} di kas Cater
                @else
                    Sudah masuk kas resmi
                @endif
            </div>
        </div>
    </div>
    <div class="col-6 col-xl-3">
        <div class="kp-kpi-card">
            <div class="d-flex align-items-center gap-2 mb-2">
                <span class="kp-kpi-icon is-red"><i class="fa-solid fa-hand-holding-dollar"></i></span>
                <span class="kp-kpi-label">Belum Bayar ({{ $periode }})</span>
            </div>
            <div class="kp-kpi-value font-mono-tabular">{{ number_format($summary['belum_bayar_count']) }}</div>
            <div class="kp-kpi-meta mt-1 font-mono-tabular">Rp {{ number_format($summary['belum_bayar_total'], 0, ',', '.') }}</div>
        </div>
    </div>
    <div class="col-6 col-xl-3">
        <div class="kp-kpi-card">
            <div class="d-flex align-items-center gap-2 mb-2">
                <span class="kp-kpi-icon is-amber"><i class="fa-regular fa-clock"></i></span>
                <span class="kp-kpi-label">Belum Tercatat</span>
            </div>
            <div class="kp-kpi-value font-mono-tabular">{{ number_format($summary['belum_catat']) }}</div>
            <div class="kp-kpi-meta mt-1">Menunggu pencatatan Cater</div>
        </div>
    </div>
</div>

{{-- Filter Bar Horizontal --}}
<div class="kp-card p-3 mb-3">
    <form method="GET" action="{{ route('bendahara.pelanggan.index') }}" class="d-flex flex-wrap align-items-center gap-2">
        <div class="flex-grow-1" style="min-width: 210px;">
            <input type="text" name="q" value="{{ $search }}" class="form-control kp-input" placeholder="Cari ID (010001), nama, alamat, atau no. meter...">
        </div>
        <select name="periode" class="form-select kp-select font-mono-tabular" style="width: auto; min-width: 130px;" onchange="this.form.submit()">
            @foreach($availablePeriods as $pr)
                <option value="{{ $pr }}" @selected($periode === $pr)>Periode {{ $pr }}</option>
            @endforeach
        </select>
        <select name="jalur_id" class="form-select kp-select" style="width: auto; min-width: 150px;" onchange="this.form.submit()">
            <option value="">Semua Jalur</option>
            @foreach($jalurs as $j)
                <option value="{{ $j->id }}" @selected($jalurId == $j->id)>{{ $j->nama_jalur }} (Jalur {{ $j->kode_jalur }})</option>
            @endforeach
        </select>
        <select name="status_bayar" class="form-select kp-select" style="width: auto; min-width: 170px;" onchange="this.form.submit()">
            <option value="">Semua Status Bayar</option>
            <option value="belum_bayar" @selected($statusBayar === 'belum_bayar')>Belum Bayar ({{ $periode }})</option>
            <option value="lunas" @selected($statusBayar === 'lunas')>Sudah Lunas ({{ $periode }})</option>
            <option value="di_cater" @selected($statusBayar === 'di_cater')>Tunai di Cater ({{ $periode }})</option>
            <option value="belum_catat" @selected($statusBayar === 'belum_catat')>Belum Tercatat ({{ $periode }})</option>
            <option value="ada_tunggakan" @selected($statusBayar === 'ada_tunggakan')>Punya Tunggakan (Semua Bulan)</option>
        </select>
        <select name="status" class="form-select kp-select" style="width: auto; min-width: 130px;" onchange="this.form.submit()">
            <option value="">Sambungan: Semua</option>
            <option value="aktif" @selected($status === 'aktif')>Aktif</option>
            <option value="nonaktif" @selected($status === 'nonaktif')>Nonaktif</option>
        </select>
        <div class="d-flex align-items-center gap-1.5 flex-wrap">
            <span class="small fw-semibold" style="color: var(--kp-text-muted);">Bergabung:</span>
            <input type="date" name="bergabung_dari" value="{{ $bergabungDari }}" class="form-control kp-input font-mono-tabular" style="width: auto;" title="Bergabung dari tanggal">
            <span class="small" style="color: var(--kp-text-muted);">s/d</span>
            <input type="date" name="bergabung_sampai" value="{{ $bergabungSampai }}" class="form-control kp-input font-mono-tabular" style="width: auto;" title="Bergabung sampai tanggal">
        </div>
        <button type="submit" class="btn btn-kp-outline">Filter</button>
        @if($search !== '' || $jalurId || $statusBayar !== '' || $status !== '' || $bergabungDari !== '' || $bergabungSampai !== '')
            <a href="{{ route('bendahara.pelanggan.index') }}" class="btn btn-kp-outline">Reset</a>
        @endif
    </form>
</div>

{{-- Tabel Daftar Pelanggan + Aksi Cepat Terima Pembayaran Bulanan --}}
<div class="kp-card overflow-hidden">
    <div class="px-4 py-3 border-bottom d-flex justify-content-between align-items-center flex-wrap gap-2" style="border-color: var(--kp-border) !important;">
        <div>
            <h2 class="h6 fw-bold mb-0">Daftar Pelanggan KP-SPAMS Tirta Tama</h2>
            <div class="small" style="color: var(--kp-text-muted);">
                <i class="fa-regular fa-hand-pointer me-1" style="color: var(--kp-primary);"></i>
                Klik baris pelanggan untuk melihat riwayat tagihan bulanan &amp; menerima pembayaran, atau klik <strong>Terima Tunai</strong> langsung di baris pelanggan.
            </div>
        </div>
        <span class="kp-pill kp-pill-primary font-mono-tabular">{{ number_format($pelanggan->total()) }} Pelanggan</span>
    </div>

    <div class="table-responsive">
        <table class="kp-table">
            <thead>
                <tr>
                    <th>Pelanggan</th>
                    <th>Jalur &amp; Golongan</th>
                    <th>Bergabung</th>
                    <th class="text-end">Tagihan {{ $periode }}</th>
                    <th class="text-end">Total Tunggakan</th>
                    <th>Status {{ $periode }}</th>
                    <th class="text-end">Aksi</th>
                </tr>
            </thead>
            <tbody>
                @forelse($pelanggan as $p)
                    @php
                        $periodBill = $p->tagihan->first();
                        $periodPay = $periodBill?->pembayaran?->first();
                        $unpaidCount = (int) ($p->unpaid_bills_count ?? 0);
                        $unpaidTotal = (int) ($p->unpaid_bills_total ?? 0);

                        $words = array_values(array_filter(array_map(
                            fn ($w) => preg_replace('/[^a-zA-Z]/', '', $w),
                            preg_split('/\s+/', trim($p->nama_lengkap)) ?: []
                        )));
                        $initials = count($words) >= 2
                            ? strtoupper(substr($words[0], 0, 1) . substr($words[1], 0, 1))
                            : strtoupper(substr($words[0] ?? 'P', 0, 2));

                        $payModalJson = ($periodBill && $periodBill->status === 'belum_bayar')
                            ? json_encode([
                                'id' => $periodBill->id,
                                'id_nama' => $p->nomor_id_pelanggan . ' • ' . $p->nama_lengkap . ' (' . ($p->jalur?->nama_jalur ?? 'Jalur ' . ($p->jalur?->kode_jalur ?? '-')) . ')',
                                'periode' => $periodBill->periode,
                                'rincian' => 'Pemakaian ' . $periodBill->pemakaian_m3 . ' m³ + Abodemen Rp ' . number_format($periodBill->biaya_abodemen, 0, ',', '.'),
                                'total' => (int) $periodBill->total_tagihan,
                                'pay_url' => route('bendahara.tunggakan.pay', $periodBill),
                            ])
                            : null;
                    @endphp
                    <tr class="kp-row-clickable" data-href="{{ route('bendahara.pelanggan.show', $p) }}">
                        <td>
                            <div class="d-flex align-items-center gap-2.5">
                                <div class="kp-avatar">{{ $initials }}</div>
                                <div>
                                    <div class="d-flex align-items-center gap-1.5 flex-wrap">
                                        <span class="font-mono-tabular fw-bold" style="color: var(--kp-primary);">{{ $p->nomor_id_pelanggan }}</span>
                                        <span class="fw-semibold">{{ $p->nama_lengkap }}</span>
                                        @if($p->status !== 'aktif')
                                            <span class="kp-pill kp-pill-neutral" style="font-size: 0.66rem;">Nonaktif</span>
                                        @endif
                                    </div>
                                    <div class="small" style="color: var(--kp-text-muted); font-size: 0.76rem;">{{ $p->alamat }}</div>
                                </div>
                            </div>
                        </td>
                        <td>
                            <div class="fw-semibold small">{{ $p->jalur?->nama_jalur ?? ('Jalur ' . ($p->jalur?->kode_jalur ?? '-')) }}</div>
                            <div class="small" style="color: var(--kp-text-muted); font-size: 0.75rem;">
                                Jalur {{ $p->jalur?->kode_jalur ?? '-' }} &middot; {{ $p->golongan?->nama_golongan ?? '-' }}
                            </div>
                        </td>
                        <td class="font-mono-tabular text-nowrap" style="color: var(--kp-text-secondary); font-size: 0.8rem;">
                            {{ ($p->tanggal_bergabung ?? $p->created_at)?->format('d M Y') ?? '-' }}
                        </td>
                        <td class="text-end font-mono-tabular">
                            @if($periodBill)
                                <div class="fw-bold">Rp {{ number_format($periodBill->total_tagihan, 0, ',', '.') }}</div>
                                <div class="small" style="color: var(--kp-text-muted); font-size: 0.74rem;">{{ number_format($periodBill->pemakaian_m3) }} m³</div>
                            @else
                                <span class="small" style="color: var(--kp-text-muted);">Belum tercatat</span>
                            @endif
                        </td>
                        <td class="text-end font-mono-tabular">
                            @if($unpaidCount > 0)
                                <div class="fw-bold text-danger">Rp {{ number_format($unpaidTotal, 0, ',', '.') }}</div>
                                <div class="small text-danger" style="font-size: 0.72rem;">{{ $unpaidCount }} bulan belum lunas</div>
                            @else
                                <span class="kp-pill kp-pill-success" style="font-size: 0.72rem;">Lancar</span>
                            @endif
                        </td>
                        <td>
                            @if(!$periodBill)
                                <span class="kp-pill kp-pill-neutral">Belum Tercatat</span>
                            @elseif($periodBill->status === 'lunas')
                                <span class="kp-pill kp-pill-success">
                                    Lunas
                                    @if($periodPay)
                                        ({{ $periodPay->kanal_bayar === 'midtrans' ? 'Midtrans' : ($periodPay->kanal_bayar === 'tunai_bendahara' ? 'Bendahara' : 'Cater') }})
                                    @endif
                                </span>
                                @if($periodPay?->tanggal_bayar)
                                    <div class="font-mono-tabular mt-0.5" style="font-size: 0.72rem; color: var(--kp-text-muted);">
                                        {{ $periodPay->tanggal_bayar->format('d M Y, H:i') }} WIB
                                    </div>
                                @endif
                            @elseif($periodBill->status === 'menunggu_verifikasi_setoran')
                                <span class="kp-pill kp-pill-warning">Tunai di Cater</span>
                                @if($periodPay?->tanggal_bayar)
                                    <div class="font-mono-tabular mt-0.5" style="font-size: 0.72rem; color: var(--kp-text-muted);">
                                        {{ $periodPay->tanggal_bayar->format('d M Y, H:i') }} WIB
                                    </div>
                                @endif
                            @else
                                <span class="kp-pill kp-pill-danger">Belum Bayar</span>
                            @endif
                        </td>
                        <td class="text-end text-nowrap" data-no-row-click>
                            @if($payModalJson)
                                <button type="button" class="btn btn-kp-primary btn-sm py-1 px-2.5" data-open-direct-pay="{{ $payModalJson }}">
                                    <i class="fa-solid fa-money-bill-wave me-1"></i>Terima Tunai
                                </button>
                            @elseif($unpaidCount > 0)
                                <a href="{{ route('bendahara.pelanggan.show', $p) }}" class="btn btn-kp-primary btn-sm py-1 px-2.5">
                                    Bayar ({{ $unpaidCount }})
                                </a>
                            @elseif($periodBill && in_array($periodBill->status, ['lunas', 'menunggu_verifikasi_setoran'], true))
                                <a href="{{ route('bendahara.tagihan.pdf', $periodBill) }}" class="btn btn-kp-outline btn-sm py-1 px-2.5">
                                    <i class="fa-regular fa-file-pdf me-1"></i>Bukti PDF
                                </a>
                            @else
                                <a href="{{ route('bendahara.pelanggan.show', $p) }}" class="btn btn-kp-outline btn-sm py-1 px-2.5">
                                    Detail
                                </a>
                            @endif
                        </td>
                    </tr>
                @empty
                    <tr>
                        <td colspan="7" class="text-center py-5" style="color: var(--kp-text-muted);">
                            Tidak ada pelanggan yang cocok dengan filter pencarian.
                        </td>
                    </tr>
                @endforelse
            </tbody>
        </table>
    </div>

    <div class="px-4 py-3 border-top d-flex justify-content-between align-items-center flex-wrap gap-2" style="border-color: var(--kp-border) !important;">
        <div class="small" style="color: var(--kp-text-muted);">
            Menampilkan {{ $pelanggan->firstItem() ?? 0 }}–{{ $pelanggan->lastItem() ?? 0 }} dari {{ number_format($pelanggan->total()) }} pelanggan
        </div>
        {{ $pelanggan->links('pagination::bootstrap-5') }}
    </div>
</div>

@include('bendahara.partials.direct-pay-modal')
@endsection
