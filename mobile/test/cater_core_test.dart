import 'package:flutter_test/flutter_test.dart';
import 'package:tirta_tama/core/services/billing_calculator.dart';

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
  });
}
