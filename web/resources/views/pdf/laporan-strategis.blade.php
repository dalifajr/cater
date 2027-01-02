<!DOCTYPE html>
<html lang="id">
<head>
    <meta charset="UTF-8">
    <title>Laporan Strategis KP-SPAMS Tirta Tama — {{ $periode }}</title>
    <style>
        body { font-family: DejaVu Sans, sans-serif; font-size: 11px; color: #0f172a; margin: 20px; }
        .header { border-bottom: 2px solid #2563eb; padding-bottom: 10px; margin-bottom: 16px; }
        .header h1 { margin: 0; font-size: 16px; color: #1d4ed8; }
        .header p { margin: 3px 0 0; font-size: 10px; color: #475569; }
        .kpi-table { width: 100%; border-collapse: separate; border-spacing: 8px 0; margin: 0 -8px 16px; }
        .kpi-box { border: 1px solid #cbd5e1; border-radius: 6px; padding: 10px; background: #f8fafc; }
        .kpi-label { font-size: 9px; color: #64748b; text-transform: uppercase; }
        .kpi-val { font-size: 14px; font-weight: bold; margin-top: 3px; color: #0f172a; }
        table.data { width: 100%; border-collapse: collapse; margin-top: 8px; }
        table.data th { background: #eff6ff; color: #1e3a8a; font-size: 9.5px; text-transform: uppercase; padding: 7px 6px; border: 1px solid #cbd5e1; }
        table.data td { padding: 7px 6px; border: 1px solid #e2e8f0; }
        .num { text-align: right; font-family: DejaVu Sans Mono, monospace; }
        .total-row td { background: #f1f5f9; font-weight: bold; }
        .sign-wrap { width: 100%; margin-top: 28px; }
        .sign-box { width: 240px; margin-left: auto; text-align: center; }
        .sign-space { height: 54px; }
    </style>
</head>
<body>
    @include('pdf.partials.kop-dokumen', [
        'docTitle' => 'LAPORAN STRATEGIS PIMPINAN',
        'docSubtitle' => 'Periode Tagihan: ' . $periode . '  |  Dicetak: ' . $generatedAt,
    ])

    <table class="kpi-table">
        <tr>
            <td style="width: 20%;"><div class="kpi-box"><div class="kpi-label">Tagihan Terbit</div><div class="kpi-val">Rp {{ number_format($totals['total_tagihan'], 0, ',', '.') }}</div></div></td>
            <td style="width: 20%;"><div class="kpi-box"><div class="kpi-label">Penerimaan Tunai</div><div class="kpi-val">Rp {{ number_format($totals['tunai_cater'] + $totals['tunai_bendahara'], 0, ',', '.') }}</div></div></td>
            <td style="width: 20%;"><div class="kpi-box"><div class="kpi-label">Penerimaan Cashless</div><div class="kpi-val">Rp {{ number_format($totals['digital_midtrans'], 0, ',', '.') }}</div></div></td>
            <td style="width: 20%;"><div class="kpi-box"><div class="kpi-label">Saldo Mengendap</div><div class="kpi-val">Rp {{ number_format($totals['total_saldo_mengendap'] ?? 0, 0, ',', '.') }}</div></div></td>
            <td style="width: 20%;"><div class="kpi-box"><div class="kpi-label">Kolektibilitas</div><div class="kpi-val">{{ number_format($totals['kolektibilitas_pct'], 1) }}%</div></div></td>
        </tr>
    </table>

    <table class="data">
        <thead>
            <tr>
                <th style="text-align: left;">Jalur</th>
                <th style="text-align: left;">Pengampu</th>
                <th class="num">Pelanggan</th>
                <th class="num">Volume (m³)</th>
                <th class="num">Tagihan Terbit</th>
                <th class="num">Tunai Cater</th>
                <th class="num">Tunai Kantor</th>
                <th class="num">Cashless</th>
                <th class="num">Sisa Tunggakan</th>
                <th class="num">Saldo Mengendap</th>
                <th class="num">Kolektibilitas</th>
            </tr>
        </thead>
        <tbody>
            @foreach($rows as $r)
                <tr>
                    <td>{{ $r['nama_jalur'] }} ({{ $r['kode_jalur'] }})</td>
                    <td>{{ $r['pengampu_label'] ?? '-' }}</td>
                    <td class="num">{{ number_format($r['pelanggan_aktif']) }}</td>
                    <td class="num">{{ number_format($r['volume_m3']) }}</td>
                    <td class="num">Rp {{ number_format($r['total_tagihan'], 0, ',', '.') }}</td>
                    <td class="num">Rp {{ number_format($r['tunai_cater'], 0, ',', '.') }}</td>
                    <td class="num">Rp {{ number_format($r['tunai_bendahara'], 0, ',', '.') }}</td>
                    <td class="num">Rp {{ number_format($r['digital_midtrans'], 0, ',', '.') }}</td>
                    <td class="num">Rp {{ number_format($r['sisa_tunggakan'], 0, ',', '.') }}</td>
                    <td class="num">Rp {{ number_format($r['saldo_mengendap'] ?? 0, 0, ',', '.') }}</td>
                    <td class="num">{{ number_format($r['kolektibilitas_pct'], 1) }}%</td>
                </tr>
            @endforeach
            <tr class="total-row">
                <td>TOTAL KESELURUHAN</td>
                <td>-</td>
                <td class="num">{{ number_format($totals['pelanggan_aktif']) }}</td>
                <td class="num">{{ number_format($totals['volume_m3']) }}</td>
                <td class="num">Rp {{ number_format($totals['total_tagihan'], 0, ',', '.') }}</td>
                <td class="num">Rp {{ number_format($totals['tunai_cater'], 0, ',', '.') }}</td>
                <td class="num">Rp {{ number_format($totals['tunai_bendahara'], 0, ',', '.') }}</td>
                <td class="num">Rp {{ number_format($totals['digital_midtrans'], 0, ',', '.') }}</td>
                <td class="num">Rp {{ number_format($totals['sisa_tunggakan'], 0, ',', '.') }}</td>
                <td class="num">Rp {{ number_format($totals['total_saldo_mengendap'] ?? 0, 0, ',', '.') }}</td>
                <td class="num">{{ number_format($totals['kolektibilitas_pct'], 1) }}%</td>
            </tr>
        </tbody>
    </table>

    @php($orgPdf = \App\Models\AppSetting::organizationProfilePayload())
    <div class="sign-wrap">
        <div class="sign-box">
            <div>{{ $orgPdf['ttd_place'] }}, {{ now()->format('d M Y') }}</div>
            <div>Mengetahui, Ketua {{ $orgPdf['org_name'] }}</div>
            <div class="sign-space"></div>
            <div><strong>{{ $pimpinanName }}</strong></div>
        </div>
    </div>
</body>
</html>
