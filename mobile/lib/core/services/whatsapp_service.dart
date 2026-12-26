import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../data/models/models.dart';

/// Layanan untuk mengirim rincian tagihan via WhatsApp manual link
class WhatsAppService {
  /// Melakukan normalisasi nomor telepon dari format lokal (08...) ke format internasional (62...)
  String _normalizePhoneNumber(String phone) {
    var cleaned = phone.replaceAll(RegExp(r'[^\d]'), '');
    if (cleaned.startsWith('0')) {
      cleaned = '62${cleaned.substring(1)}';
    }
    // Jika tidak diawali 62 atau 0, asumsikan ditambahkan kode negara 62
    if (!cleaned.startsWith('62')) {
      cleaned = '62$cleaned';
    }
    return cleaned;
  }

  /// Membuat teks notifikasi tagihan
  String formatBillMessage({
    required CustomerModel customer,
    required BillModel bill,
    String categoryName = 'Rumah Tangga',
  }) {
    final double usage = bill.totalAmount - bill.adminFee - bill.maintenanceFee;

    return 
        '*KPSPAMS TIRTA TAMA - NOTIFIKASI TAGIHAN AIR*\n'
        '========================================\n'
        'Yth. Bapak/Ibu *${customer.name}*\n'
        'No. Pelanggan: `${customer.customerNumber}`\n'
        'Alamat: ${customer.address}\n'
        'Golongan: $categoryName\n'
        'Periode Tagihan: *${bill.billPeriod}*\n'
        '----------------------------------------\n'
        '• Pemakaian Air: Rp ${usage.toStringAsFixed(0)}\n'
        '• Biaya Admin  : Rp ${bill.adminFee.toStringAsFixed(0)}\n'
        '• Biaya Pemelihar: Rp ${bill.maintenanceFee.toStringAsFixed(0)}\n'
        '----------------------------------------\n'
        '*TOTAL TAGIHAN : Rp ${bill.totalAmount.toStringAsFixed(0)}*\n'
        'Status: *BELUM LUNAS*\n'
        '========================================\n'
        'Mohon segera melakukan pembayaran tunai di Loket Mitra Pembayaran terdekat atau melalui Petugas Cater lapangan.\n'
        'Terima kasih atas kerja samanya.';
  }

  /// Membuat teks struk lunas pembayaran
  String formatPaymentMessage({
    required CustomerModel customer,
    required BillModel bill,
    required PaymentModel payment,
    String categoryName = 'Rumah Tangga',
  }) {
    final double usage = bill.totalAmount - bill.adminFee - bill.maintenanceFee;

    return 
        '*KPSPAMS TIRTA TAMA - BUKTI PEMBAYARAN LUNAS*\n'
        '========================================\n'
        'Telah diterima pembayaran untuk:\n'
        'Nama Pelanggan: *${customer.name}*\n'
        'No. Pelanggan  : `${customer.customerNumber}`\n'
        'Periode Tagihan : *${bill.billPeriod}*\n'
        '----------------------------------------\n'
        '• Biaya Air  : Rp ${usage.toStringAsFixed(0)}\n'
        '• Biaya Admin: Rp ${bill.adminFee.toStringAsFixed(0)}\n'
        '• Pemeliharan: Rp ${bill.maintenanceFee.toStringAsFixed(0)}\n'
        '----------------------------------------\n'
        '*TOTAL BAYAR : Rp ${bill.totalAmount.toStringAsFixed(0)}*\n'
        'Status       : *LUNAS (LUNAS)*\n'
        'No. Kuitansi : `${payment.receiptNumber}`\n'
        'Tanggal Bayar: ${payment.paymentDate.day}/${payment.paymentDate.month}/${payment.paymentDate.year}\n'
        '========================================\n'
        'Terima kasih telah membayar tagihan air tepat waktu!';
  }

  /// Mengirim pesan WhatsApp ke nomor pelanggan
  Future<bool> sendWhatsAppMessage({
    required String phone,
    required String message,
  }) async {
    if (phone.isEmpty) return false;
    final normalized = _normalizePhoneNumber(phone);
    final encodedMessage = Uri.encodeComponent(message);
    
    // Tautan link wa.me
    final uri = Uri.parse('https://wa.me/$normalized?text=$encodedMessage');
    
    try {
      if (await canLaunchUrl(uri)) {
        return await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );
      } else {
        // Fallback buka via browser
        return await launchUrl(
          uri,
          mode: LaunchMode.platformDefault,
        );
      }
    } catch (e) {
      return false;
    }
  }
}

/// Provider Riverpod untuk WhatsAppService
final whatsappServiceProvider = Provider<WhatsAppService>((ref) {
  return WhatsAppService();
});
