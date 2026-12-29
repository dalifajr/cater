@extends('bendahara.layout')

@section('title', 'Verifikasi Setoran Cater')
@section('breadcrumb', 'Verifikasi Setoran')
@section('page_heading', 'Verifikasi Setoran Tunai Cater')

@section('content')
<div class="row g-3">
    {{-- Kolom Kiri: Daftar Petugas Cater (Layout 2 Kolom Persis Mockup) --}}
    <div class="col-12 col-xl-4">
        <div class="kp-card p-3 h-100">
            <h2 class="h6 fw-bold mb-1 px-1">Pilih Petugas Cater</h2>
            <p class="small mb-3 px-1" style="color: var(--kp-text-muted);">Pilih petugas untuk melihat rincian kewajiban per periode &amp; verifikasi uang fisik.</p>

            <div class="d-flex flex-column gap-2">
                @foreach($catersOverview as $row)
                    @php
                        $c = $row['cater'];
                        $s = $row['summary'];
                        $isSelected = $selectedCater && $selectedCater->id === $c->id;
                    @endphp
                    <a href="{{ route('bendahara.setoran.index', ['cater' => $c->id]) }}"
                       class="kp-sub-box text-decoration-none d-block {{ $isSelected ? '' : 'kp-card-clickable' }}"
                       style="{{ $isSelected ? 'border-color: var(--kp-primary); background: var(--kp-primary-soft);' : '' }}">
                        <div class="d-flex justify-content-between align-items-start gap-2">
                            <div class="min-w-0">
                                <div class="fw-bold small text-truncate" style="color: var(--kp-text);">{{ $c->name }}</div>
                                <div style="font-size: 0.74rem; color: var(--kp-text-muted);">
                                    {{ !empty($row['jalur_labels']) ? implode(', ', $row['jalur_labels']) : '@' . $c->username }}
                                </div>
                            </div>
                            <span class="kp-pill {{ $s['sisa_periode_sebelumnya'] > 0 ? 'kp-pill-danger' : ($s['total_sisa_belum_disetor'] > 0 ? 'kp-pill-warning' : 'kp-pill-success') }}" style="font-size: 0.68rem;">
                                {{ $s['sisa_periode_sebelumnya'] > 0 ? 'Ada Sisa Lama' : ($s['total_sisa_belum_disetor'] > 0 ? 'Belum Setor' : 'Nihil') }}
                            </span>
                        </div>
                        <div class="d-flex justify-content-between align-items-center mt-2 pt-2 border-top" style="border-color: var(--kp-border) !important;">
                            <span style="font-size: 0.72rem; color: var(--kp-text-muted);">Total Sisa Kas</span>
                            <span class="font-mono-tabular fw-bold small" style="color: var(--kp-primary);">
                                Rp {{ number_format($s['total_sisa_belum_disetor'], 0, ',', '.') }}
                            </span>
                        </div>
                    </a>
                @endforeach
            </div>
        </div>
    </div>

    {{-- Kolom Kanan: 3 Metrik Sisa + Tabel Buku Besar per Bulan + Form Verifikasi FIFO + Riwayat --}}
    <div class="col-12 col-xl-8">
        @if(!$selectedCater || !$summary)
            <div class="kp-card p-5 text-center" style="color: var(--kp-text-muted);">
                Belum ada petugas Cater terdaftar.
            </div>
        @else
            {{-- 3 Kartu Metrik Sisa Setoran --}}
            <div class="row g-2 mb-3">
                <div class="col-12 col-md-4">
                    <div class="kp-kpi-card py-3">
                        <div class="kp-kpi-label">Sisa Periode Ini ({{ $periode }})</div>
                        <div class="h4 fw-bold font-mono-tabular mb-0 mt-1">Rp {{ number_format($summary['sisa_periode_ini'], 0, ',', '.') }}</div>
                    </div>
                </div>
                <div class="col-12 col-md-4">
                    <div class="kp-kpi-card py-3" style="{{ $summary['sisa_periode_sebelumnya'] > 0 ? 'border-color: rgba(220,38,38,0.45);' : '' }}">
                        <div class="kp-kpi-label">Sisa Periode Sebelumnya</div>
                        <div class="h4 fw-bold font-mono-tabular mb-0 mt-1 {{ $summary['sisa_periode_sebelumnya'] > 0 ? 'text-danger' : '' }}">
                            Rp {{ number_format($summary['sisa_periode_sebelumnya'], 0, ',', '.') }}
                        </div>
                        @if($summary['periode_tertua_menunggak'])
                            <div class="small text-danger mt-1" style="font-size: 0.72rem;">Tertunggak sejak {{ $summary['periode_tertua_menunggak'] }}</div>
                        @endif
                    </div>
                </div>
                <div class="col-12 col-md-4">
                    <div class="kp-kpi-card py-3" style="border-color: var(--kp-primary-border);">
                        <div class="kp-kpi-label">Total Sisa Belum Disetor</div>
                        <div class="h4 fw-bold font-mono-tabular mb-0 mt-1" style="color: var(--kp-primary);">
                            Rp {{ number_format($summary['total_sisa_belum_disetor'], 0, ',', '.') }}
                        </div>
                    </div>
                </div>
            </div>

            {{-- Permohonan Pembatalan Salah Input Bayar dari Cater ini (jika ada) --}}
            @if($pendingPaymentErrors->isNotEmpty())
                <div class="kp-card p-4 mb-3" style="border-color: var(--kp-warning-border);">
                    <h3 class="h6 fw-bold mb-2" style="color: var(--kp-warning);">
                        <i class="fa-solid fa-flag me-1"></i>Laporan Salah Input Bayar Menunggu Verifikasi ({{ $pendingPaymentErrors->count() }})
                    </h3>
                    <div class="d-flex flex-column gap-2">
                        @foreach($pendingPaymentErrors as $err)
                            <div class="kp-sub-box">
                                <div class="d-flex flex-wrap justify-content-between align-items-center gap-2 mb-1">
                                    <span class="fw-bold small font-mono-tabular">
                                        {{ $err->nilai_sebelum['nomor_bukti'] ?? '-' }} &middot; ID {{ $err->nilai_sebelum['nomor_id_pelanggan'] ?? '-' }} ({{ $err->nilai_sebelum['periode'] ?? '-' }})
                                    </span>
                                    <span class="fw-bold small font-mono-tabular">Rp {{ number_format($err->nilai_sebelum['nominal_bayar'] ?? 0, 0, ',', '.') }}</span>
                                </div>
                                <div class="small mb-2" style="color: var(--kp-text-secondary);">Alasan Cater: {{ $err->alasan_koreksi }}</div>
                                @if(!empty($err->nilai_sesudah['rekomendasi_bendahara']))
                                    <div class="small mb-2 px-2 py-1 rounded" style="background: var(--kp-primary-soft); color: var(--kp-primary);">
                                        <i class="fa-solid fa-paper-plane me-1"></i>
                                        Rekomendasi Bendahara (<strong>{{ strtoupper($err->nilai_sesudah['rekomendasi_bendahara']) }}</strong>): {{ $err->nilai_sesudah['catatan_bendahara'] ?? '-' }} &mdash; <em>Menunggu persetujuan Pimpinan (Ketua)</em>.
                                    </div>
                                @endif
                                <form method="POST" action="{{ route('bendahara.koreksi-bayar.resolve', $err) }}" class="d-flex flex-wrap gap-2 align-items-center">
                                    @csrf
                                    <input type="text" name="catatan_bendahara" value="{{ $err->nilai_sesudah['catatan_bendahara'] ?? '' }}" class="form-control kp-input form-control-sm flex-grow-1" placeholder="Catatan verifikasi Bendahara untuk Pimpinan...">
                                    <button type="submit" name="aksi" value="tolak" class="btn btn-kp-outline btn-sm">Rekomendasi Tolak</button>
                                    <button type="submit" name="aksi" value="setujui" class="btn btn-kp-primary btn-sm">Teruskan ke Pimpinan</button>
                                </form>
                            </div>
                        @endforeach
                    </div>
                </div>
            @endif

            {{-- Tabel Buku Besar Kewajiban per Periode (KLIK BARIS BULAN -> Rincian Siapa Sudah & Belum Bayar!) --}}
            <div class="kp-card overflow-hidden mb-3">
                <div class="p-4">
                    <h3 class="h6 fw-bold mb-1">Buku Besar Kewajiban Kas per Periode &mdash; {{ $selectedCater->name }}</h3>
                    <div class="small" style="color: var(--kp-text-muted);">
                        <i class="fa-regular fa-hand-pointer me-1" style="color: var(--kp-primary);"></i>
                        <strong>Klik salah satu baris bulan</strong> untuk melihat daftar pelanggan yang sudah bayar ke Cater, belum bayar, dan lunas lewat kanal lain.
                    </div>
                </div>
                <div class="table-responsive">
                    <table class="kp-table">
                        <thead>
                            <tr>
                                <th>Periode</th>
                                <th class="text-end">Diterima Cater</th>
                                <th class="text-end">Sudah Disetor</th>
                                <th class="text-end">Sisa Kewajiban</th>
                                <th>Status</th>
                                <th class="text-end"></th>
                            </tr>
                        </thead>
                        <tbody>
                            @forelse($summary['rincian_per_periode'] as $pRow)
                                @php
                                    $pBadge = match($pRow['status']) {
                                        'lunas' => ['kp-pill-success', 'Lunas / Masuk Kas'],
                                        'parsial' => ['kp-pill-warning', 'Sebagian (Menunggak)'],
                                        default => ['kp-pill-danger', 'Belum Disetor'],
                                    };
                                @endphp
                                <tr class="kp-row-clickable" data-href="{{ route('bendahara.setoran.periode', ['cater' => $selectedCater->id, 'periode' => $pRow['periode']]) }}">
                                    <td>
                                        <span class="font-mono-tabular fw-bold">{{ $pRow['periode'] }}</span>
                                        <span class="small ms-1" style="color: var(--kp-text-muted);">({{ $pRow['jumlah_transaksi'] }} tx)</span>
                                        @if($pRow['is_periode_ini'])
                                            <span class="kp-pill kp-pill-primary ms-1" style="font-size: 0.65rem;">Bulan Ini</span>
                                        @endif
                                    </td>
                                    <td class="text-end font-mono-tabular">Rp {{ number_format($pRow['total_diterima_cater'], 0, ',', '.') }}</td>
                                    <td class="text-end font-mono-tabular text-success">Rp {{ number_format($pRow['total_sudah_disetor'], 0, ',', '.') }}</td>
                                    <td class="text-end font-mono-tabular fw-bold {{ $pRow['sisa_kewajiban'] > 0 ? 'text-danger' : '' }}">
                                        Rp {{ number_format($pRow['sisa_kewajiban'], 0, ',', '.') }}
                                    </td>
                                    <td><span class="kp-pill {{ $pBadge[0] }}">{{ $pBadge[1] }}</span></td>
                                    <td class="text-end" style="color: var(--kp-text-muted);"><i class="fa-solid fa-chevron-right small"></i></td>
                                </tr>
                            @empty
                                <tr><td colspan="6" class="text-center py-4" style="color: var(--kp-text-muted);">Belum ada penerimaan tunai lapangan dari petugas ini.</td></tr>
                            @endforelse
                        </tbody>
                    </table>
                </div>
            </div>

            {{-- Form Verifikasi & Alokasi Setoran Fisik FIFO --}}
            @if($summary['total_sisa_belum_disetor'] > 0)
                @php
                    $oldestUnpaid = collect($summary['rincian_per_periode'])->first(fn ($r) => $r['sisa_kewajiban'] > 0);
                @endphp
                <div class="kp-card p-4 mb-3">
                    <h3 class="h6 fw-bold mb-1">Verifikasi &amp; Terima Uang Fisik (Alokasi Otomatis FIFO)</h3>
                    <p class="small mb-3" style="color: var(--kp-text-muted);">
                        Sistem otomatis mengalokasikan setoran dari periode paling lama dan mendahulukan <strong>tagihan bernominal terkecil</strong> di dalam tiap periode. Jika nominal fisik sebagian/kurang, wajib isi catatan keterangan.
                    </p>
                    <form method="POST" action="{{ route('bendahara.setoran.verify', $selectedCater) }}" id="setoranVerifyForm">
                        @csrf
                        <div class="row g-3 mb-3">
                            <div class="col-12 col-md-6">
                                <label class="form-label small fw-semibold" for="nominal_fisik">Nominal Uang Fisik Diterima (Rp)</label>
                                <input type="number" id="nominal_fisik" name="nominal_fisik" min="1" max="{{ $summary['total_sisa_belum_disetor'] }}"
                                       value="{{ old('nominal_fisik', $summary['total_sisa_belum_disetor']) }}"
                                       class="form-control kp-input font-mono-tabular fw-bold fs-5" required>
                                <div class="d-flex flex-wrap gap-1.5 mt-2">
                                    <button type="button" class="btn btn-kp-outline btn-sm py-0.5 px-2" style="font-size: 0.72rem;"
                                            onclick="setNominalFisik({{ $summary['total_sisa_belum_disetor'] }})">
                                        Isi Pas Semua (Rp {{ number_format($summary['total_sisa_belum_disetor'], 0, ',', '.') }})
                                    </button>
                                    @if($oldestUnpaid && $oldestUnpaid['sisa_kewajiban'] < $summary['total_sisa_belum_disetor'])
                                        <button type="button" class="btn btn-kp-outline btn-sm py-0.5 px-2" style="font-size: 0.72rem;"
                                                onclick="setNominalFisik({{ $oldestUnpaid['sisa_kewajiban'] }})">
                                            Tutup {{ $oldestUnpaid['periode'] }} (Rp {{ number_format($oldestUnpaid['sisa_kewajiban'], 0, ',', '.') }})
                                        </button>
                                    @endif
                                </div>
                            </div>
                            <div class="col-12 col-md-6">
                                <label class="form-label small fw-semibold">Status Kecocokan &amp; Simulasi FIFO</label>
                                <div id="fifoPreviewBox" class="kp-sub-box small"></div>
                            </div>
                        </div>

                        <div class="mb-3">
                            <label class="form-label small fw-semibold" for="catatan_setoran">Catatan Serah Terima <span id="catatanReqBadge" class="text-danger d-none">* Wajib untuk setoran sebagian</span></label>
                            <textarea id="catatan_setoran" name="catatan" rows="2" class="form-control kp-input" placeholder="Catatan serah terima atau alasan sisa belum disetor...">{{ old('catatan') }}</textarea>
                        </div>

                        <div class="d-flex justify-content-end">
                            <button type="button" id="btnOpenDepositConfirm" class="btn btn-kp-primary px-4">
                                <i class="fa-regular fa-circle-check me-1"></i>Konfirmasi Masuk Kas
                            </button>
                        </div>
                    </form>
                </div>
            @endif

            {{-- Riwayat Setoran Lintas Periode --}}
            <div class="kp-card overflow-hidden">
                <div class="p-4">
                    <h3 class="h6 fw-bold mb-0">Riwayat Setoran &amp; Alokasi FIFO &mdash; {{ $selectedCater->name }}</h3>
                </div>
                <div class="table-responsive">
                    <table class="kp-table">
                        <thead>
                            <tr>
                                <th>Kode &amp; Tanggal</th>
                                <th>Alokasi Periode</th>
                                <th class="text-end">Uang Fisik Masuk</th>
                                <th class="text-end">Sisa Sesudah</th>
                                <th>Status</th>
                                <th class="text-end">Koreksi</th>
                            </tr>
                        </thead>
                        <tbody>
                            @forelse($riwayatSetoran as $st)
                                <tr>
                                    <td>
                                        <div class="font-mono-tabular fw-bold small">{{ $st->kode_setoran }}</div>
                                        <div style="font-size: 0.72rem; color: var(--kp-text-muted);">
                                            {{ $st->tanggal_serah_terima?->format('d M Y, H:i') }} WIB &middot; {{ $st->bendahara?->name ?? 'Bendahara' }}
                                        </div>
                                        @if($st->catatan)
                                            <div style="font-size: 0.72rem; color: var(--kp-text-secondary);">{{ $st->catatan }}</div>
                                        @endif
                                    </td>
                                    <td>
                                        <div class="d-flex flex-wrap gap-1">
                                            @foreach($st->alokasi as $al)
                                                <span class="kp-pill {{ $al->status_periode_sesudah === 'lunas' ? 'kp-pill-success' : 'kp-pill-warning' }} font-mono-tabular" style="font-size: 0.68rem;">
                                                    {{ $al->periode }}: Rp {{ number_format($al->nominal_dialokasikan, 0, ',', '.') }} ({{ $al->status_periode_sesudah === 'parsial' ? 'sebagian' : $al->status_periode_sesudah }})
                                                </span>
                                            @endforeach
                                        </div>
                                    </td>
                                    <td class="text-end font-mono-tabular fw-bold text-success">Rp {{ number_format($st->total_nominal_fisik, 0, ',', '.') }}</td>
                                    <td class="text-end font-mono-tabular">Rp {{ number_format($st->sisa_sesudah_setor, 0, ',', '.') }}</td>
                                    <td>
                                        <span class="kp-pill {{ $st->status === 'masuk_kas' ? 'kp-pill-success' : ($st->status === 'dibatalkan' ? 'kp-pill-danger' : 'kp-pill-warning') }}">
                                            {{ $st->status === 'masuk_kas' ? 'Masuk Kas' : ($st->status === 'parsial' ? 'Sebagian' : ucfirst($st->status)) }}
                                        </span>
                                    </td>
                                    <td class="text-end">
                                        @if($st->status !== 'dibatalkan')
                                            <button type="button" class="btn btn-kp-outline btn-sm py-0.5 px-2" style="font-size: 0.72rem;"
                                                    data-void-setoran="{{ json_encode([
                                                        'kode' => $st->kode_setoran,
                                                        'nominal' => (int) $st->total_nominal_fisik,
                                                        'url' => route('bendahara.setoran.report-error', $st),
                                                    ]) }}">
                                                Salah Input
                                            </button>
                                        @endif
                                    </td>
                                </tr>
                            @empty
                                <tr><td colspan="6" class="text-center py-4" style="color: var(--kp-text-muted);">Belum ada riwayat setoran dari petugas ini.</td></tr>
                            @endforelse
                        </tbody>
                    </table>
                </div>
            </div>
        @endif
    </div>
</div>
@endsection

@if($selectedCater)
@push('modals')
    @if($summary && $summary['total_sisa_belum_disetor'] > 0)
        {{-- Modal Konfirmasi 2-Langkah Anti Salah Ketik Nominal Setoran --}}
        <div class="modal fade" id="confirmDepositModal" tabindex="-1" aria-hidden="true">
            <div class="modal-dialog modal-dialog-centered">
                <div class="modal-content p-3">
                    <div class="modal-header border-0 pb-2">
                        <h5 class="modal-title fw-bold">Konfirmasi Penerimaan Uang Fisik</h5>
                        <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
                    </div>
                    <div class="modal-body pt-1">
                        <div class="kp-sub-box mb-3 text-center">
                            <div class="small" style="color: var(--kp-text-muted);">Nominal Fisik dari <strong>{{ $selectedCater->name }}</strong></div>
                            <div id="cdModalAmount" class="h3 fw-bold font-mono-tabular my-1" style="color: var(--kp-primary);">Rp 0</div>
                            <div id="cdModalAlloc" class="small text-start mt-2 pt-2 border-top" style="border-color: var(--kp-border) !important;"></div>
                        </div>
                        <div class="form-check mb-2">
                            <input class="form-check-input" type="checkbox" id="cdConfirmCheck">
                            <label class="form-check-label small fw-semibold" for="cdConfirmCheck">
                                Saya memastikan uang fisik telah dihitung sesuai nominal di atas (setoran tidak dapat dihapus sepihak setelah disimpan).
                            </label>
                        </div>
                    </div>
                    <div class="modal-footer border-0">
                        <button type="button" class="btn btn-kp-outline" data-bs-dismiss="modal">Periksa Ulang</button>
                        <button type="button" id="btnSubmitDepositConfirmed" class="btn btn-kp-primary" disabled>
                            Ya, Simpan Masuk Kas
                        </button>
                    </div>
                </div>
            </div>
        </div>
    @endif

    {{-- Modal Pengajuan Pembatalan / Koreksi Setoran ke Pimpinan --}}
    <div class="modal fade" id="voidSetoranModal" tabindex="-1" aria-hidden="true">
        <div class="modal-dialog modal-dialog-centered">
            <div class="modal-content p-3">
                <form method="POST" id="voidSetoranForm">
                    @csrf
                    <div class="modal-header border-0 pb-2">
                        <div>
                            <h5 class="modal-title fw-bold mb-0">Ajukan Koreksi / Pembatalan Setoran</h5>
                            <div class="small font-mono-tabular" id="vsKode" style="color: var(--kp-primary);">—</div>
                        </div>
                        <button type="button" class="btn-close" data-bs-dismiss="modal"></button>
                    </div>
                    <div class="modal-body pt-1">
                        <div class="kp-banner-warning py-2 px-3 small mb-3">
                            <i class="fa-solid fa-shield-halved me-1"></i>
                            Demi kontrol anti-fraud, Bendahara tidak dapat menghapus setoran secara langsung. Pengajuan akan dikirim ke <strong>Pimpinan (Ketua)</strong> untuk persetujuan rollback berjejak audit.
                        </div>
                        <div class="mb-3">
                            <label class="form-label small fw-semibold" for="vsNominalBenar">Usulan Nominal Fisik Sebenarnya (Opsional, Rp)</label>
                            <input type="number" id="vsNominalBenar" name="nominal_benar" min="0" class="form-control kp-input font-mono-tabular" placeholder="Contoh: 1000000">
                        </div>
                        <div>
                            <label class="form-label small fw-semibold" for="vsAlasan">Alasan Salah Input *</label>
                            <textarea id="vsAlasan" name="alasan_koreksi" rows="3" class="form-control kp-input" placeholder="Jelaskan kesalahan input nominal setoran..." required></textarea>
                        </div>
                    </div>
                    <div class="modal-footer border-0">
                        <button type="button" class="btn btn-kp-outline" data-bs-dismiss="modal">Batal</button>
                        <button type="submit" class="btn btn-kp-primary">Kirim ke Pimpinan</button>
                    </div>
                </form>
            </div>
        </div>
    </div>
@endpush
@endif

@if($selectedCater && $summary && $summary['total_sisa_belum_disetor'] > 0)
@push('scripts')
<script>
(function () {
    var periods = @json(collect($summary['rincian_per_periode'])->filter(fn ($r) => $r['sisa_kewajiban'] > 0)->values());
    var totalSisa = {{ (int) $summary['total_sisa_belum_disetor'] }};
    var inputEl = document.getElementById('nominal_fisik');
    var boxEl = document.getElementById('fifoPreviewBox');
    var reqBadge = document.getElementById('catatanReqBadge');
    var catatanEl = document.getElementById('catatan_setoran');

    function rp(n) { return 'Rp ' + Number(n || 0).toLocaleString('id-ID'); }

    function renderPreview() {
        var val = parseInt(inputEl.value || '0', 10);
        if (isNaN(val) || val <= 0) {
            boxEl.innerHTML = '<span class="text-muted">Masukkan nominal uang fisik diterima.</span>';
            return;
        }
        if (val > totalSisa) {
            boxEl.innerHTML = '<div class="text-danger fw-bold"><i class="fa-solid fa-triangle-exclamation me-1"></i>Melebihi catatan sistem ' + rp(val - totalSisa) + '!</div>' +
                '<div style="font-size:0.75rem;">Minta petugas menekan Sync di aplikasi Android terlebih dahulu.</div>';
            return;
        }

        var rem = val;
        var lines = [];
        periods.forEach(function (p) {
            if (rem <= 0) return;
            var take = Math.min(rem, p.sisa_kewajiban);
            var left = p.sisa_kewajiban - take;
            lines.push('<div class="d-flex justify-content-between font-mono-tabular" style="font-size:0.76rem;">' +
                '<span>' + p.periode + ' (' + (left === 0 ? 'Lunas' : 'Sebagian, sisa ' + rp(left)) + ')</span>' +
                '<strong>' + rp(take) + '</strong></div>');
            rem -= take;
        });

        var diff = totalSisa - val;
        var header = diff === 0
            ? '<div class="fw-bold text-success mb-1"><i class="fa-solid fa-circle-check me-1"></i>Cocok Penuh (Selisih Rp 0)</div>'
            : '<div class="fw-bold mb-1" style="color: var(--kp-warning);"><i class="fa-solid fa-clock me-1"></i>Setoran Sebagian (Sisa sesudah: ' + rp(diff) + ')</div>';

        boxEl.innerHTML = header + lines.join('');
        if (reqBadge && catatanEl) {
            reqBadge.classList.toggle('d-none', diff === 0);
            catatanEl.required = diff > 0;
        }
    }

    window.setNominalFisik = function (amt) {
        inputEl.value = amt;
        renderPreview();
    };

    inputEl?.addEventListener('input', renderPreview);
    renderPreview();

    // Konfirmasi 2-Langkah sebelum submit setoran
    var formVerify = document.getElementById('setoranVerifyForm');
    var btnOpenConfirm = document.getElementById('btnOpenDepositConfirm');
    var confirmModalEl = document.getElementById('confirmDepositModal');
    var chkConfirm = document.getElementById('cdConfirmCheck');
    var btnDoSubmit = document.getElementById('btnSubmitDepositConfirmed');

    btnOpenConfirm?.addEventListener('click', function () {
        if (!formVerify.reportValidity()) return;
        var val = parseInt(inputEl.value || '0', 10);
        if (isNaN(val) || val <= 0 || val > totalSisa) {
            renderPreview();
            return;
        }
        document.getElementById('cdModalAmount').textContent = rp(val);
        document.getElementById('cdModalAlloc').innerHTML = boxEl.innerHTML;
        if (chkConfirm) chkConfirm.checked = false;
        if (btnDoSubmit) btnDoSubmit.disabled = true;
        if (confirmModalEl && window.bootstrap) {
            window.bootstrap.Modal.getOrCreateInstance(confirmModalEl).show();
        }
    });

    chkConfirm?.addEventListener('change', function () {
        if (btnDoSubmit) btnDoSubmit.disabled = !chkConfirm.checked;
    });

    btnDoSubmit?.addEventListener('click', function () {
        formVerify.submit();
    });
})();
</script>
@endpush
@endif

@push('scripts')
<script>
(function () {
    var voidModalEl = document.getElementById('voidSetoranModal');
    var voidForm = document.getElementById('voidSetoranForm');
    document.addEventListener('click', function (e) {
        var btn = e.target.closest('button[data-void-setoran]');
        if (!btn || !voidModalEl || !window.bootstrap) return;
        try {
            var d = JSON.parse(btn.dataset.voidSetoran);
            voidForm.action = d.url;
            document.getElementById('vsKode').textContent = d.kode + ' • Tercatat Rp ' + Number(d.nominal || 0).toLocaleString('id-ID');
            window.bootstrap.Modal.getOrCreateInstance(voidModalEl).show();
        } catch (_) {}
    });
})();
</script>
@endpush
