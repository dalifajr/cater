import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sitirta/core/services/app_update_service.dart';
import 'package:sitirta/core/services/billing_calculator.dart';
import 'package:sitirta/core/services/photo_service.dart';
import 'package:sitirta/core/services/printer_service.dart';
import 'package:sitirta/data/models/cater_models.dart';

void main() {
  group('BillingCalculator — Aturan Tarif KP-SPAMS Tirta Tama', () {
    test('Menghitung pemakaian normal dengan abodemen tetap Rp 5.000', () {
      final result = BillingCalculator.calculate(
        stanLalu: 120,
        stanKini: 135,
        tarifPerM3: 2500,
        biayaAbodemen: 5000,
      );

      expect(result.pemakaianM3, 15);
      expect(result.biayaPemakaian, 37500);
      expect(result.biayaAbodemen, 5000);
      expect(result.totalTagihan, 42500);
    });

    test('Pemakaian 0 m3 tetap dikenakan biaya abodemen Rp 5.000', () {
      final result = BillingCalculator.calculate(
        stanLalu: 200,
        stanKini: 200,
        tarifPerM3: 2500,
        biayaAbodemen: 5000,
      );

      expect(result.pemakaianM3, 0);
      expect(result.totalTagihan, 5000);
    });

    test('Mendeteksi angka meter turun dan menangani pergantian meter', () {
      expect(BillingCalculator.isMeterDecreased(stanLalu: 150, stanKini: 12), isTrue);
      expect(BillingCalculator.isMeterDecreased(stanLalu: 150, stanKini: 150), isFalse);

      final replacement = BillingCalculator.calculate(
        stanLalu: 150,
        stanKini: 12,
        tarifPerM3: 2500,
        biayaAbodemen: 5000,
        tipePembacaan: 'pergantian_meter',
      );
      expect(replacement.pemakaianM3, 12);
      expect(replacement.totalTagihan, 35000);
    });

    test('Validasi format Nomor ID Pelanggan 6 digit (2 digit jalur + 4 digit urutan)', () {
      expect(BillingCalculator.isValidCustomerId('010001'), isTrue);
      expect(BillingCalculator.isValidCustomerId('030152'), isTrue);
      expect(BillingCalculator.isValidCustomerId('1001'), isFalse);
      expect(BillingCalculator.isValidCustomerId('AB0001'), isFalse);
    });

    test('Format periode YYYY-MM menjadi nama bulan Indonesia lengkap & singkat', () {
      expect(BillingCalculator.formatPeriode('2027-01'), 'Januari 2027 (2027-01)');
      expect(BillingCalculator.formatPeriode('2026-12', includeCode: false), 'Desember 2026');
      expect(BillingCalculator.formatPeriode('2027-08', includeCode: false, shortMonth: true), 'Agu 2027');
      expect(BillingCalculator.formatPeriode('invalid'), 'invalid');
    });

    test('PendingReadingItem menyimpan photoBase64 & mendukung copyWith saat retry', () {
      const item = PendingReadingItem(
        clientSubmissionId: '11111111-1111-1111-1111-111111111111',
        pelangganId: 11,
        nomorIdPelanggan: '010011',
        namaPelanggan: 'Pelanggan Tirta 01-0011',
        periode: '2027-01',
        stanLalu: 280,
        stanKini: 290,
        tipePembacaan: 'normal',
        photoBase64: 'AQID',
        photoFilename: 'meter_010011.jpg',
        dataSyncStatus: 'pending',
        photoSyncStatus: 'pending',
      );

      final roundTrip = PendingReadingItem.fromJson(item.toJson());
      expect(roundTrip.photoBase64, 'AQID');
      expect(roundTrip.photoFilename, 'meter_010011.jpg');

      final photoFailed = roundTrip.copyWith(
        dataSyncStatus: 'synced',
        remoteReadingId: 99,
        photoSyncStatus: 'failed',
        retryCount: 1,
        lastError: 'Timeout',
      );
      expect(photoFailed.dataSyncStatus, 'synced');
      expect(photoFailed.remoteReadingId, 99);
      expect(photoFailed.photoSyncStatus, 'failed');
      expect(photoFailed.photoBase64, 'AQID');
    });

    test('AppUpdateService membandingkan versi semver GitHub Release dengan akurat', () {
      expect(AppUpdateService.isNewerVersion('0.2.0', '0.2.1'), isTrue);
      expect(AppUpdateService.isNewerVersion('0.2.9', '0.2.10'), isTrue);
      expect(AppUpdateService.isNewerVersion('v0.2.5', 'v0.3.0'), isTrue);
      expect(AppUpdateService.isNewerVersion('0.2.10', '0.2.10'), isFalse);
      expect(AppUpdateService.isNewerVersion('0.3.0', '0.2.99'), isFalse);
      expect(AppUpdateService.isNewerVersion('0.2.0+1', '0.2.0+2'), isTrue);
    });

    test('Parsing CaterSetoranOverview FIFO lintas periode (skenario Rp 1.746.000)', () {
      final overview = CaterSetoranOverview.fromJson({
        'summary': {
          'periode_aktif': '2027-01',
          'sisa_periode_ini': 0,
          'sisa_periode_sebelumnya': 4254000,
          'total_sisa_belum_disetor': 4254000,
          'total_sudah_disetor_all_time': 1746000,
          'periode_tertua_menunggak': '2026-11',
          'has_tunggakan_lama': true,
          'rincian_per_periode': [
            {
              'periode': '2026-10',
              'jumlah_transaksi': 10,
              'total_diterima_cater': 1500000,
              'total_sudah_disetor': 1500000,
              'sisa_kewajiban': 0,
              'status': 'lunas',
              'is_periode_sebelumnya': true,
            },
            {
              'periode': '2026-11',
              'jumlah_transaksi': 15,
              'total_diterima_cater': 2500000,
              'total_sudah_disetor': 246000,
              'sisa_kewajiban': 2254000,
              'status': 'parsial',
              'is_periode_sebelumnya': true,
            },
          ],
        },
        'belum_disetor': [],
        'riwayat_setoran': [
          {
            'id': 1,
            'kode_setoran': 'STR-202701-05-ABC12',
            'periode_utama': '2026-10',
            'nominal_fisik': 1746000,
            'sisa_sebelum_setor': 6000000,
            'sisa_sesudah_setor': 4254000,
            'status': 'parsial',
            'bendahara_nama': 'Abdul Shomad Nawawi',
            'alokasi': [
              {'periode': '2026-10', 'nominal_dialokasikan': 1500000, 'status_periode_sesudah': 'lunas'},
              {'periode': '2026-11', 'nominal_dialokasikan': 246000, 'status_periode_sesudah': 'parsial'},
            ],
          },
        ],
      });

      expect(overview.sisaPeriodeSebelumnya, 4254000);
      expect(overview.totalSisaBelumDisetor, 4254000);
      expect(overview.hasTunggakanLama, isTrue);
      expect(overview.riwayatSetoran.length, 1);
      expect(overview.riwayatSetoran.first.alokasi.length, 2);
      expect(overview.riwayatSetoran.first.alokasi[1].nominalDialokasikan, 246000);
    });

    test('Format tanggal catat/bayar Indonesia & parsing ArrearsOverview + BatchPaymentResult', () {
      final formatted = BillingCalculator.formatDateTime('2026-12-28T07:35:00Z', withTime: false);
      expect(formatted, contains('Des 2026'));
      expect(BillingCalculator.formatDateTime(null), '-');

      final arrears = ArrearsOverview.fromJson({
        'summary': {
          'total_pelanggan_menunggak': 1,
          'total_tagihan_belum_bayar': 2,
          'total_nominal_tunggakan': 65000,
        },
        'available_years': ['2026'],
        'pelanggan': [
          {
            'id': 1,
            'nomor_id_pelanggan': '010001',
            'nama_lengkap': 'Budi Santoso',
            'alamat': 'Blok A No. 1',
            'nomor_telepon': '081234567890',
            'jalur_id': 1,
            'kode_jalur': '01',
            'nama_jalur': 'Kamboja',
            'golongan_id': 1,
            'nama_golongan': 'Rumah Tangga',
            'jumlah_tunggakan': 2,
            'total_tunggakan': 65000,
            'tagihan': [
              {
                'tagihan_id': 11,
                'nomor_tagihan': 'INV-202610-010001',
                'periode': '2026-10',
                'stan_lalu': 100,
                'stan_kini': 110,
                'pemakaian_m3': 10,
                'biaya_pemakaian': 25000,
                'biaya_abodemen': 5000,
                'total_tagihan': 30000,
                'tanggal_baca': '2026-10-12T08:00:00Z',
              },
              {
                'tagihan_id': 12,
                'nomor_tagihan': 'INV-202611-010001',
                'periode': '2026-11',
                'stan_lalu': 110,
                'stan_kini': 122,
                'pemakaian_m3': 12,
                'biaya_pemakaian': 30000,
                'biaya_abodemen': 5000,
                'total_tagihan': 35000,
                'tanggal_baca': '2026-11-12T08:15:00Z',
              },
            ],
          },
        ],
      });

      expect(arrears.totalNominalTunggakan, 65000);
      expect(arrears.pelanggan.length, 1);
      expect(arrears.pelanggan.first.tagihan.length, 2);
      expect(arrears.pelanggan.first.tagihan.first.tanggalBaca, '2026-10-12T08:00:00Z');

      final batch = BatchPaymentResult.fromJson({
        'jumlah_tagihan': 2,
        'total_nominal': 65000,
        'tanggal_bayar': '2026-12-28T09:00:00Z',
        'pembayaran': [
          {
            'id': 101,
            'nomor_bukti': 'KW-202610-010001-ABCD',
            'tagihan_id': 11,
            'periode': '2026-10',
            'stan_lalu': 100,
            'stan_kini': 110,
            'pemakaian_m3': 10,
            'nominal_bayar': 30000,
          },
        ],
      });
      expect(batch.jumlahTagihan, 2);
      expect(batch.totalNominal, 65000);
      expect(batch.pembayaran.first.nomorBukti, 'KW-202610-010001-ABCD');
    });

    test('PeriodeAktifInfo mem-parsing pendapatan kotor, diterima, & volume air + formatNumber', () {
      final info = PeriodeAktifInfo.fromJson({
        'periode': '2026-12',
        'status': 'dibuka',
        'is_open': true,
        'is_aktif': true,
        'total_pelanggan': 153,
        'sudah_dicatat': 42,
        'sudah_bayar': 30,
        'pendapatan_kotor': 1850000,
        'pendapatan_diterima': 1320000,
        'total_pemakaian_m3': 1240,
      });

      expect(info.pendapatanKotor, 1850000);
      expect(info.pendapatanDiterima, 1320000);
      expect(info.totalPemakaianM3, 1240);
      expect(info.toJson()['pendapatan_kotor'], 1850000);
      expect(info.toJson()['pendapatan_diterima'], 1320000);
      expect(info.toJson()['total_pemakaian_m3'], 1240);
      expect(BillingCalculator.formatNumber(1240), '1.240');
    });

    test('PendingCashPaymentItem mem-parsing coverage_status tercukupi, sebagian, dan belum', () {
      final covered = PendingCashPaymentItem.fromJson({
        'id': 1,
        'nomor_bukti': 'KW-202701-010004-A1',
        'tagihan_id': 10,
        'pelanggan_id': 4,
        'periode': '2027-01',
        'nomor_id_pelanggan': '010004',
        'nama_pelanggan': 'Dzulfikri Alifajri',
        'alamat': 'Blok A',
        'nominal_bayar': 17500,
        'status_dana': 'masuk_kas',
        'coverage_status': 'tercukupi',
        'nominal_tercukupi': 17500,
        'sisa_belum_tercukupi': 0,
      });
      final partial = PendingCashPaymentItem.fromJson({
        'id': 2,
        'nomor_bukti': 'KW-202701-010009-B2',
        'tagihan_id': 11,
        'pelanggan_id': 9,
        'periode': '2027-01',
        'nomor_id_pelanggan': '010009',
        'nama_pelanggan': 'Hendra Wijaya',
        'alamat': 'Blok B',
        'nominal_bayar': 125000,
        'status_dana': 'diterima_petugas',
        'coverage_status': 'sebagian',
        'nominal_tercukupi': 90000,
        'sisa_belum_tercukupi': 35000,
      });

      expect(covered.coverageStatus, 'tercukupi');
      expect(covered.nominalTercukupi, 17500);
      expect(covered.sisaBelumTercukupi, 0);
      expect(partial.coverageStatus, 'sebagian');
      expect(partial.nominalTercukupi, 90000);
      expect(partial.sisaBelumTercukupi, 35000);
    });

    test('PrinterService menghasilkan byte ESC/POS 58mm valid & sanitasi karakter non-ASCII', () {
      final bytes = PrinterService.encodeEscPosBytes(
        'KP-SPAMS TIRTA TAMA\n100 → 112 m³ • TOTAL: Rp 35.000',
      );

      // Diawali ESC @ (0x1B 0x40) reset printer
      expect(bytes[0], 0x1B);
      expect(bytes[1], 0x40);
      // Diakhiri feed + partial cut (0x1D 0x56 0x42 0x00)
      expect(bytes.sublist(bytes.length - 4), [0x1D, 0x56, 0x42, 0x00]);
      // Sanitasi karakter khusus ke ASCII bersih
      final sanitized = PrinterService.sanitizeForThermal('100 → 112 m³ • 2 × 5');
      expect(sanitized, '100 -> 112 m3 - 2 x 5');
    });

    test('CaterUser mendukung parsing Multi-Role (contoh Gunadi: pimpinan + bendahara) dan single-role Cater', () {
      final gunadi = CaterUser.fromJson({
        'id': 4,
        'name': 'Gunadi',
        'username': 'pimpinan',
        'role': 'pimpinan',
        'role_label': 'Pimpinan (Ketua)',
        'roles': ['pimpinan', 'bendahara'],
        'role_labels': ['Pimpinan (Ketua)', 'Bendahara'],
        'jalur_penugasan': [],
      });

      expect(gunadi.isMultiRole, isTrue);
      expect(gunadi.isPimpinan, isTrue);
      expect(gunadi.isBendahara, isTrue);
      expect(gunadi.isAdmin, isFalse);
      expect(gunadi.isCater, isFalse);
      expect(gunadi.isCaterOnly, isFalse);

      final cater = CaterUser.fromJson({
        'id': 5,
        'name': 'Sugiyanto',
        'username': 'cater1',
        'role': 'cater',
        'role_label': 'Pencatat Meter (Unit Teknis)',
        'roles': ['cater'],
        'role_labels': ['Pencatat Meter (Unit Teknis)'],
        'jalur_penugasan': [],
      });

      expect(cater.isMultiRole, isFalse);
      expect(cater.isCaterOnly, isTrue);
    });

    test('MeterPhotoWatermark memformat WIB & periode dan applyWatermark membubuhkan banner gelap', () async {
      TestWidgetsFlutterBinding.ensureInitialized();

      final wm = MeterPhotoWatermark(
        nomorIdPelanggan: '010005',
        namaPelanggan: 'Budi Santoso',
        alamat: 'Blok B No. 12',
        namaJalur: 'Anggrek',
        periode: '2026-12',
        petugasCater: 'Sukur',
        capturedAt: DateTime.utc(2026, 12, 31, 17, 15), // 01 Jan 2027 00:15 WIB
      );

      expect(wm.formattedTanggalWib, '01 Jan 2027, 00:15 WIB');
      expect(wm.formattedPeriode, 'Desember 2026 (2026-12)');

      final blankWhite = img.Image(width: 640, height: 480);
      img.fill(blankWhite, color: img.ColorRgb8(255, 255, 255));

      final bytes = await PhotoService().applyWatermark(blankWhite, wm);
      final decoded = img.decodeJpg(bytes);
      expect(decoded, isNotNull);
      expect(decoded!.width, 640);
      expect(decoded.height, 480);

      // Area atas tetap putih, area bawah terkena banner watermark gelap
      final topPixel = decoded.getPixel(320, 40);
      final bottomPixel = decoded.getPixel(320, 460);
      expect(topPixel.r, greaterThan(240));
      expect(bottomPixel.r, lessThan(120));
    });
  });
}
