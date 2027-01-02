<!DOCTYPE html>
<html lang="id">
<head>
    <meta charset="utf-8">
    <title>Rekap Keuangan KP-SPAMS Tirta Tama — {{ $periode }}</title>
    <style>
        body { font-family: DejaVu Sans, sans-serif; font-size: 11px; color: #0f172a; margin: 0; padding: 20px; }
        .kop { border-bottom: 2px solid #2563eb; padding-bottom: 10px; margin-bottom: 16px; }
        .kop h1 { font-size: 16px; margin: 0; color: #1e3a8a; }
        .kop p { margin: 3px 0 0; color: #475569; font-size: 10px; }
        .kpi-grid { width: 100%; border-collapse: separate; border-spacing: 8px 0; margin-bottom: 14px; }
        .kpi-cell { background: #f8fafc; border: 1px solid #cbd5e1; border-radius: 6px; padding: 8px 10px; width: 25%; }
        .kpi-lbl { font-size: 9.5px; color: #64748b; }
        .kpi-val { font-size: 13px; font-weight: bold; margin-top: 3px; }
        table.data { width: 100%; border-collapse: collapse; margin-top: 6px; }
        table.data th { background: #2563eb; color: #ffffff; font-size: 10px; padding: 7px 8px; text-align: left; }
        table.data td { border-bottom: 1px solid #e2e8f0; padding: 7px 8px; }
        table.data tfoot th { background: #f1f5f9; color: #0f172a; border-top: 2px solid #0f172a; padding: 8px; }
        .right { text-align: right !important; }
        .mono { font-family: DejaVu Sans Mono, monospace; }
        .sign { width: 100%; margin-top: 28px; }
        .sign td { width: 50%; text-align: center; vertical-align: top; font-size: 10.5px; }
    </style>
</head>
<body>
    @include('pdf.partials.kop-dokumen', [
        'docTitle' => 'LAPORAN REKAPITULASI KEUANGAN & PENAGIHAN AIR BERSIH',
        'docSubtitle' => 'Periode ' . $periode,
    ])

    <table class="kpi-grid">
        <tr>
            <td class="kpi-cell">
                <div class="kpi-lbl">Total Tagihan Terbit</div>
                <div class="kpi-val mono">Rp {{ number_format($totals['total_tagihan'], 0, ',', '.') }}</div>
            </td>
            <td class="kpi-cell">
                <div class="kpi-lbl">Penerimaan Tunai Riil (Cash-Basis)</div>
                <div class="kpi-val mono" style="color: #047857;">Rp {{ number_format($totals['tunai_riil_cash_basis'], 0, ',', '.') }}</div>
            </td>
            <td class="kpi-cell">
                <div class="kpi-lbl">Penerimaan Cashless</div>
                <div class="kpi-val mono" style="color: #1d4ed8;">Rp {{ number_format($totals['midtrans_masuk_kas'], 0, ',', '.') }}</div>
            </td>
            <td class="kpi-cell">
                <div class="kpi-lbl">Sisa Piutang Warga</div>
                <div class="kpi-val mono" style="color: #b91c1c;">Rp {{ number_format($totals['sisa_piutang'], 0, ',', '.') }}</div>
            </td>
        </tr>
    </table>

    <table class="data">
        <thead>
            <tr>
                <th>No</th>
                <th>Jalur Operasional</th>
                <th>Petugas Cater</th>
                <th class="right">Tercatat</th>
                <th class="right">Tagihan Terbit</th>
                <th class="right">Tunai Masuk Kas</th>
                <th class="right">Di Tangan Cater</th>
                <th class="right">Cashless</th>
                <th class="right">Sisa Piutang</th>
            </tr>
        </thead>
        <tbody>
            @foreach($perJalur as $idx => $j)
                <tr>
                    <td class="mono">{{ $idx + 1 }}</td>
                    <td>Jalur {{ $j['kode_jalur'] }} &mdash; {{ $j['nama_jalur'] }}</td>
                    <td>{{ $j['cater_nama'] }}</td>
                    <td class="right mono">{{ $j['tercatat'] }} / {{ $j['pelanggan_aktif'] }}</td>
                    <td class="right mono">Rp {{ number_format($j['total_tagihan'], 0, ',', '.') }}</td>
                    <td class="right mono">Rp {{ number_format($j['tunai_masuk_kas'], 0, ',', '.') }}</td>
                    <td class="right mono">Rp {{ number_format($j['tunai_di_cater'], 0, ',', '.') }}</td>
                    <td class="right mono">Rp {{ number_format($j['midtrans_masuk_kas'], 0, ',', '.') }}</td>
                    <td class="right mono">Rp {{ number_format($j['sisa_piutang'], 0, ',', '.') }}</td>
                </tr>
            @endforeach
        </tbody>
        <tfoot>
            <tr>
                <th colspan="3">TOTAL KESELURUHAN</th>
                <th class="right mono">{{ $totals['tercatat'] }} / {{ $totals['pelanggan_aktif'] }}</th>
                <th class="right mono">Rp {{ number_format($totals['total_tagihan'], 0, ',', '.') }}</th>
                <th class="right mono">Rp {{ number_format($totals['tunai_masuk_kas'], 0, ',', '.') }}</th>
                <th class="right mono">Rp {{ number_format($totals['tunai_di_cater'], 0, ',', '.') }}</th>
                <th class="right mono">Rp {{ number_format($totals['midtrans_masuk_kas'], 0, ',', '.') }}</th>
                <th class="right mono">Rp {{ number_format($totals['sisa_piutang'], 0, ',', '.') }}</th>
            </tr>
        </tfoot>
    </table>

    @php($orgPdf = \App\Models\AppSetting::organizationProfilePayload())
    <table class="sign">
        <tr>
            <td>
                Mengetahui,<br>Ketua {{ $orgPdf['org_name'] }}<br><br><br><br>
                <strong>{{ $pimpinanName ?? ('Ketua ' . $orgPdf['org_name']) }}</strong>
            </td>
            <td>
                {{ $orgPdf['ttd_place'] }}, {{ now()->format('d M Y') }}<br>Bendahara {{ $orgPdf['org_name'] }}<br><br><br><br>
                <strong>{{ $bendaharaName ?? (auth()->user()?->name ?? ('Bendahara ' . $orgPdf['org_name'])) }}</strong>
            </td>
        </tr>
    </table>
</body>
</html>
