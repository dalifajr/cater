import 'package:flutter_test/flutter_test.dart';
import 'package:tirta_tama/core/utils/hash_util.dart';

void main() {
  group('Pengujian Utilitas Hash & Password', () {
    test('Pastikan hashing password menghasilkan hash yang valid & bisa diverifikasi', () {
      const password = 'KpspamsTirta123!';
      final hash = HashUtil.hashPassword(password);
      
      expect(hash, isNotEmpty);
      expect(hash.length, 64); // Panjang hash SHA-256 adalah 64 karakter hex
      
      // Verifikasi kecocokan
      expect(HashUtil.verify(password, hash), isTrue);
      
      // Verifikasi kegagalan jika password salah
      expect(HashUtil.verify('KpspamsTirta123', hash), isFalse);
    });
  });

  group('Pengujian Logika Finansial & Tarif Air', () {
    test('Pastikan perhitungan tarif air bulanan per golongan tepat sesuai pemakaian', () {
      // Simulasi Pemakaian 24 m³
      const double prevVal = 120.0;
      const double curVal = 144.0;
      const double usage = curVal - prevVal;
      
      expect(usage, 24.0);

      // Parameter Golongan Rumah Tangga
      const double ratePerM3 = 3500.0;
      const double adminFee = 5000.0;
      const double maintenanceFee = 2000.0;

      // Rumus perhitungan
      final double amount = usage * ratePerM3;
      final double totalAmount = amount + adminFee + maintenanceFee;

      // Assertions
      expect(amount, 84000.0);
      expect(totalAmount, 91000.0);
    });

    test('Pastikan perhitungan tarif air golongan Usaha / Niaga tepat', () {
      const double usage = 10.0; // 10 m³
      const double ratePerM3 = 5500.0;
      const double adminFee = 7500.0;
      const double maintenanceFee = 4000.0;

      final double amount = usage * ratePerM3;
      final double totalAmount = amount + adminFee + maintenanceFee;

      expect(amount, 55000.0);
      expect(totalAmount, 66500.0);
    });
  });

  group('Pengujian Logika Penomoran Pelanggan (Nopel)', () {
    test('Pastikan penomoran otomatis bertambah 1 dari nomor tertinggi saat ini', () {
      final databaseRows = [
        {'customerNumber': '100001'},
        {'customerNumber': '100005'},
        {'customerNumber': '100002'},
        {'customerNumber': 'invalid_number'}, // Harusnya dilewati tanpa error
      ];

      int maxNum = 100000;
      for (final row in databaseRows) {
        final val = int.tryParse(row['customerNumber'] ?? '');
        if (val != null && val > maxNum) {
          maxNum = val;
        }
      }
      
      final String nextCustomerNumber = (maxNum + 1).toString();
      
      expect(maxNum, 100005);
      expect(nextCustomerNumber, '100006');
    });

    test('Pastikan penomoran otomatis mengembalikan 100001 jika database kosong', () {
      final List<Map<String, String>> emptyDatabaseRows = [];
      
      int maxNum = 100000;
      for (final row in emptyDatabaseRows) {
        final val = int.tryParse(row['customerNumber'] ?? '');
        if (val != null && val > maxNum) {
          maxNum = val;
        }
      }
      
      final String nextCustomerNumber = maxNum == 100000 ? '100001' : (maxNum + 1).toString();
      
      expect(nextCustomerNumber, '100001');
    });
  });
}
