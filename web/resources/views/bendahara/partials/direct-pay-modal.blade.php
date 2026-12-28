{{-- Modal Catat Pembayaran Tunai Langsung di Kantor Bendahara (100% Persis Mockup 5) --}}
<div class="modal fade" id="directPayModal" tabindex="-1" aria-hidden="true">
    <div class="modal-dialog modal-dialog-centered">
        <div class="modal-content is-water-success p-3">
            <form method="POST" id="directPayForm">
                @csrf
                <div class="modal-header border-0 pb-2">
                    <div>
                        <h5 class="modal-title fw-bold mb-0">Catat Pembayaran Tunai Langsung</h5>
                        <div class="small" style="color: var(--kp-text-muted);">Pembayaran pelanggan langsung di kantor Bendahara</div>
                    </div>
                    <button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Tutup"></button>
                </div>
                <div class="modal-body pt-1">
                    <div class="kp-sub-box mb-3">
                        <div class="fw-bold small" id="dpIdNama">—</div>
                        <div class="small mt-1" style="color: var(--kp-text-secondary);" id="dpPeriode">Periode Tagihan: —</div>
                        <div class="small" style="color: var(--kp-text-muted);" id="dpRincian">—</div>
                        <div class="fw-bold fs-5 font-mono-tabular mt-2" id="dpTotalLabel">Total Tagihan: Rp 0</div>
                    </div>
                    <div class="mb-3">
                        <label class="form-label small fw-semibold">Nominal Tunai Diterima</label>
                        <input type="text" id="dpNominalDisplay" class="form-control kp-input font-mono-tabular fw-bold" readonly>
                    </div>
                    <div class="mb-3">
                        <label class="form-label small fw-semibold" for="dpTanggal">Tanggal Pembayaran</label>
                        <input type="date" id="dpTanggal" name="tanggal_bayar" value="{{ now()->toDateString() }}" class="form-control kp-input" required>
                    </div>
                    <div class="mb-3">
                        <label class="form-label small fw-semibold" for="dpCatatan">Catatan (Opsional)</label>
                        <input type="text" id="dpCatatan" name="catatan" class="form-control kp-input" placeholder="Pelunasan tagihan langsung di kantor Bendahara...">
                    </div>
                    <div class="p-2.5 rounded-3 small d-flex align-items-center gap-2" style="background: var(--kp-success-soft); color: var(--kp-success);">
                        <i class="fa-solid fa-circle-info"></i>
                        <span>Pembayaran langsung di Bendahara otomatis berstatus <strong>Lunas &amp; Masuk Kas</strong>.</span>
                    </div>
                </div>
                <div class="modal-footer border-0">
                    <button type="button" class="btn btn-kp-outline" data-bs-dismiss="modal">Batal</button>
                    <button type="submit" class="btn btn-kp-primary">
                        <i class="fa-solid fa-print me-1"></i>Simpan &amp; Cetak Bukti
                    </button>
                </div>
            </form>
        </div>
    </div>
</div>

@push('scripts')
<script>
(function () {
    var modalEl = document.getElementById('directPayModal');
    var formEl = document.getElementById('directPayForm');

    function openDirectPay(d) {
        if (!modalEl || !window.bootstrap) return;
        formEl.action = d.pay_url;
        document.getElementById('dpIdNama').textContent = d.id_nama || '-';
        document.getElementById('dpPeriode').textContent = 'Periode Tagihan: ' + (d.periode || '-');
        document.getElementById('dpRincian').textContent = 'Rincian: ' + (d.rincian || '-');
        var formatted = 'Rp ' + Number(d.total || 0).toLocaleString('id-ID');
        document.getElementById('dpTotalLabel').textContent = 'Total Tagihan: ' + formatted;
        document.getElementById('dpNominalDisplay').value = formatted;
        window.bootstrap.Modal.getOrCreateInstance(modalEl).show();
    }

    document.addEventListener('click', function (e) {
        var btn = e.target.closest('button[data-open-direct-pay]');
        if (btn) {
            try { openDirectPay(JSON.parse(btn.dataset.openDirectPay)); } catch (_) {}
            return;
        }
        var interactive = e.target.closest('a, button, input, select, textarea, form, [data-no-row-click]');
        if (interactive) return;
        var row = e.target.closest('tr[data-open-direct-pay]');
        if (row) {
            try { openDirectPay(JSON.parse(row.dataset.openDirectPay)); } catch (_) {}
        }
    });
})();
</script>
@endpush
