import 'package:flutter_test/flutter_test.dart';
import 'package:tirta_tama/core/services/app_update_service.dart';
import 'package:tirta_tama/core/services/billing_calculator.dart';
import 'package:tirta_tama/data/models/cater_models.dart';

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
  });
}
