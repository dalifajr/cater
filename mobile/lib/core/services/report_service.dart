import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import '../../data/models/models.dart';

/// Layanan Pembuatan Laporan PDF Bulanan Keuangan KPSPAMS
class ReportService {
  /// Membuat file PDF dan menampilkan dialog share
  Future<void> generateMonthlyReportPdf({
    required String period,
    required List<BillModel> bills,
    required List<PaymentModel> payments,
    required List<CustomerModel> customers,
  }) async {
    final pdf = pw.Document();

    // Hitung total finansial
    final int totalBills = bills.length;
    final int paidBills = bills.where((b) => b.status == 'paid').length;
    final int unpaidBills = bills.where((b) => b.status == 'unpaid' || b.status == 'draft').length;
    final int canceledBills = bills.where((b) => b.status == 'canceled').length;

    final double totalBillAmount = bills
        .where((b) => b.status != 'canceled')
        .fold(0.0, (sum, b) => sum + b.totalAmount);
        
    final double totalRevenue = payments.fold(0.0, (sum, p) => sum + p.amountPaid);
    final double totalReceivable = totalBillAmount - totalRevenue;

    // Tambah halaman PDF
    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          return [
            // Header Laporan
            pw.Header(
              level: 0,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'KPSPAMS TIRTA TAMA',
                    style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text('Laporan Rekapitulasi Tagihan & Penerimaan Bulanan'),
                  pw.Text('Periode: $period'),
                  pw.Divider(thickness: 2, color: PdfColors.blue900),
                ],
              ),
            ),
            pw.SizedBox(height: 20),

            // Ringkasan Keuangan (KPIs)
            pw.Text(
              'RINGKASAN KINERJA KEUANGAN',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: PdfColors.blue800),
            ),
            pw.SizedBox(height: 10),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                _buildKpiPdfCell('Total Nilai Tagihan', 'Rp ${totalBillAmount.toStringAsFixed(0)}'),
                _buildKpiPdfCell('Total Pendapatan Tunai', 'Rp ${totalRevenue.toStringAsFixed(0)}'),
                _buildKpiPdfCell('Total Piutang Belum Bayar', 'Rp ${totalReceivable.toStringAsFixed(0)}'),
              ],
            ),
            pw.SizedBox(height: 20),

            // Statistik Tagihan
            pw.Text(
              'STATISTIK TAGIHAN PELANGGAN',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: PdfColors.blue800),
            ),
            pw.SizedBox(height: 10),
            pw.TableHelper.fromTextArray(
              context: context,
              headers: ['Parameter Laporan', 'Jumlah Tagihan', 'Persentase (%)'],
              data: [
                ['Lunas Terbayar', '$paidBills', '${totalBills > 0 ? (paidBills / totalBills * 100).toStringAsFixed(1) : 0}%'],
                ['Belum Lunas / Draft', '$unpaidBills', '${totalBills > 0 ? (unpaidBills / totalBills * 100).toStringAsFixed(1) : 0}%'],
                ['Dibatalkan (Admin)', '$canceledBills', '${totalBills > 0 ? (canceledBills / totalBills * 100).toStringAsFixed(1) : 0}%'],
                ['Total Penerbitan', '$totalBills', '100.0%'],
              ],
              border: pw.TableBorder.all(color: PdfColors.grey400),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.blue900),
            ),
            pw.SizedBox(height: 30),

            // Tabel Rincian per Pelanggan
            pw.Text(
              'RINCIAN TAGIHAN PER PELANGGAN',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: PdfColors.blue800),
            ),
            pw.SizedBox(height: 10),
            pw.TableHelper.fromTextArray(
              context: context,
              headers: ['No. Pel', 'Nama Pelanggan', 'Biaya Air', 'Biaya Admin', 'Pemeliharaan', 'Total Tagihan', 'Status'],
              data: bills.map((bill) {
                final cust = customers.firstWhere(
                  (c) => c.id == bill.customerId,
                  orElse: () => const CustomerModel(id: 0, customerNumber: '-', name: 'Tak Dikenal', address: '-', areaId: 0, categoryId: 0, status: 'nonaktif'),
                );
                final double usage = bill.totalAmount - bill.adminFee - bill.maintenanceFee;

                return [
                  cust.customerNumber,
                  cust.name.length > 18 ? '${cust.name.substring(0, 16)}..' : cust.name,
                  'Rp ${usage.toStringAsFixed(0)}',
                  'Rp ${bill.adminFee.toStringAsFixed(0)}',
                  'Rp ${bill.maintenanceFee.toStringAsFixed(0)}',
                  'Rp ${bill.totalAmount.toStringAsFixed(0)}',
                  bill.status.toUpperCase(),
                ];
              }).toList(),
              border: pw.TableBorder.all(color: PdfColors.grey300),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 10),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.grey800),
              cellStyle: const pw.TextStyle(fontSize: 9),
            ),
            pw.SizedBox(height: 40),

            // Tanda Tangan Pengesahan
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.end,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Text('Mengetahui,'),
                    pw.Text('Bendahara KPSPAMS Tirta Tama'),
                    pw.SizedBox(height: 50),
                    pw.Container(
                      width: 150,
                      child: pw.Divider(thickness: 1, color: PdfColors.black),
                    ),
                    pw.Text('Tanda Tangan & Nama Terang'),
                  ],
                ),
              ],
            ),
          ];
        },
      ),
    );

    // Simpan PDF ke direktori temporary lokal
    final output = await getTemporaryDirectory();
    final file = File('${output.path}/Laporan_KPSPAMS_${period.replaceAll('-', '_')}.pdf');
    await file.writeAsBytes(await pdf.save());

    // Share menggunakan share_plus
    await Share.shareXFiles(
      [XFile(file.path)],
      text: 'Unduhan Laporan Bulanan KPSPAMS Tirta Tama Periode $period',
    );
  }

  pw.Widget _buildKpiPdfCell(String title, String value) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(12),
      decoration: pw.BoxDecoration(
        color: PdfColors.grey200,
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
        border: pw.Border.all(color: PdfColors.grey300),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(title, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
          pw.SizedBox(height: 4),
          pw.Text(value, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: PdfColors.blue800)),
        ],
      ),
    );
  }
}

/// Provider Riverpod untuk ReportService
final reportServiceProvider = Provider<ReportService>((ref) {
  return ReportService();
});
