@extends('pimpinan.layout')

@section('title', 'Dashboard Eksekutif Pimpinan')
@section('breadcrumb', 'Dashboard Eksekutif')
@section('page_heading', 'Dashboard Eksekutif')
@section('page_subtitle', 'Ringkasan kas masuk, kolektibilitas jalur, status setoran Cater, dan antrean persetujuan periode ' . $periode)

@section('page_cta')
    <a href="{{ route('pimpinan.laporan.index') }}" class="btn btn-kp-outline btn-sm">
        <i class="fa-solid fa-chart-column me-1"></i>Laporan Strategis
    </a>
    <a href="{{ route('pimpinan.tarif.index') }}" class="btn btn-kp-primary btn-sm">
        <i class="fa-regular fa-circle-check me-1"></i>Persetujuan Tarif
    </a>
@endsection

@section('content')
{{-- 4 Kartu KPI Eksekutif --}}
<div class="row g-3 mb-4">
    <div class="col-12 col-sm-6 col-xl-3">
        <div class="kp-kpi-card kp-card-clickable" data-href="{{ route('pimpinan.laporan.index') }}">
            <div class="d-flex align-items-center justify-content-between mb-2">
                <span class="kp-kpi-label">Kas Masuk ({{ $periode }})</span>
                <span class="kp-kpi-icon is-green"><i class="fa-solid fa-vault"></i></span>
            </div>
            <div class="kp-kpi-value font-mono-tabular">Rp {{ number_format($totalKasMasukBulan, 0, ',', '.') }}</div>
            <div class="kp-kpi-meta mt-1">
                Tunai Rp {{ number_format($kasSetoranCaterBulan + $kasBendaharaBulan, 0, ',', '.') }} &middot; Midtrans Rp {{ number_format($kasMidtransBulan, 0, ',', '.') }}
            </div>
        </div>
    </div>

    <div class="col-12 col-sm-6 col-xl-3">
        <div class="kp-kpi-card kp-card-clickable" data-href="{{ route('pimpinan.laporan.index') }}">
            <div class="d-flex align-items-center justify-content-between mb-2">
                <span class="kp-kpi-label">Rasio Kolektibilitas</span>
                <span class="kp-kpi-icon is-blue"><i class="fa-solid fa-percent"></i></span>
            </div>
            <div class="kp-kpi-value font-mono-tabular">{{ number_format($kolektibilitasPct, 1) }}%</div>
            <div class="kp-kpi-meta mt-1">
                Rp {{ number_format($totalTagihanTerbayarBulan, 0, ',', '.') }} / Rp {{ number_format($totalTagihanTerbitBulan, 0, ',', '.') }}
            </div>
        </div>
    </div>

    <div class="col-12 col-sm-6 col-xl-3">
        <div class="kp-kpi-card kp-card-clickable" data-href="{{ route('pimpinan.audit.index', ['tab' => 'setoran']) }}">
            <div class="d-flex align-items-center justify-content-between mb-2">
                <span class="kp-kpi-label">Kas di Tangan Cater</span>
                <span class="kp-kpi-icon is-amber"><i class="fa-solid fa-wallet"></i></span>
            </div>
            <div class="kp-kpi-value font-mono-tabular">Rp {{ number_format($totalKasDiCater, 0, ',', '.') }}</div>
            <div class="kp-kpi-meta mt-1">
                @if($catersMenunggakKas > 0)
                    <span class="text-danger fw-semibold">{{ $catersMenunggakKas }} cater memiliki sisa kas bulan lalu</span>
                @else
                    Belum disetor ke Bendahara (semua lancar)
                @endif
            </div>
        </div>
    </div>

    <div class="col-12 col-sm-6 col-xl-3">
        <div class="kp-kpi-card kp-card-clickable" data-href="{{ route('pimpinan.laporan.index') }}">
            <div class="d-flex align-items-center justify-content-between mb-2">
                <span class="kp-kpi-label">Total Tunggakan Warga</span>
                <span class="kp-kpi-icon is-red"><i class="fa-solid fa-triangle-exclamation"></i></span>
            </div>
            <div class="kp-kpi-value font-mono-tabular">Rp {{ number_format($totalTunggakan, 0, ',', '.') }}</div>
            <div class="kp-kpi-meta mt-1">{{ number_format($pelangganMenunggak) }} dari {{ number_format($totalPelangganAktif) }} pelanggan aktif</div>
        </div>
    </div>
</div>

{{-- 2 Grafik Chart.js (Tunai vs Digital 6 Bulan + Kolektibilitas per Jalur) --}}
<div class="row g-3 mb-4">
    <div class="col-12 col-lg-7">
        <div class="kp-card p-4 h-100">
            <div class="d-flex align-items-center justify-content-between flex-wrap gap-2 mb-3">
                <div>
                    <h2 class="h6 fw-bold mb-0">Tren Penerimaan: Tunai vs. Digital (Midtrans)</h2>
                    <div class="small" style="color: var(--kp-text-muted);">Perbandingan realisasi 6 periode terakhir</div>
                </div>
                <span class="kp-pill kp-pill-primary">6 Bulan</span>
            </div>
            <div style="height: 260px; position: relative;">
                <canvas id="trendChannelChart"></canvas>
            </div>
        </div>
    </div>

    <div class="col-12 col-lg-5">
        <div class="kp-card p-4 h-100">
            <div class="d-flex align-items-center justify-content-between flex-wrap gap-2 mb-3">
                <div>
                    <h2 class="h6 fw-bold mb-0">Kolektibilitas per Jalur ({{ $periode }})</h2>
                    <div class="small" style="color: var(--kp-text-muted);">Perbandingan tagihan terbit vs terbayar</div>
                </div>
                <span class="kp-pill kp-pill-success">{{ $totalPelangganAktif }} Aktif</span>
            </div>
            <div style="height: 260px; position: relative;">
                <canvas id="jalurCollectionChart"></canvas>
            </div>
        </div>
    </div>
</div>

{{-- Baris Bawah: Antrean Persetujuan & Pengawasan Status Setoran Cater --}}
<div class="row g-3">
    <div class="col-12 col-lg-6">
        <div class="kp-card p-4 h-100">
            <div class="d-flex align-items-center justify-content-between mb-3">
                <div>
                    <h2 class="h6 fw-bold mb-0">Antrean Persetujuan Pimpinan</h2>
                    <div class="small" style="color: var(--kp-text-muted);">Usulan versi tarif &amp; koreksi transaksi menunggu keputusan</div>
                </div>
                <a href="{{ route('pimpinan.audit.index') }}" class="btn btn-kp-outline btn-sm">Lihat Semua</a>
            </div>

            @if($pendingTarifs->isEmpty() && $pendingKoreksi->isEmpty())
                <div class="text-center py-4 small" style="color: var(--kp-text-muted);">
                    <i class="fa-regular fa-circle-check fa-2x text-success d-block mb-2"></i>
                    Seluruh usulan tarif &amp; permohonan koreksi sudah ditindaklanjuti.
                </div>
            @else
                @foreach($pendingTarifs as $t)
                    <div class="kp-sub-box kp-card-clickable mb-2 d-flex align-items-center justify-content-between gap-2" data-href="{{ route('pimpinan.tarif.index') }}">
                        <div>
                            <div class="d-flex align-items-center gap-2">
                                <span class="kp-pill kp-pill-primary">Usulan Tarif</span>
                                <strong class="small">{{ $t->golongan?->nama_golongan }} v{{ $t->nomor_versi }}</strong>
                            </div>
                            <div class="small mt-1" style="color: var(--kp-text-muted);">
                                Rp {{ number_format($t->tarif_per_m3, 0, ',', '.') }}/m³ &middot; Diajukan oleh {{ $t->pengaju?->name ?? 'Admin' }}
                            </div>
                        </div>
                        <span class="kp-pill kp-pill-warning">Menunggu</span>
                    </div>
                @endforeach

                @foreach($pendingKoreksi as $k)
                    @php
                        $tabTarget = $k->entitas_tipe === 'setoran_cater' ? 'setoran' : 'koreksi';
                        $labelTipe = match ($k->entitas_tipe) {
                            'setoran_cater' => 'Batal Setoran',
                            'pembayaran' => 'Batal Bayar',
                            default => 'Koreksi Meter',
                        };
                    @endphp
                    <div class="kp-sub-box kp-card-clickable mb-2 d-flex align-items-center justify-content-between gap-2" data-href="{{ route('pimpinan.audit.index', ['tab' => $tabTarget]) }}">
                        <div class="min-w-0">
                            <div class="d-flex align-items-center gap-2">
                                <span class="kp-pill kp-pill-danger">{{ $labelTipe }}</span>
                                <strong class="small text-truncate">{{ $k->pemohon?->name ?? 'Pengurus' }}</strong>
                            </div>
                            <div class="small mt-1 text-truncate" style="color: var(--kp-text-muted);">{{ $k->alasan_koreksi }}</div>
                        </div>
                        <span class="kp-pill kp-pill-warning flex-shrink-0">Tinjau</span>
                    </div>
                @endforeach
            @endif
        </div>
    </div>

    <div class="col-12 col-lg-6">
        <div class="kp-card p-4 h-100">
            <div class="d-flex align-items-center justify-content-between mb-3">
                <div>
                    <h2 class="h6 fw-bold mb-0">Pengawasan Kas Petugas Cater</h2>
                    <div class="small" style="color: var(--kp-text-muted);">Akumulasi uang tunai lapangan &amp; tunggakan setoran lintas bulan</div>
                </div>
                <span class="kp-pill kp-pill-neutral">Read-Only</span>
            </div>

            <div class="table-responsive">
                <table class="kp-table">
                    <thead>
                        <tr>
                            <th>Petugas Cater</th>
                            <th class="text-end">Sisa Bulan Ini</th>
                            <th class="text-end">Sisa Bulan Lalu</th>
                            <th class="text-end">Total Sisa</th>
                        </tr>
                    </thead>
                    <tbody>
                        @forelse($catersOverview as $row)
                            @php $s = $row['summary']; @endphp
                            <tr>
                                <td>
                                    <div class="fw-semibold">{{ $row['cater']->name }}</div>
                                    <div class="small" style="color: var(--kp-text-muted);">{{ implode(', ', $row['jalur_labels']) ?: 'Tanpa jalur aktif' }}</div>
                                </td>
                                <td class="text-end font-mono-tabular">Rp {{ number_format($s['sisa_periode_ini'], 0, ',', '.') }}</td>
                                <td class="text-end font-mono-tabular {{ $s['sisa_periode_sebelumnya'] > 0 ? 'text-danger fw-bold' : '' }}">
                                    Rp {{ number_format($s['sisa_periode_sebelumnya'], 0, ',', '.') }}
                                </td>
                                <td class="text-end font-mono-tabular fw-bold">
                                    Rp {{ number_format($s['total_sisa_belum_disetor'], 0, ',', '.') }}
                                </td>
                            </tr>
                        @empty
                            <tr>
                                <td colspan="4" class="text-center py-4 small" style="color: var(--kp-text-muted);">Belum ada petugas Cater aktif.</td>
                            </tr>
                        @endforelse
                    </tbody>
                </table>
            </div>
        </div>
    </div>
</div>
@endsection

@push('scripts')
<script src="https://cdn.jsdelivr.net/npm/chart.js@4.4.7/dist/chart.umd.min.js"></script>
<script>
(function () {
    if (typeof Chart === 'undefined') return;
    var trend = @json($chartTrend);
    var jalur = @json($chartJalur);
    var isDark = document.documentElement.getAttribute('data-bs-theme') === 'dark';
    var gridColor = isDark ? 'rgba(148,163,184,0.16)' : 'rgba(148,163,184,0.22)';
    var textColor = isDark ? '#cbd5e1' : '#475569';

    var ctx1 = document.getElementById('trendChannelChart');
    if (ctx1) {
        new Chart(ctx1, {
            type: 'bar',
            data: {
                labels: trend.labels,
                datasets: [
                    {
                        label: 'Tunai (Cater & Kantor)',
                        data: trend.tunai,
                        backgroundColor: '#2563eb',
                        borderRadius: 6,
                    },
                    {
                        label: 'Digital (Midtrans)',
                        data: trend.midtrans,
                        backgroundColor: '#10b981',
                        borderRadius: 6,
                    }
                ]
            },
            options: {
                responsive: true,
                maintainAspectRatio: false,
                plugins: { legend: { position: 'bottom', labels: { color: textColor } } },
                scales: {
                    x: { grid: { display: false }, ticks: { color: textColor } },
                    y: {
                        beginAtZero: true,
                        grid: { color: gridColor },
                        ticks: {
                            color: textColor,
                            callback: function (v) { return 'Rp ' + Number(v).toLocaleString('id-ID'); }
                        }
                    }
                }
            }
        });
    }

    var ctx2 = document.getElementById('jalurCollectionChart');
    if (ctx2) {
        new Chart(ctx2, {
            type: 'bar',
            data: {
                labels: jalur.labels,
                datasets: [
                    {
                        label: 'Tagihan Terbit',
                        data: jalur.tertagih,
                        backgroundColor: isDark ? 'rgba(148,163,184,0.35)' : '#cbd5e1',
                        borderRadius: 6,
                    },
                    {
                        label: 'Terbayar',
                        data: jalur.terbayar,
                        backgroundColor: '#10b981',
                        borderRadius: 6,
                    }
                ]
            },
            options: {
                responsive: true,
                maintainAspectRatio: false,
                plugins: { legend: { position: 'bottom', labels: { color: textColor } } },
                scales: {
                    x: { grid: { display: false }, ticks: { color: textColor } },
                    y: {
                        beginAtZero: true,
                        grid: { color: gridColor },
                        ticks: {
                            color: textColor,
                            callback: function (v) { return 'Rp ' + Number(v).toLocaleString('id-ID'); }
                        }
                    }
                }
            }
        });
    }
})();
</script>
@endpush
