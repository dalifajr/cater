import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../core/services/billing_calculator.dart';
import '../../core/services/photo_service.dart';
import '../../core/theme/m3_theme.dart';
import '../../data/models/cater_models.dart';
import '../providers/cater_providers.dart';

class MeterReadingScreen extends ConsumerStatefulWidget {
  final CustomerItem customer;

  const MeterReadingScreen({super.key, required this.customer});

  @override
  ConsumerState<MeterReadingScreen> createState() => _MeterReadingScreenState();
}

class _MeterReadingScreenState extends ConsumerState<MeterReadingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _stanController = TextEditingController();
  final _catatanController = TextEditingController();

  CapturedMeterPhoto? _photo;
  String _tipePembacaan = 'normal';
  bool _isSubmitting = false;
  BillingCalculation? _savedBill;
  String? _savedStatusNote;

  @override
  void dispose() {
    _stanController.dispose();
    _catatanController.dispose();
    super.dispose();
  }

  TarifAktif _resolveTarif() {
    final found = ref.read(caterDataProvider).tarifForGolongan(widget.customer.golonganId);
    return found ??
        TarifAktif(
          golonganId: widget.customer.golonganId,
          kodeGolongan: 'RT',
          namaGolongan: widget.customer.namaGolongan,
          tarifPerM3: 2500,
          biayaAbodemen: 5000,
          biayaAdmin: 0,
          subsidi: 0,
        );
  }

  int? get _parsedStanKini => int.tryParse(_stanController.text.trim());

  bool get _isDecreased {
    final val = _parsedStanKini;
    return val != null &&
        BillingCalculator.isMeterDecreased(stanLalu: widget.customer.stanLalu, stanKini: val);
  }

  BillingCalculation? get _previewCalc {
    final val = _parsedStanKini;
    if (val == null) return null;
    final tarif = _resolveTarif();
    return BillingCalculator.calculate(
      stanLalu: widget.customer.stanLalu,
      stanKini: val,
      tarifPerM3: tarif.tarifPerM3,
      biayaAbodemen: tarif.biayaAbodemen,
      biayaAdmin: tarif.biayaAdmin,
      subsidi: tarif.subsidi,
      tipePembacaan: _tipePembacaan,
    );
  }

  Future<void> _capturePhoto({bool fromGallery = false}) async {
    final photo = await ref.read(photoServiceProvider).captureMeterPhoto(fromGallery: fromGallery);
    if (photo != null && mounted) {
      setState(() => _photo = photo);
    }
  }

  Future<void> _submitReading() async {
    if (!_formKey.currentState!.validate()) return;
    if (_photo == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ambil foto meter air terlebih dahulu sebagai bukti pelaporan.')),
      );
      return;
    }

    final stanKini = _parsedStanKini!;
    if (_isDecreased && _tipePembacaan == 'normal') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Stan kini lebih kecil dari stan lalu! Pilih Pergantian Meter atau Pengecualian beserta alasannya.'),
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    final submissionId = const Uuid().v4();
    final dataState = ref.read(caterDataProvider);
    final api = ref.read(apiClientProvider);
    final calc = _previewCalc!;

    try {
      // 1. Kirim JSON catatan meter terlebih dahulu (ringan & idempotent via UUID)
      final res = await api.submitReading(
        clientSubmissionId: submissionId,
        pelangganId: widget.customer.id,
        periode: dataState.periode,
        stanKini: stanKini,
        tipePembacaan: _tipePembacaan,
        catatanPengecualian: _catatanController.text,
      );

      final resData = Map<String, dynamic>.from(res['data'] as Map);
      final readingId = (resData['reading']['id'] as num).toInt();

      // 2. Unggah foto meter terpisah (Proposal Bab 2.8.6)
      String photoNote = 'Data & foto meter tersinkron ke server.';
      try {
        await api.uploadReadingPhoto(
          readingId: readingId,
          bytes: _photo!.bytes,
          filename: _photo!.filename,
        );
      } catch (_) {
        photoNote = 'Angka meter tersimpan di server, foto akan dikirim ulang saat sinyal stabil.';
      }

      await ref
          .read(caterDataProvider.notifier)
          .markCustomerRecordedLocally(widget.customer.id, stanKini);

      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _savedBill = calc;
        _savedStatusNote = photoNote;
      });
    } catch (_) {
      // Simpan ke antrean lokal sementara (mode offline) dengan status jujur "Menunggu Sinkronisasi"
      await ref.read(caterDataProvider.notifier).enqueueOfflineReading(
            PendingReadingItem(
              clientSubmissionId: submissionId,
              pelangganId: widget.customer.id,
              nomorIdPelanggan: widget.customer.nomorIdPelanggan,
              namaPelanggan: widget.customer.namaLengkap,
              periode: dataState.periode,
              stanLalu: widget.customer.stanLalu,
              stanKini: stanKini,
              tipePembacaan: _tipePembacaan,
              catatanPengecualian: _catatanController.text.trim(),
              dataSyncStatus: 'pending',
              photoSyncStatus: 'pending',
            ),
          );

      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _savedBill = calc;
        _savedStatusNote = 'Tersimpan sementara lokal (Offline) — menunggu sinkronisasi ke server.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tarif = _resolveTarif();
    final calc = _previewCalc;
    final auth = ref.watch(caterAuthProvider);
    final periode = ref.watch(caterDataProvider).periode;

    return Scaffold(
      appBar: AppBar(title: Text('Catat Meter • ${widget.customer.nomorIdPelanggan}')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            // Info Pelanggan
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          widget.customer.nomorIdPelanggan,
                          style: M3Theme.monoStyle(context, fontSize: 16, color: scheme.primary),
                        ),
                        Text(
                          widget.customer.namaGolongan,
                          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.customer.namaLengkap,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                    Text(
                      widget.customer.alamat,
                      style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                    ),
                    const Divider(height: 22),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Stan Bulan Lalu'),
                        Text(
                          '${widget.customer.stanLalu} m³',
                          style: M3Theme.monoStyle(context, fontSize: 15),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Panel Foto Bukti Meter (Tanpa OCR — Kompresi Otomatis <= 250 KB)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Foto Bukti Meter Air', style: TextStyle(fontWeight: FontWeight.w600)),
                        if (_photo != null)
                          Text(
                            '${_photo!.sizeKb} KB (terkompresi)',
                            style: M3Theme.monoStyle(context, fontSize: 12, color: scheme.tertiary),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (_photo != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.memory(
                          _photo!.bytes,
                          height: 190,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        ),
                      )
                    else
                      Container(
                        height: 130,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.camera_alt_outlined, size: 36, color: scheme.onSurfaceVariant),
                            const SizedBox(height: 6),
                            Text(
                              'Ambil foto angka meter untuk pelaporan & portal pelanggan',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonalIcon(
                            onPressed: _savedBill != null ? null : () => _capturePhoto(),
                            icon: const Icon(Icons.camera_alt_rounded),
                            label: Text(_photo == null ? 'Ambil Foto' : 'Foto Ulang'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          onPressed: _savedBill != null ? null : () => _capturePhoto(fromGallery: true),
                          icon: const Icon(Icons.photo_library_outlined),
                          label: const Text('Galeri'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Input Angka Stan Kini
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Angka Stan Meter Kini (m³)', style: TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: _stanController,
                      enabled: _savedBill == null,
                      keyboardType: TextInputType.number,
                      style: M3Theme.monoStyle(context, fontSize: 22),
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        hintText: 'Masukkan angka meter...',
                        suffixText: 'm³',
                      ),
                      validator: (v) {
                        final parsed = int.tryParse((v ?? '').trim());
                        if (parsed == null || parsed < 0) {
                          return 'Masukkan angka meter bulat yang valid';
                        }
                        return null;
                      },
                    ),
                    if (_isDecreased) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: scheme.errorContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Perhatian: Stan kini lebih kecil dari stan lalu (${widget.customer.stanLalu} m³).',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                color: scheme.onErrorContainer,
                              ),
                            ),
                            const SizedBox(height: 8),
                            DropdownButtonFormField<String>(
                              initialValue: _tipePembacaan,
                              decoration: const InputDecoration(labelText: 'Jenis Pengecualian'),
                              items: const [
                                DropdownMenuItem(value: 'normal', child: Text('Normal (Ditolak jika turun)')),
                                DropdownMenuItem(value: 'pergantian_meter', child: Text('Pergantian Meter Baru')),
                                DropdownMenuItem(value: 'pengecualian', child: Text('Pengecualian / Meter Rusak')),
                              ],
                              onChanged: (v) => setState(() => _tipePembacaan = v ?? 'normal'),
                            ),
                            const SizedBox(height: 8),
                            TextFormField(
                              controller: _catatanController,
                              maxLines: 2,
                              decoration: const InputDecoration(
                                labelText: 'Alasan Wajib',
                                hintText: 'Jelaskan alasan angka meter turun...',
                              ),
                              validator: (v) {
                                if (_isDecreased && _tipePembacaan != 'normal' && (v == null || v.trim().isEmpty)) {
                                  return 'Alasan wajib diisi';
                                }
                                return null;
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            if (calc != null) ...[
              const SizedBox(height: 14),
              Card(
                color: scheme.surfaceContainerLow,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Rincian Tagihan Bulan Berjalan', style: TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 10),
                      _billRow(context, 'Pemakaian Air', '${calc.pemakaianM3} m³ × ${BillingCalculator.formatRupiah(tarif.tarifPerM3)}'),
                      _billRow(context, 'Biaya Pemakaian', BillingCalculator.formatRupiah(calc.biayaPemakaian)),
                      _billRow(context, 'Biaya Tetap (Abodemen)', BillingCalculator.formatRupiah(calc.biayaAbodemen)),
                      const Divider(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('TOTAL TAGIHAN', style: TextStyle(fontWeight: FontWeight.w700)),
                          Text(
                            BillingCalculator.formatRupiah(calc.totalTagihan),
                            style: M3Theme.monoStyle(context, fontSize: 18, color: scheme.primary),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],

            const SizedBox(height: 18),
            if (_savedBill == null)
              FilledButton.icon(
                onPressed: _isSubmitting ? null : _submitReading,
                icon: _isSubmitting
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.save_rounded),
                label: const Text('Simpan Stan & Terbitkan Tagihan'),
              )
            else ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: scheme.tertiaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  _savedStatusNote ?? 'Berhasil disimpan.',
                  style: TextStyle(color: scheme.onTertiaryContainer, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.tonalIcon(
                onPressed: () {
                  final receipt = ref.read(printerServiceProvider).buildReceiptText(
                        nomorIdPelanggan: widget.customer.nomorIdPelanggan,
                        namaPelanggan: widget.customer.namaLengkap,
                        periode: periode,
                        stanLalu: widget.customer.stanLalu,
                        stanKini: _parsedStanKini ?? widget.customer.stanLalu,
                        pemakaianM3: _savedBill!.pemakaianM3,
                        biayaPemakaian: _savedBill!.biayaPemakaian,
                        biayaAbodemen: _savedBill!.biayaAbodemen,
                        totalTagihan: _savedBill!.totalTagihan,
                        statusTagihan: 'BELUM BAYAR',
                        namaCater: auth.user?.name ?? 'Cater',
                      );
                  ref.read(printerServiceProvider).printOrSimulate(context, receiptText: receipt);
                },
                icon: const Icon(Icons.print_rounded),
                label: const Text('Cetak Struk Thermal / Pratinjau'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _billRow(BuildContext context, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 13)),
          Text(value, style: M3Theme.monoStyle(context, fontSize: 13, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}
