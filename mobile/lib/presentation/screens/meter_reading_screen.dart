import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../core/network/api_client.dart';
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
  bool _isReportingError = false;
  BillingCalculation? _savedBill;
  String? _savedStatusNote;
  String? _submitError;

  @override
  void dispose() {
    _stanController.dispose();
    _catatanController.dispose();
    super.dispose();
  }

  /// Selalu baca versi customer terbaru dari provider agar status terkunci real-time.
  CustomerItem _currentCustomer(CaterDataState data) {
    for (final c in data.customers) {
      if (c.id == widget.customer.id) return c;
    }
    return widget.customer;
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

  Future<void> _openReportErrorDialog(CustomerItem customer, RecordedReadingSummary rec) async {
    if (rec.readingId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sinkronkan data terlebih dahulu sebelum melaporkan salah catat.')),
      );
      return;
    }

    final alasanCtrl = TextEditingController();
    final usulanCtrl = TextEditingController();
    final dialogFormKey = GlobalKey<FormState>();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        return AlertDialog(
          icon: Icon(Icons.flag_rounded, color: scheme.error),
          title: const Text('Laporkan Salah Catat'),
          content: Form(
            key: dialogFormKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Notifikasi akan langsung dikirim ke Admin Tata Usaha untuk verifikasi & koreksi stan meter ${customer.nomorIdPelanggan}.',
                  style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: usulanCtrl,
                  keyboardType: TextInputType.number,
                  style: TextStyle(color: scheme.onSurface),
                  decoration: const InputDecoration(
                    labelText: 'Usulan Stan Benar (opsional)',
                    hintText: 'Contoh: 108',
                    suffixText: 'm³',
                  ),
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: alasanCtrl,
                  maxLines: 3,
                  style: TextStyle(color: scheme.onSurface),
                  decoration: const InputDecoration(
                    labelText: 'Alasan Salah Catat *',
                    hintText: 'Jelaskan angka yang salah dibaca...',
                  ),
                  validator: (v) {
                    if (v == null || v.trim().length < 5) {
                      return 'Alasan minimal 5 karakter';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () {
                if (dialogFormKey.currentState!.validate()) {
                  Navigator.of(ctx).pop(true);
                }
              },
              child: const Text('Kirim ke Admin'),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) {
      alasanCtrl.dispose();
      usulanCtrl.dispose();
      return;
    }

    final alasan = alasanCtrl.text.trim();
    final usulan = int.tryParse(usulanCtrl.text.trim());
    alasanCtrl.dispose();
    usulanCtrl.dispose();

    setState(() => _isReportingError = true);
    try {
      await ref.read(caterDataProvider.notifier).reportMisread(
            pelangganId: customer.id,
            readingId: rec.readingId!,
            alasanKoreksi: alasan,
            stanUsulan: usulan,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Laporan salah catat berhasil dikirim ke Admin.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Gagal mengirim laporan: $e')),
      );
    } finally {
      if (mounted) setState(() => _isReportingError = false);
    }
  }

  Future<void> _submitReading(CustomerItem customer) async {
    if (customer.sudahDicatatPeriodeIni) return;
    final dataState = ref.read(caterDataProvider);
    if (!dataState.isPeriodeOpen) {
      setState(() {
        _submitError = 'Periode pencatatan ${dataState.periode} sedang ditutup oleh Admin.';
      });
      return;
    }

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

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });

    final submissionId = const Uuid().v4();
    final api = ref.read(apiClientProvider);
    final calc = _previewCalc!;

    try {
      // 1. Kirim JSON catatan meter terlebih dahulu (ringan & idempotent via UUID)
      final res = await api.submitReading(
        clientSubmissionId: submissionId,
        pelangganId: customer.id,
        periode: dataState.periode,
        stanKini: stanKini,
        tipePembacaan: _tipePembacaan,
        catatanPengecualian: _catatanController.text,
      );

      final resData = Map<String, dynamic>.from(res['data'] as Map);
      final readingId = (resData['reading']['id'] as num).toInt();

      // 2. Unggah foto meter terpisah (Proposal Bab 2.8.6)
      String photoNote = 'Data & foto meter tersinkron ke server. Catatan periode ini sekarang terkunci.';
      String? uploadedPhotoUrl;
      try {
        final photoRes = await api.uploadReadingPhoto(
          readingId: readingId,
          bytes: _photo!.bytes,
          filename: _photo!.filename,
        );
        final pData = photoRes['data'];
        if (pData is Map && pData['photo_url'] != null) {
          uploadedPhotoUrl = pData['photo_url'].toString();
        }
      } catch (_) {
        photoNote = 'Angka meter tersimpan di server, foto akan dikirim ulang saat sinyal stabil.';
      }

      final recordedSummary = RecordedReadingSummary(
        readingId: readingId,
        stanLalu: customer.stanLalu,
        stanKini: stanKini,
        pemakaianM3: calc.pemakaianM3,
        biayaPemakaian: calc.biayaPemakaian,
        biayaAbodemen: calc.biayaAbodemen,
        totalTagihan: calc.totalTagihan,
        statusTagihan: 'belum_bayar',
        tanggalBaca: DateTime.now().toIso8601String(),
        photoUrl: uploadedPhotoUrl,
      );

      await ref.read(caterDataProvider.notifier).markCustomerRecordedLocally(
            customer.id,
            stanKini,
            summary: recordedSummary,
          );

      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _savedBill = calc;
        _savedStatusNote = photoNote;
      });
    } on ApiException catch (e) {
      // Error 4xx/5xx dari server (misal 422 sudah dicatat / periode ditutup) JANGAN masuk antrean offline!
      if (e.statusCode != null) {
        if (e.statusCode == 422) {
          // Segarkan state dari server agar status terkunci / periode langsung sinkron
          ref.read(caterDataProvider.notifier).pullFromServer();
        }
        if (!mounted) return;
        setState(() {
          _isSubmitting = false;
          _submitError = e.message;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.message)),
        );
        return;
      }

      // statusCode == null -> benar-benar tidak ada koneksi / timeout -> simpan ke antrean offline
      await _saveOfflineFallback(customer, submissionId, dataState.periode, stanKini, calc);
    } catch (_) {
      await _saveOfflineFallback(customer, submissionId, dataState.periode, stanKini, calc);
    }
  }

  Future<void> _saveOfflineFallback(
    CustomerItem customer,
    String submissionId,
    String periode,
    int stanKini,
    BillingCalculation calc,
  ) async {
    final summary = RecordedReadingSummary(
      stanLalu: customer.stanLalu,
      stanKini: stanKini,
      pemakaianM3: calc.pemakaianM3,
      biayaPemakaian: calc.biayaPemakaian,
      biayaAbodemen: calc.biayaAbodemen,
      totalTagihan: calc.totalTagihan,
      statusTagihan: 'belum_bayar',
      tanggalBaca: DateTime.now().toIso8601String(),
    );

    await ref.read(caterDataProvider.notifier).enqueueOfflineReading(
          PendingReadingItem(
            clientSubmissionId: submissionId,
            pelangganId: customer.id,
            nomorIdPelanggan: customer.nomorIdPelanggan,
            namaPelanggan: customer.namaLengkap,
            periode: periode,
            stanLalu: customer.stanLalu,
            stanKini: stanKini,
            tipePembacaan: _tipePembacaan,
            catatanPengecualian: _catatanController.text.trim(),
            dataSyncStatus: 'pending',
            photoSyncStatus: 'pending',
          ),
          summary: summary,
        );

    if (!mounted) return;
    setState(() {
      _isSubmitting = false;
      _savedBill = calc;
      _savedStatusNote = 'Tersimpan sementara lokal (Offline) — menunggu sinkronisasi ke server.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final auth = ref.watch(caterAuthProvider);
    final data = ref.watch(caterDataProvider);
    final customer = _currentCustomer(data);
    final tarif = _resolveTarif();
    final calc = _previewCalc;
    final periode = data.periode;

    final isLockedRecorded = customer.sudahDicatatPeriodeIni;
    final isPeriodeClosed = !data.isPeriodeOpen;

    return Scaffold(
      appBar: AppBar(title: Text('Catat Meter • ${customer.nomorIdPelanggan}')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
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
                          customer.nomorIdPelanggan,
                          style: M3Theme.monoStyle(context, fontSize: 16, color: scheme.primary),
                        ),
                        Text(
                          '${customer.namaGolongan} • $periode',
                          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      customer.namaLengkap,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                    Text(
                      customer.alamat,
                      style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
                    ),
                    const Divider(height: 22),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Stan Bulan Lalu'),
                        Text(
                          '${customer.stanLalu} m³',
                          style: M3Theme.monoStyle(context, fontSize: 15),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),

            // ── MODE TERKUNCI: Pelanggan sudah dicatat pada periode aktif ──
            if (isLockedRecorded) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: scheme.tertiaryContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.lock_rounded, color: scheme.onTertiaryContainer),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Sudah Tercatat & Terkunci ($periode)',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: scheme.onTertiaryContainer,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _savedStatusNote ??
                                'Pelanggan ini sudah dicatat pada periode aktif. Pengubahan angka meter hanya dapat dilakukan melalui mekanisme koreksi Admin dengan persetujuan Pimpinan.',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: scheme.onTertiaryContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (customer.catatanPeriodeIni != null) ...[
                Card(
                  color: scheme.surfaceContainerLow,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Ringkasan Catatan & Tagihan Periode Ini', style: TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 10),
                        _billRow(context, 'Stan Lalu', '${customer.catatanPeriodeIni!.stanLalu} m³'),
                        _billRow(context, 'Stan Kini', '${customer.catatanPeriodeIni!.stanKini} m³'),
                        _billRow(context, 'Pemakaian Air', '${customer.catatanPeriodeIni!.pemakaianM3} m³'),
                        _billRow(context, 'Biaya Pemakaian', BillingCalculator.formatRupiah(customer.catatanPeriodeIni!.biayaPemakaian)),
                        _billRow(context, 'Biaya Tetap (Abodemen)', BillingCalculator.formatRupiah(customer.catatanPeriodeIni!.biayaAbodemen)),
                        const Divider(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('TOTAL TAGIHAN', style: TextStyle(fontWeight: FontWeight.w700)),
                            Text(
                              BillingCalculator.formatRupiah(customer.catatanPeriodeIni!.totalTagihan),
                              style: M3Theme.monoStyle(context, fontSize: 18, color: scheme.primary),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.tonalIcon(
                  onPressed: () {
                    final rec = customer.catatanPeriodeIni!;
                    final receipt = ref.read(printerServiceProvider).buildReceiptText(
                          nomorIdPelanggan: customer.nomorIdPelanggan,
                          namaPelanggan: customer.namaLengkap,
                          periode: periode,
                          stanLalu: rec.stanLalu,
                          stanKini: rec.stanKini,
                          pemakaianM3: rec.pemakaianM3,
                          biayaPemakaian: rec.biayaPemakaian,
                          biayaAbodemen: rec.biayaAbodemen,
                          totalTagihan: rec.totalTagihan,
                          statusTagihan: rec.statusTagihan.toUpperCase().replaceAll('_', ' '),
                          namaCater: auth.user?.name ?? 'Cater',
                        );
                    ref.read(printerServiceProvider).printOrSimulate(context, receiptText: receipt);
                  },
                  icon: const Icon(Icons.print_rounded),
                  label: const Text('Cetak Ulang Struk Thermal / Pratinjau'),
                ),
                const SizedBox(height: 12),

                // ── Laporan Salah Catat -> Notifikasi Langsung ke Admin ──
                if (customer.catatanPeriodeIni!.laporanSalahCatat != null) ...[
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: scheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.flag_rounded, size: 18, color: scheme.onSecondaryContainer),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Laporan Salah Catat (${customer.catatanPeriodeIni!.laporanSalahCatat!.status.toUpperCase()})',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onSecondaryContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Alasan: ${customer.catatanPeriodeIni!.laporanSalahCatat!.alasanKoreksi}',
                          style: TextStyle(fontSize: 12.5, color: scheme.onSecondaryContainer),
                        ),
                        if (customer.catatanPeriodeIni!.laporanSalahCatat!.stanUsulan != null)
                          Text(
                            'Usulan stan benar: ${customer.catatanPeriodeIni!.laporanSalahCatat!.stanUsulan} m³',
                            style: M3Theme.monoStyle(
                              context,
                              fontSize: 12,
                              color: scheme.onSecondaryContainer,
                            ),
                          ),
                        if (customer.catatanPeriodeIni!.laporanSalahCatat!.catatanAdmin != null &&
                            customer.catatanPeriodeIni!.laporanSalahCatat!.catatanAdmin!.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              'Catatan Admin: ${customer.catatanPeriodeIni!.laporanSalahCatat!.catatanAdmin}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: scheme.onSecondaryContainer,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ] else ...[
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: scheme.error,
                      side: BorderSide(color: scheme.error.withValues(alpha: 0.6)),
                    ),
                    onPressed: _isReportingError
                        ? null
                        : () => _openReportErrorDialog(customer, customer.catatanPeriodeIni!),
                    icon: _isReportingError
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.flag_outlined),
                    label: const Text('Laporkan Salah Catat ke Admin'),
                  ),
                ],
              ],
            ]

            // ── MODE PERIODE DITUTUP ADMIN ──
            else if (isPeriodeClosed) ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.lock_clock_rounded, color: scheme.onErrorContainer),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Periode Pencatatan $periode Ditutup',
                            style: TextStyle(fontWeight: FontWeight.w700, color: scheme.onErrorContainer),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Admin menutup pencatatan untuk periode ini. Hubungi Admin Tata Usaha untuk membuka periode atau tekan Sync di Beranda jika periode baru sudah dibuka.',
                            style: TextStyle(fontSize: 12.5, color: scheme.onErrorContainer),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ]

            // ── MODE INPUT AKTIF (Belum Dicatat & Periode Dibuka) ──
            else ...[
              if (_submitError != null) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.error_outline_rounded, color: scheme.onErrorContainer),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _submitError!,
                          style: TextStyle(color: scheme.onErrorContainer, fontWeight: FontWeight.w600, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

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
                                'Perhatian: Stan kini lebih kecil dari stan lalu (${customer.stanLalu} m³).',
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
              FilledButton.icon(
                onPressed: _isSubmitting ? null : () => _submitReading(customer),
                icon: _isSubmitting
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.save_rounded),
                label: const Text('Simpan Stan & Terbitkan Tagihan'),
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
