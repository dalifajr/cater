<!DOCTYPE html>
<html lang="id">
<head>
    <meta charset="utf-8">
    <title>Bukti Tagihan & Pembayaran — {{ $tagihan->nomor_tagihan }}</title>
    <style>
        body { font-family: DejaVu Sans, sans-serif; font-size: 12px; color: #0f172a; margin: 0; padding: 24px; }
        .header { border-bottom: 2px solid #2563eb; padding-bottom: 12px; margin-bottom: 18px; }
        .title { font-size: 16px; font-weight: bold; color: #1e3a8a; margin: 0; }
        .sub { font-size: 10.5px; color: #475569; margin-top: 3px; }
        .badge { display: inline-block; padding: 3px 10px; border-radius: 12px; font-size: 10px; font-weight: bold; }
        .badge-lunas { background: #ecfdf5; color: #047857; }
        .badge-wait { background: #fef3c7; color: #b45309; }
        .badge-unpaid { background: #fef2f2; color: #b91c1c; }
        table { width: 100%; border-collapse: collapse; margin-top: 10px; }
        td, th { padding: 7px 10px; border-bottom: 1px solid #e2e8f0; text-align: left; }
        th { background: #f8fafc; color: #475569; font-size: 10.5px; text-transform: uppercase; }
        .right { text-align: right; }
        .mono { font-family: DejaVu Sans Mono, monospace; }
        .total-row td { font-size: 14px; font-weight: bold; border-top: 2px solid #0f172a; border-bottom: none; background: #eff6ff; color: #1d4ed8; }
        .box { background: #f8fafc; border: 1px solid #e2e8f0; border-radius: 8px; padding: 12px; margin-top: 14px; }
        .footer { margin-top: 28px; font-size: 10px; color: #64748b; border-top: 1px dashed #cbd5e1; padding-top: 10px; }
    </style>
</head>
<body>
    @include('pdf.partials.kop-dokumen', [
        'docTitle' => 'BUKTI RESMI TAGIHAN & PEMBAYARAN AIR BERSIH',
        'docSubtitle' => 'No. Tagihan: ' . $tagihan->nomor_tagihan . ' • Periode ' . $tagihan->periode,
    ])

    @php
        $pelanggan = $tagihan->pelanggan;
        $reading = $tagihan->pembacaanMeter;
        $pay = $tagihan->pembayaran->firstWhere('status_dana', '!=', 'dibatalkan');
        $midtransTx = $tagihan->transaksiPaymentGateway?->firstWhere('pembayaran_id', $pay?->id);
        $isPublicMasked = ! empty($maskPrivacy);
        $displayName = $isPublicMasked ? ($maskedName ?? $pelanggan?->nama_lengkap) : $pelanggan?->nama_lengkap;
        $displayAddress = $isPublicMasked ? ($maskedAddress ?? $pelanggan?->alamat) : $pelanggan?->alamat;
        $statusClass = match($tagihan->status) {
            'lunas', 'menunggu_verifikasi_setoran' => 'badge-lunas',
            default => 'badge-unpaid',
        };
        $statusLabel = match($tagihan->status) {
            'lunas' => $pay?->kanal_bayar === 'midtrans' ? 'LUNAS — CASHLESS' : 'LUNAS',
            'menunggu_verifikasi_setoran' => 'LUNAS (TUNAI VIA PETUGAS)',
            default => 'BELUM BAYAR',
        };
        $verifyCode = strtoupper(substr(hash('sha256', $tagihan->nomor_tagihan . '|' . ($pay?->nomor_bukti ?? 'UNPAID') . '|' . $tagihan->total_tagihan), 0, 16));
    @endphp

    <table>
        <tr>
            <td style="width: 32%; color: #475569;">ID Pelanggan / No. Meter</td>
            <td class="mono"><strong>{{ $pelanggan?->nomor_id_pelanggan }}</strong> / {{ $pelanggan?->nomor_meter ?? ('WM-' . $pelanggan?->nomor_id_pelanggan) }}</td>
        </tr>
        <tr>
            <td style="color: #475569;">Nama Pelanggan</td>
            <td><strong>{{ $displayName }}</strong></td>
        </tr>
        <tr>
            <td style="color: #475569;">Alamat &amp; Jalur</td>
            <td>{{ $displayAddress }} ({{ $pelanggan?->jalur?->nama_jalur ?? ('Jalur ' . $pelanggan?->jalur?->kode_jalur) }})</td>
        </tr>
        <tr>
            <td style="color: #475569;">Golongan &amp; Periode</td>
            <td>{{ $pelanggan?->golongan?->nama_golongan }} &bull; Periode <strong class="mono">{{ $tagihan->periode }}</strong></td>
        </tr>
        <tr>
            <td style="color: #475569;">Status Tagihan</td>
            <td><span class="badge {{ $statusClass }}">{{ $statusLabel }}</span></td>
        </tr>
    </table>

    <table style="margin-top: 16px;">
        <thead>
            <tr>
                <th>Rincian Komponen</th>
                <th class="right">Nilai</th>
            </tr>
        </thead>
        <tbody>
            <tr>
                <td>Stan Meter Awal &rarr; Akhir</td>
                <td class="right mono">{{ $reading?->stan_lalu ?? 0 }} m³ &rarr; {{ $reading?->stan_kini ?? 0 }} m³</td>
            </tr>
            <tr>
                <td>Volume Pemakaian Air</td>
                <td class="right mono"><strong>{{ $tagihan->pemakaian_m3 }} m³</strong> (&times; Rp {{ number_format($tagihan->tarif_per_m3_snapshot, 0, ',', '.') }})</td>
            </tr>
            <tr>
                <td>Biaya Pemakaian Air</td>
                <td class="right mono">Rp {{ number_format($tagihan->biaya_pemakaian, 0, ',', '.') }}</td>
            </tr>
            <tr>
                <td>Biaya Tetap (Abodemen)</td>
                <td class="right mono">Rp {{ number_format($tagihan->biaya_abodemen, 0, ',', '.') }}</td>
            </tr>
            @if($tagihan->biaya_tambahan > 0)
            <tr>
                <td>Biaya Tambahan / Admin</td>
                <td class="right mono">Rp {{ number_format($tagihan->biaya_tambahan, 0, ',', '.') }}</td>
            </tr>
            @endif
            @if($tagihan->subsidi > 0)
            <tr>
                <td>Subsidi</td>
                <td class="right mono">- Rp {{ number_format($tagihan->subsidi, 0, ',', '.') }}</td>
            </tr>
            @endif
            <tr class="total-row">
                <td>TOTAL TAGIHAN</td>
                <td class="right mono">Rp {{ number_format($tagihan->total_tagihan, 0, ',', '.') }}</td>
            </tr>
        </tbody>
    </table>

    @if($pay)
        <div class="box">
            <strong>Informasi Pembayaran &amp; Verifikasi Digital</strong><br>
            No. Bukti: <span class="mono">{{ $pay->nomor_bukti }}</span> &bull;
            Kanal: <strong>{{ $pay->kanal_bayar === 'midtrans' ? 'CASHLESS' : strtoupper(str_replace('_', ' ', $pay->kanal_bayar)) }}</strong>
            @if($midtransTx)
                ({{ strtoupper($midtransTx->payment_type ?: 'QRIS') }} &bull; Order <span class="mono">{{ $midtransTx->order_id }}</span>)
            @endif
            <br>
            Tanggal Bayar: {{ $pay->tanggal_bayar?->format('d M Y, H:i') }} WIB &bull;
            Penerima: {{ $pay->penerima?->name ?? 'Otomatis Cashless' }}<br>
            Kode Verifikasi Digital: <span class="mono"><strong>{{ $verifyCode }}</strong></span>
        </div>
    @endif

    @php($orgPdf = \App\Models\AppSetting::organizationProfilePayload())
    <div class="footer">
        Dicetak otomatis oleh Sistem Informasi {{ $orgPdf['org_name'] }} pada {{ now()->format('d M Y, H:i') }} WIB.
        Simpan bukti ini sebagai referensi sah pembayaran air bersih.
    </div>
</body>
</html>
