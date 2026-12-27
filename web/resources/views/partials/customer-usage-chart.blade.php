{{-- Grafik Pemakaian Air Pelanggan (12 Periode Terakhir — Chart.js, Light & Dark Mode Ready) --}}
<div class="kp-card p-4 mb-4">
    <div class="d-flex flex-wrap justify-content-between align-items-start gap-3 mb-3">
        <div>
            <h3 class="h6 fw-bold mb-1">
                <i class="fa-solid fa-chart-line me-1.5" style="color: var(--kp-primary);"></i>Grafik Pemakaian Air Pelanggan
            </h3>
            <div class="small" style="color: var(--kp-text-muted);">
                Tren konsumsi air bulanan ({{ $usageChart['count'] > 0 ? $usageChart['count'] . ' periode terakhir' : 'belum ada data' }})
            </div>
        </div>

        @if($usageChart['count'] > 0)
            <div class="d-flex flex-wrap align-items-center gap-2">
                <span class="kp-pill kp-pill-primary font-mono-tabular">
                    Rata-rata: {{ number_format($usageChart['avg_usage'], 1, ',', '.') }} m³/bln
                </span>
                <span class="kp-pill kp-pill-neutral font-mono-tabular">
                    Tertinggi: {{ number_format($usageChart['max_usage'], 0, ',', '.') }} m³{{ $usageChart['max_label'] ? ' (' . $usageChart['max_label'] . ')' : '' }}
                </span>
                <div class="btn-group btn-group-sm" role="group" aria-label="Mode Grafik">
                    <button type="button" class="btn btn-kp-primary py-1 px-2.5" id="kpChartModeUsage" style="font-size: 0.74rem;">Pemakaian (m³)</button>
                    <button type="button" class="btn btn-kp-outline py-1 px-2.5" id="kpChartModeBill" style="font-size: 0.74rem;">Tagihan (Rp)</button>
                </div>
            </div>
        @endif
    </div>

    @if($usageChart['count'] > 0)
        <div style="position: relative; height: 250px;">
            <canvas id="customerUsageChart" aria-label="Grafik Pemakaian Air Pelanggan"></canvas>
        </div>
    @else
        <div class="text-center py-5 rounded-3 border" style="border-color: var(--kp-border) !important; background: var(--kp-surface-subtle); color: var(--kp-text-muted);">
            <i class="fa-solid fa-chart-area fa-2x mb-2 d-block opacity-50"></i>
            <div class="fw-semibold small">Belum ada riwayat pencatatan meter</div>
            <div class="small">Grafik pemakaian air akan tampil otomatis setelah petugas Cater mencatat meter pelanggan ini.</div>
        </div>
    @endif
</div>

@if($usageChart['count'] > 0)
@push('scripts')
<script src="https://cdn.jsdelivr.net/npm/chart.js@4.4.7/dist/chart.umd.min.js"></script>
<script>
(function () {
    if (typeof Chart === 'undefined') return;
    var canvas = document.getElementById('customerUsageChart');
    if (!canvas) return;

    var chartData = @json($usageChart);
    var currentMode = 'usage';
    var chartInstance = null;

    function getThemeColors() {
        var isDark = document.documentElement.getAttribute('data-bs-theme') === 'dark';
        return {
            isDark: isDark,
            grid: isDark ? 'rgba(148,163,184,0.16)' : 'rgba(148,163,184,0.22)',
            text: isDark ? '#cbd5e1' : '#475569',
            lineUsage: isDark ? '#60a5fa' : '#2563eb',
            fillUsageTop: isDark ? 'rgba(96,165,250,0.28)' : 'rgba(37,99,235,0.22)',
            fillUsageBottom: isDark ? 'rgba(96,165,250,0.02)' : 'rgba(37,99,235,0.01)',
            lineBill: isDark ? '#34d399' : '#059669',
            fillBillTop: isDark ? 'rgba(52,211,153,0.28)' : 'rgba(5,150,105,0.20)',
            fillBillBottom: isDark ? 'rgba(52,211,153,0.02)' : 'rgba(5,150,105,0.01)',
            pointBg: isDark ? '#0f172a' : '#ffffff',
        };
    }

    function buildGradient(ctx, topColor, bottomColor) {
        var g = ctx.createLinearGradient(0, 0, 0, 240);
        g.addColorStop(0, topColor);
        g.addColorStop(1, bottomColor);
        return g;
    }

    function renderChart() {
        var t = getThemeColors();
        var ctx = canvas.getContext('2d');
        var isUsage = currentMode === 'usage';

        var lineColor = isUsage ? t.lineUsage : t.lineBill;
        var fillGrad = buildGradient(
            ctx,
            isUsage ? t.fillUsageTop : t.fillBillTop,
            isUsage ? t.fillUsageBottom : t.fillBillBottom
        );

        if (chartInstance) {
            chartInstance.destroy();
        }

        chartInstance = new Chart(ctx, {
            type: 'line',
            data: {
                labels: chartData.labels,
                datasets: [{
                    label: isUsage ? 'Pemakaian Air (m³)' : 'Total Tagihan (Rp)',
                    data: isUsage ? chartData.usage : chartData.bills,
                    borderColor: lineColor,
                    backgroundColor: fillGrad,
                    borderWidth: 2.5,
                    tension: 0.32,
                    fill: true,
                    pointRadius: 4.5,
                    pointHoverRadius: 6.5,
                    pointBackgroundColor: t.pointBg,
                    pointBorderColor: lineColor,
                    pointBorderWidth: 2.5,
                }]
            },
            options: {
                responsive: true,
                maintainAspectRatio: false,
                interaction: { mode: 'index', intersect: false },
                plugins: {
                    legend: { display: false },
                    tooltip: {
                        padding: 10,
                        cornerRadius: 10,
                        callbacks: {
                            title: function (items) {
                                var idx = items[0].dataIndex;
                                return chartData.labels[idx] + ' (' + chartData.periodes[idx] + ')';
                            },
                            label: function (item) {
                                var idx = item.dataIndex;
                                return ' Pemakaian: ' + Number(chartData.usage[idx] || 0).toLocaleString('id-ID') + ' m³';
                            },
                            afterLabel: function (item) {
                                var idx = item.dataIndex;
                                return [
                                    ' Stan Meter: ' + (chartData.stans[idx] || '-'),
                                    ' Tagihan: Rp ' + Number(chartData.bills[idx] || 0).toLocaleString('id-ID'),
                                ];
                            }
                        }
                    }
                },
                scales: {
                    x: {
                        grid: { display: false },
                        ticks: { color: t.text, font: { size: 11 } }
                    },
                    y: {
                        beginAtZero: true,
                        grid: { color: t.grid },
                        ticks: {
                            color: t.text,
                            font: { size: 11 },
                            callback: function (value) {
                                if (isUsage) return value + ' m³';
                                return 'Rp ' + Number(value).toLocaleString('id-ID');
                            }
                        }
                    }
                }
            }
        });
    }

    var btnUsage = document.getElementById('kpChartModeUsage');
    var btnBill = document.getElementById('kpChartModeBill');
    if (btnUsage && btnBill) {
        btnUsage.addEventListener('click', function () {
            currentMode = 'usage';
            btnUsage.className = 'btn btn-kp-primary py-1 px-2.5';
            btnBill.className = 'btn btn-kp-outline py-1 px-2.5';
            renderChart();
        });
        btnBill.addEventListener('click', function () {
            currentMode = 'bill';
            btnBill.className = 'btn btn-kp-primary py-1 px-2.5';
            btnUsage.className = 'btn btn-kp-outline py-1 px-2.5';
            renderChart();
        });
    }

    renderChart();

    var obs = new MutationObserver(function () { renderChart(); });
    obs.observe(document.documentElement, { attributes: true, attributeFilter: ['data-bs-theme'] });
})();
</script>
@endpush
@endif
