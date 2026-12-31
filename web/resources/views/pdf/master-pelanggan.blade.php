<!DOCTYPE html>
<html lang="id">
<head>
    <meta charset="utf-8">
    <title>Daftar Master Pelanggan KP-SPAMS Tirta Tama</title>
    <style>
        body { font-family: Helvetica, Arial, sans-serif; font-size: 9px; color: #0f172a; margin: 0; padding: 14px; }
        table.data { width: 100%; border-collapse: collapse; margin-top: 6px; }
        table.data th { background: #0959b8; color: #ffffff; font-size: 8.5px; padding: 4px 5px; text-align: left; }
        table.data td { border-bottom: 1px solid #e2e8f0; padding: 3.5px 5px; vertical-align: top; }
        .meta { margin-top: 4px; font-size: 8.5px; color: #475569; }
        .aktif { color: #047857; font-weight: bold; }
        .nonaktif { color: #b91c1c; font-weight: bold; }
    </style>
</head>
<body>
    @include('pdf.partials.kop-dokumen', [
        'docTitle' => 'DAFTAR MASTER PELANGGAN AIR BERSIH',
        'docSubtitle' => $filterSummary,
    ])

    <div class="meta">
        Total Pelanggan: <strong>{{ count($items) }}</strong> &bull; Dicetak pada: {{ $generatedAt }}
    </div>

    <table class="data">
        <thead>
            <tr>
                <th style="width: 4%;">No</th>
                <th style="width: 9%;">ID</th>
                <th style="width: 21%;">Nama Pelanggan</th>
                <th style="width: 26%;">Alamat</th>
                <th style="width: 13%;">Jalur</th>
                <th style="width: 10%;">Golongan</th>
                <th style="width: 10%;">Bergabung</th>
                <th style="width: 7%;">Status</th>
            </tr>
        </thead>
        <tbody>
            @forelse($items as $idx => $p)
                <tr>
                    <td>{{ $idx + 1 }}</td>
                    <td><strong>{{ $p->nomor_id_pelanggan }}</strong></td>
                    <td>{{ $p->nama_lengkap }}{{ $p->nomor_telepon ? ' (' . $p->nomor_telepon . ')' : '' }}</td>
                    <td>{{ $p->alamat }}</td>
                    <td>{{ $p->jalur?->nama_jalur ?? '-' }} ({{ $p->jalur?->kode_jalur ?? '-' }})</td>
                    <td>{{ $p->golongan?->nama_golongan ?? '-' }}</td>
                    <td>{{ $p->tanggal_bergabung?->format('d/m/Y') ?? '-' }}</td>
                    <td class="{{ $p->status === 'aktif' ? 'aktif' : 'nonaktif' }}">{{ strtoupper($p->status) }}</td>
                </tr>
            @empty
                <tr>
                    <td colspan="8" style="text-align: center; padding: 12px; color: #64748b;">Tidak ada data pelanggan sesuai filter.</td>
                </tr>
            @endforelse
        </tbody>
    </table>
</body>
</html>
