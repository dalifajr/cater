<!DOCTYPE html>
<html lang="id">
<head>
    <meta charset="UTF-8">
    <title>{{ $title }}</title>
    <style>
        body {
            font-family: DejaVu Sans, sans-serif;
            font-size: 10px;
            color: #0b2239;
            margin: 18px 20px;
        }
        .header {
            border-bottom: 2px solid #0369a1;
            padding-bottom: 10px;
            margin-bottom: 14px;
        }
        .brand {
            font-size: 14px;
            font-weight: bold;
            color: #0369a1;
            margin: 0 0 2px;
        }
        .sub {
            font-size: 9px;
            color: #557189;
            margin: 0;
        }
        .meta-box {
            background: #ebf4fa;
            border: 1px solid #cfe1ee;
            border-radius: 6px;
            padding: 8px 10px;
            margin-bottom: 12px;
        }
        .meta-table {
            width: 100%;
            border-collapse: collapse;
        }
        .meta-table td {
            padding: 2px 4px;
            font-size: 9.5px;
        }
        .kpi-table {
            width: 100%;
            border-collapse: separate;
            border-spacing: 6px 0;
            margin: 0 -6px 12px;
        }
        .kpi-cell {
            background: #f2f7fb;
            border: 1px solid #cfe1ee;
            border-radius: 6px;
            padding: 8px 10px;
            width: 33.33%;
        }
        .kpi-label {
            font-size: 8.5px;
            color: #557189;
            margin-bottom: 3px;
        }
        .kpi-val {
            font-size: 12px;
            font-weight: bold;
            color: #0b2239;
        }
        .kpi-val.danger {
            color: #b91c1c;
        }
        table.data {
            width: 100%;
            border-collapse: collapse;
            margin-top: 6px;
        }
        table.data th {
            background: #0369a1;
            color: #ffffff;
            font-size: 8.5px;
            text-transform: uppercase;
            padding: 6px 7px;
            text-align: left;
            border: 1px solid #0369a1;
        }
        table.data td {
            padding: 5.5px 7px;
            border: 1px solid #cfe1ee;
            vertical-align: top;
            font-size: 9px;
        }
        table.data tbody tr:nth-child(even) {
            background: #f7fbfe;
        }
        .text-right {
            text-align: right;
        }
        .text-center {
            text-align: center;
        }
        .mono {
            font-family: DejaVu Sans Mono, monospace;
        }
        .bold {
            font-weight: bold;
        }
        .danger {
            color: #b91c1c;
        }
        .footer {
            margin-top: 16px;
            font-size: 8.5px;
            color: #557189;
            border-top: 1px solid #cfe1ee;
            padding-top: 6px;
        }
    </style>
</head>
<body>
    <div class="header">
        <div class="brand">KP-SPAMS TIRTA TAMA — DESA TANJUNG MAKMUR</div>
        <p class="sub">Jalan Blok H RT 003/RW 004, Dusun Setia Tama, Kec. Sinar Peninjauan, Kab. Ogan Komering Ulu (OKU), Sumatera Selatan 32191</p>
        <p class="sub" style="margin-top: 4px; color: #0b2239;"><strong>{{ $title }}</strong></p>
    </div>

    <div class="meta-box">
        <table class="meta-table">
            <tr>
                <td style="width: 55%;"><strong>Petugas Cater:</strong> {{ $caterName }}</td>
                <td style="width: 45%;" class="text-right"><strong>Dicetak:</strong> {{ $generatedAt }}</td>
            </tr>
            <tr>
                <td><strong>Filter:</strong> {{ $filterSummary }}</td>
                <td class="text-right"><strong>Dokumen:</strong> Resmi Lapangan Unit Teknis</td>
            </tr>
        </table>
    </div>

    <table class="kpi-table">
        <tr>
            <td class="kpi-cell">
                <div class="kpi-label">Pelanggan Menunggak</div>
                <div class="kpi-val">{{ number_format($summary['total_pelanggan_menunggak'], 0, ',', '.') }} Pelanggan</div>
            </td>
            <td class="kpi-cell">
                <div class="kpi-label">Total Tagihan Belum Bayar</div>
                <div class="kpi-val">{{ number_format($summary['total_tagihan_belum_bayar'], 0, ',', '.') }} Bulan</div>
            </td>
            <td class="kpi-cell">
                <div class="kpi-label">Total Nominal Tunggakan</div>
                <div class="kpi-val danger">Rp {{ number_format($summary['total_nominal_tunggakan'], 0, ',', '.') }}</div>
            </td>
        </tr>
    </table>

    @if($singleCustomer)
        <div class="meta-box" style="background: #ffffff;">
            <table class="meta-table">
                <tr>
                    <td style="width: 55%;"><strong>ID Pelanggan:</strong> <span class="mono">{{ $singleCustomer['nomor_id_pelanggan'] }}</span></td>
                    <td style="width: 45%;"><strong>Jalur:</strong> {{ $singleCustomer['nama_jalur'] }} (Kode {{ $singleCustomer['kode_jalur'] }})</td>
                </tr>
                <tr>
                    <td><strong>Nama:</strong> {{ $singleCustomer['nama_lengkap'] }}</td>
                    <td><strong>Golongan:</strong> {{ $singleCustomer['nama_golongan'] }}</td>
                </tr>
                <tr>
                    <td colspan="2"><strong>Alamat:</strong> {{ $singleCustomer['alamat'] }}</td>
                </tr>
            </table>
        </div>

        <table class="data">
            <thead>
                <tr>
                    <th class="text-center" style="width: 6%;">No</th>
                    <th style="width: 15%;">Periode</th>
                    <th style="width: 21%;">No. Tagihan</th>
                    <th style="width: 18%;">Stan Meter (m³)</th>
                    <th style="width: 18%;">Tanggal Dicatat</th>
                    <th class="text-right" style="width: 22%;">Total Tagihan</th>
                </tr>
            </thead>
            <tbody>
                @forelse($singleCustomer['tagihan'] as $idx => $b)
                    <tr>
                        <td class="text-center">{{ $idx + 1 }}</td>
                        <td class="mono bold">{{ $b['periode'] }}</td>
                        <td class="mono">{{ $b['nomor_tagihan'] }}</td>
                        <td class="mono">{{ $b['stan_lalu'] }} &rarr; {{ $b['stan_kini'] }} ({{ $b['pemakaian_m3'] }} m³)</td>
                        <td>{{ $b['tanggal_baca_label'] }}</td>
                        <td class="text-right mono bold danger">Rp {{ number_format($b['total_tagihan'], 0, ',', '.') }}</td>
                    </tr>
                @empty
                    <tr>
                        <td colspan="6" class="text-center">Tidak ada tagihan tunggakan.</td>
                    </tr>
                @endforelse
            </tbody>
            <tfoot>
                <tr style="background: #ebf4fa;">
                    <td colspan="5" class="text-right bold">TOTAL TUNGGAKAN YANG HARUS DIBAYAR</td>
                    <td class="text-right mono bold danger">Rp {{ number_format($singleCustomer['total_tunggakan'], 0, ',', '.') }}</td>
                </tr>
            </tfoot>
        </table>

        <p style="margin-top: 10px; font-size: 9px; color: #3b5870;">
            Pembayaran dapat dilakukan secara tunai melalui Petugas Cater lapangan, langsung di Kantor Bendahara KP-SPAMS Tirta Tama, atau secara nontunai (QRIS / Virtual Account) melalui Portal Pelanggan.
        </p>
    @else
        <table class="data">
            <thead>
                <tr>
                    <th class="text-center" style="width: 5%;">No</th>
                    <th style="width: 11%;">ID</th>
                    <th style="width: 24%;">Nama &amp; Alamat</th>
                    <th style="width: 12%;">Jalur</th>
                    <th style="width: 24%;">Periode Menunggak</th>
                    <th class="text-center" style="width: 8%;">Bln</th>
                    <th class="text-right" style="width: 16%;">Total Tunggakan</th>
                </tr>
            </thead>
            <tbody>
                @forelse($customers as $idx => $c)
                    <tr>
                        <td class="text-center">{{ $idx + 1 }}</td>
                        <td class="mono bold">{{ $c['nomor_id_pelanggan'] }}</td>
                        <td>
                            <div class="bold">{{ $c['nama_lengkap'] }}</div>
                            <div style="font-size: 8px; color: #557189;">{{ $c['alamat'] }}</div>
                        </td>
                        <td>{{ $c['nama_jalur'] }}</td>
                        <td class="mono" style="font-size: 8.2px;">
                            {{ implode(', ', array_column($c['tagihan'], 'periode')) }}
                        </td>
                        <td class="text-center bold">{{ $c['jumlah_tunggakan'] }}</td>
                        <td class="text-right mono bold danger">Rp {{ number_format($c['total_tunggakan'], 0, ',', '.') }}</td>
                    </tr>
                @empty
                    <tr>
                        <td colspan="7" class="text-center">Tidak ada pelanggan menunggak sesuai filter yang dipilih.</td>
                    </tr>
                @endforelse
            </tbody>
            <tfoot>
                <tr style="background: #ebf4fa;">
                    <td colspan="5" class="text-right bold">TOTAL KESELURUHAN TUNGGAKAN</td>
                    <td class="text-center bold">{{ number_format($summary['total_tagihan_belum_bayar'], 0, ',', '.') }}</td>
                    <td class="text-right mono bold danger">Rp {{ number_format($summary['total_nominal_tunggakan'], 0, ',', '.') }}</td>
                </tr>
            </tfoot>
        </table>
    @endif

    <div class="footer">
        Dicetak otomatis oleh Aplikasi Cater KP-SPAMS Tirta Tama &middot; Dokumen ini sah sebagai rujukan penagihan lapangan.
    </div>
</body>
</html>
