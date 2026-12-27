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

{{-- 3 Grafik Analitik Tambahan: Volume Air Desa, Proporsi Kanal, & Umur Tunggakan --}}
<div class="row g-3 mb-4">
    <div class="col-12 col-xl-5">
        <div class="kp-card p-4 h-100">
            <div class="d-flex align-items-center justify-content-between flex-wrap gap-2 mb-3">
                <div>
                    <h2 class="h6 fw-bold mb-0">Tren Total Pemakaian Air (m³)</h2>
                    <div class="small" style="color: var(--kp-text-muted);">Distribusi air bersih desa 6 periode terakhir</div>
                </div>
                <span class="kp-pill kp-pill-primary font-mono-tabular">
                    {{ number_format(array_sum($chartVolume['volume_m3']), 0, ',', '.') }} m³
                </span>
            </div>
            <div style="height: 240px; position: relative;">
                <canvas id="waterVolumeChart"></canvas>
            </div>
        </div>
    </div>

    <div class="col-12 col-md-6 col-xl-3">
        <div class="kp-card p-4 h-100">
            <div class="d-flex align-items-center justify-content-between flex-wrap gap-2 mb-3">
                <div>
                    <h2 class="h6 fw-bold mb-0">Proporsi Kanal Bayar</h2>
                    <div class="small" style="color: var(--kp-text-muted);">Komposisi tagihan {{ $periode }}</div>
                </div>
            </div>
            @if(array_sum($chartChannelMix['values']) > 0)
                <div style="height: 240px; position: relative;">
                    <canvas id="channelMixChart"></canvas>
                </div>
            @else
                <div class="d-flex flex-column align-items-center justify-content-center text-center small" style="height: 240px; color: var(--kp-text-muted);">
                    <i class="fa-solid fa-chart-pie fa-2x mb-2 opacity-50"></i>
                    Belum ada tagihan terbit pada periode {{ $periode }}.
                </div>
            @endif
        </div>
    </div>

    <div class="col-12 col-md-6 col-xl-4">
        <div class="kp-card p-4 h-100">
            <div class="d-flex align-items-center justify-content-between flex-wrap gap-2 mb-3">
                <div>
                    <h2 class="h6 fw-bold mb-0">Distribusi Umur Tunggakan</h2>
                    <div class="small" style="color: var(--kp-text-muted);">Jumlah pelanggan berdasarkan lama menunggak</div>
                </div>
                <span class="kp-pill {{ $pelangganMenunggak > 0 ? 'kp-pill-danger' : 'kp-pill-success' }} font-mono-tabular">
                    {{ number_format($pelangganMenunggak) }} Pelanggan
                </span>
            </div>
            <div style="height: 240px; position: relative;">
                <canvas id="arrearsAgingChart"></canvas>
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
    var volume = @json($chartVolume);
    var channelMix = @json($chartChannelMix);
    var aging = @json($chartArrearsAging);
    var instances = [];

    function destroyAll() {
        while (instances.length) {
            try { instances.pop().destroy(); } catch (_) {}
        }
    }

    function renderAllCharts() {
        destroyAll();
        var isDark = document.documentElement.getAttribute('data-bs-theme') === 'dark';
        var gridColor = isDark ? 'rgba(148,163,184,0.16)' : 'rgba(148,163,184,0.22)';
        var textColor = isDark ? '#cbd5e1' : '#475569';
        var pointBg = isDark ? '#0f172a' : '#ffffff';

        var ctx1 = document.getElementById('trendChannelChart');
        if (ctx1) {
            instances.push(new Chart(ctx1, {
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
            }));
        }

        var ctx2 = document.getElementById('jalurCollectionChart');
        if (ctx2) {
            instances.push(new Chart(ctx2, {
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
            }));
        }

        var ctx3 = document.getElementById('waterVolumeChart');
        if (ctx3) {
            var c3 = ctx3.getContext('2d');
            var grad3 = c3.createLinearGradient(0, 0, 0, 230);
            grad3.addColorStop(0, isDark ? 'rgba(56,189,248,0.30)' : 'rgba(14,165,233,0.24)');
            grad3.addColorStop(1, isDark ? 'rgba(56,189,248,0.02)' : 'rgba(14,165,233,0.01)');
            instances.push(new Chart(c3, {
                type: 'line',
                data: {
                    labels: volume.labels,
                    datasets: [{
                        label: 'Total Pemakaian (m³)',
                        data: volume.volume_m3,
                        borderColor: isDark ? '#38bdf8' : '#0284c7',
                        backgroundColor: grad3,
                        borderWidth: 2.5,
                        tension: 0.32,
                        fill: true,
                        pointRadius: 4,
                        pointHoverRadius: 6,
                        pointBackgroundColor: pointBg,
                        pointBorderColor: isDark ? '#38bdf8' : '#0284c7',
                        pointBorderWidth: 2.5,
                    }]
                },
                options: {
                    responsive: true,
                    maintainAspectRatio: false,
                    plugins: {
                        legend: { display: false },
                        tooltip: {
                            callbacks: {
                                label: function (item) {
                                    var i = item.dataIndex;
                                    return ' Total: ' + Number(volume.volume_m3[i] || 0).toLocaleString('id-ID') + ' m³';
                                },
                                afterLabel: function (item) {
                                    var i = item.dataIndex;
                                    return [
                                        ' Tercatat: ' + Number(volume.jumlah_catat[i] || 0).toLocaleString('id-ID') + ' pelanggan',
                                        ' Rata-rata: ' + Number(volume.avg_m3[i] || 0).toLocaleString('id-ID') + ' m³/pelanggan',
                                    ];
                                }
                            }
                        }
                    },
                    scales: {
                        x: { grid: { display: false }, ticks: { color: textColor } },
                        y: {
                            beginAtZero: true,
                            grid: { color: gridColor },
                            ticks: {
                                color: textColor,
                                callback: function (v) { return Number(v).toLocaleString('id-ID') + ' m³'; }
                            }
                        }
                    }
                }
            }));
        }

        var ctx4 = document.getElementById('channelMixChart');
        if (ctx4) {
            var mixTotal = channelMix.values.reduce(function (a, b) { return a + b; }, 0);
            instances.push(new Chart(ctx4, {
                type: 'doughnut',
                data: {
                    labels: channelMix.labels,
                    datasets: [{
                        data: channelMix.values,
                        backgroundColor: ['#2563eb', '#6366f1', '#10b981', '#ef4444'],
                        borderWidth: 2,
                        borderColor: pointBg,
                        hoverOffset: 6,
                    }]
                },
                options: {
                    responsive: true,
                    maintainAspectRatio: false,
                    cutout: '62%',
                    plugins: {
                        legend: { position: 'bottom', labels: { color: textColor, boxWidth: 10, font: { size: 11 } } },
                        tooltip: {
                            callbacks: {
                                label: function (item) {
                                    var val = Number(item.raw || 0);
                                    var pct = mixTotal > 0 ? ((val / mixTotal) * 100).toFixed(1) : '0.0';
                                    return ' ' + item.label + ': Rp ' + val.toLocaleString('id-ID') + ' (' + pct + '%)';
                                }
                            }
                        }
                    }
                }
            }));
        }

        var ctx5 = document.getElementById('arrearsAgingChart');
        if (ctx5) {
            instances.push(new Chart(ctx5, {
                type: 'bar',
                data: {
                    labels: aging.labels,
                    datasets: [{
                        label: 'Pelanggan Menunggak',
                        data: aging.counts,
                        backgroundColor: ['#f59e0b', '#f97316', '#ef4444', '#b91c1c'],
                        borderRadius: 6,
                    }]
                },
                options: {
                    indexAxis: 'y',
                    responsive: true,
                    maintainAspectRatio: false,
                    plugins: {
                        legend: { display: false },
                        tooltip: {
                            callbacks: {
                                label: function (item) {
                                    var i = item.dataIndex;
                                    return ' ' + Number(aging.counts[i] || 0).toLocaleString('id-ID') + ' pelanggan';
                                },
                                afterLabel: function (item) {
                                    var i = item.dataIndex;
                                    return ' Total piutang: Rp ' + Number(aging.totals[i] || 0).toLocaleString('id-ID');
                                }
                            }
                        }
                    },
                    scales: {
                        x: {
                            beginAtZero: true,
                            grid: { color: gridColor },
                            ticks: { color: textColor, precision: 0 }
                        },
                        y: {
                            grid: { display: false },
                            ticks: { color: textColor }
                        }
                    }
                }
            }));
        }
    }

    renderAllCharts();
    var obs = new MutationObserver(function () { renderAllCharts(); });
    obs.observe(document.documentElement, { attributes: true, attributeFilter: ['data-bs-theme'] });
})();
</script>
@endpush
