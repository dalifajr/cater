class JalurPenugasan {
  final int jalurId;
  final String kodeJalur;
  final String namaJalur;

  const JalurPenugasan({
    required this.jalurId,
    required this.kodeJalur,
    required this.namaJalur,
  });

  factory JalurPenugasan.fromJson(Map<String, dynamic> json) => JalurPenugasan(
        jalurId: (json['jalur_id'] as num).toInt(),
        kodeJalur: (json['kode_jalur'] ?? '').toString(),
        namaJalur: (json['nama_jalur'] ?? '').toString(),
      );

  Map<String, dynamic> toJson() => {
        'jalur_id': jalurId,
        'kode_jalur': kodeJalur,
        'nama_jalur': namaJalur,
      };
}

class PeriodeAktifInfo {
  final String periode;
  final String status; // dibuka | ditutup
  final bool isOpen;
  final bool isAktif;
  final String? tanggalMulai;
  final String? tanggalSelesai;
  final int jatuhTempoHari;
  final String? catatan;

  const PeriodeAktifInfo({
    required this.periode,
    required this.status,
    required this.isOpen,
    this.isAktif = false,
    this.tanggalMulai,
    this.tanggalSelesai,
    this.jatuhTempoHari = 25,
    this.catatan,
  });

  factory PeriodeAktifInfo.fromJson(Map<String, dynamic> json) {
    final statusStr = (json['status'] ?? 'dibuka').toString();
    return PeriodeAktifInfo(
      periode: (json['periode'] ?? '').toString(),
      status: statusStr,
      isOpen: json['is_open'] == true || statusStr == 'dibuka',
      isAktif: json['is_aktif'] == true,
      tanggalMulai: json['tanggal_mulai']?.toString(),
      tanggalSelesai: json['tanggal_selesai']?.toString(),
      jatuhTempoHari: (json['jatuh_tempo_hari'] as num? ?? 25).toInt(),
      catatan: json['catatan']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
        'periode': periode,
        'status': status,
        'is_open': isOpen,
        'is_aktif': isAktif,
        'tanggal_mulai': tanggalMulai,
        'tanggal_selesai': tanggalSelesai,
        'jatuh_tempo_hari': jatuhTempoHari,
        'catatan': catatan,
      };
}

class LaporanSalahCatatInfo {
  final int id;
  final String status; // menunggu | disetujui | ditolak
  final String alasanKoreksi;
  final int? stanUsulan;
  final String? catatanAdmin;
  final String? createdAt;

  const LaporanSalahCatatInfo({
    required this.id,
    required this.status,
    required this.alasanKoreksi,
    this.stanUsulan,
    this.catatanAdmin,
    this.createdAt,
  });

  factory LaporanSalahCatatInfo.fromJson(Map<String, dynamic> json) =>
      LaporanSalahCatatInfo(
        id: (json['id'] as num? ?? 0).toInt(),
        status: (json['status'] ?? 'menunggu').toString(),
        alasanKoreksi: (json['alasan_koreksi'] ?? '').toString(),
        stanUsulan: (json['stan_usulan'] as num?)?.toInt(),
        catatanAdmin: json['catatan_admin']?.toString(),
        createdAt: json['created_at']?.toString(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'status': status,
        'alasan_koreksi': alasanKoreksi,
        'stan_usulan': stanUsulan,
        'catatan_admin': catatanAdmin,
        'created_at': createdAt,
      };
}

class RecordedReadingSummary {
  final int? readingId;
  final int stanLalu;
  final int stanKini;
  final int pemakaianM3;
  final int biayaPemakaian;
  final int biayaAbodemen;
  final int totalTagihan;
  final String statusTagihan;
  final String? tanggalBaca;
  final String? photoUrl;
  final LaporanSalahCatatInfo? laporanSalahCatat;

  const RecordedReadingSummary({
    this.readingId,
    required this.stanLalu,
    required this.stanKini,
    required this.pemakaianM3,
    required this.biayaPemakaian,
    required this.biayaAbodemen,
    required this.totalTagihan,
    this.statusTagihan = 'belum_bayar',
    this.tanggalBaca,
    this.photoUrl,
    this.laporanSalahCatat,
  });

  factory RecordedReadingSummary.fromJson(Map<String, dynamic> json) =>
      RecordedReadingSummary(
        readingId: (json['reading_id'] as num?)?.toInt(),
        stanLalu: (json['stan_lalu'] as num? ?? 0).toInt(),
        stanKini: (json['stan_kini'] as num? ?? 0).toInt(),
        pemakaianM3: (json['pemakaian_m3'] as num? ?? 0).toInt(),
        biayaPemakaian: (json['biaya_pemakaian'] as num? ?? 0).toInt(),
        biayaAbodemen: (json['biaya_abodemen'] as num? ?? 5000).toInt(),
        totalTagihan: (json['total_tagihan'] as num? ?? 0).toInt(),
        statusTagihan: (json['status_tagihan'] ?? 'belum_bayar').toString(),
        tanggalBaca: json['tanggal_baca']?.toString(),
        photoUrl: json['photo_url']?.toString(),
        laporanSalahCatat: json['laporan_salah_catat'] is Map
            ? LaporanSalahCatatInfo.fromJson(
                Map<String, dynamic>.from(json['laporan_salah_catat'] as Map),
              )
            : null,
      );

  Map<String, dynamic> toJson() => {
        'reading_id': readingId,
        'stan_lalu': stanLalu,
        'stan_kini': stanKini,
        'pemakaian_m3': pemakaianM3,
        'biaya_pemakaian': biayaPemakaian,
        'biaya_abodemen': biayaAbodemen,
        'total_tagihan': totalTagihan,
        'status_tagihan': statusTagihan,
        'tanggal_baca': tanggalBaca,
        'photo_url': photoUrl,
        'laporan_salah_catat': laporanSalahCatat?.toJson(),
      };

  RecordedReadingSummary copyWith({
    LaporanSalahCatatInfo? laporanSalahCatat,
  }) =>
      RecordedReadingSummary(
        readingId: readingId,
        stanLalu: stanLalu,
        stanKini: stanKini,
        pemakaianM3: pemakaianM3,
        biayaPemakaian: biayaPemakaian,
        biayaAbodemen: biayaAbodemen,
        totalTagihan: totalTagihan,
        statusTagihan: statusTagihan,
        tanggalBaca: tanggalBaca,
        photoUrl: photoUrl,
        laporanSalahCatat: laporanSalahCatat ?? this.laporanSalahCatat,
      );
}

class CaterUser {
  final int id;
  final String name;
  final String username;
  final String role;
  final String roleLabel;
  final List<JalurPenugasan> jalurPenugasan;

  const CaterUser({
    required this.id,
    required this.name,
    required this.username,
    required this.role,
    required this.roleLabel,
    required this.jalurPenugasan,
  });

  factory CaterUser.fromJson(Map<String, dynamic> json) => CaterUser(
        id: (json['id'] as num).toInt(),
        name: (json['name'] ?? '').toString(),
        username: (json['username'] ?? '').toString(),
        role: (json['role'] ?? 'cater').toString(),
        roleLabel: (json['role_label'] ?? 'Petugas Cater').toString(),
        jalurPenugasan: ((json['jalur_penugasan'] as List?) ?? const [])
            .map((e) => JalurPenugasan.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'username': username,
        'role': role,
        'role_label': roleLabel,
        'jalur_penugasan': jalurPenugasan.map((e) => e.toJson()).toList(),
      };
}

class TarifAktif {
  final int golonganId;
  final String kodeGolongan;
  final String namaGolongan;
  final int tarifPerM3;
  final int biayaAbodemen;
  final int biayaAdmin;
  final int subsidi;

  const TarifAktif({
    required this.golonganId,
    required this.kodeGolongan,
    required this.namaGolongan,
    required this.tarifPerM3,
    required this.biayaAbodemen,
    required this.biayaAdmin,
    required this.subsidi,
  });

  factory TarifAktif.fromJson(Map<String, dynamic> json) => TarifAktif(
        golonganId: (json['golongan_id'] as num).toInt(),
        kodeGolongan: (json['kode_golongan'] ?? '').toString(),
        namaGolongan: (json['nama_golongan'] ?? '').toString(),
        tarifPerM3: (json['tarif_per_m3'] as num? ?? 0).toInt(),
        biayaAbodemen: (json['biaya_abodemen'] as num? ?? 5000).toInt(),
        biayaAdmin: (json['biaya_admin'] as num? ?? 0).toInt(),
        subsidi: (json['subsidi'] as num? ?? 0).toInt(),
      );

  Map<String, dynamic> toJson() => {
        'golongan_id': golonganId,
        'kode_golongan': kodeGolongan,
        'nama_golongan': namaGolongan,
        'tarif_per_m3': tarifPerM3,
        'biaya_abodemen': biayaAbodemen,
        'biaya_admin': biayaAdmin,
        'subsidi': subsidi,
      };
}

class CustomerItem {
  final int id;
  final String nomorIdPelanggan;
  final String namaLengkap;
  final String alamat;
  final int jalurId;
  final String kodeJalur;
  final int golonganId;
  final String namaGolongan;
  final int stanLalu;
  final bool sudahDicatatPeriodeIni;
  final RecordedReadingSummary? catatanPeriodeIni;
  final int jumlahTunggakan;
  final int totalTunggakan;

  const CustomerItem({
    required this.id,
    required this.nomorIdPelanggan,
    required this.namaLengkap,
    required this.alamat,
    required this.jalurId,
    required this.kodeJalur,
    required this.golonganId,
    required this.namaGolongan,
    required this.stanLalu,
    required this.sudahDicatatPeriodeIni,
    this.catatanPeriodeIni,
    required this.jumlahTunggakan,
    required this.totalTunggakan,
  });

  factory CustomerItem.fromJson(Map<String, dynamic> json) => CustomerItem(
        id: (json['id'] as num).toInt(),
        nomorIdPelanggan: (json['nomor_id_pelanggan'] ?? '').toString(),
        namaLengkap: (json['nama_lengkap'] ?? '').toString(),
        alamat: (json['alamat'] ?? '').toString(),
        jalurId: (json['jalur_id'] as num? ?? 0).toInt(),
        kodeJalur: (json['kode_jalur'] ?? '').toString(),
        golonganId: (json['golongan_id'] as num? ?? 0).toInt(),
        namaGolongan: (json['nama_golongan'] ?? '').toString(),
        stanLalu: (json['stan_lalu'] as num? ?? 0).toInt(),
        sudahDicatatPeriodeIni: json['sudah_dicatat_periode_ini'] == true,
        catatanPeriodeIni: json['catatan_periode_ini'] is Map
            ? RecordedReadingSummary.fromJson(
                Map<String, dynamic>.from(json['catatan_periode_ini'] as Map),
              )
            : null,
        jumlahTunggakan: (json['jumlah_tunggakan'] as num? ?? 0).toInt(),
        totalTunggakan: (json['total_tunggakan'] as num? ?? 0).toInt(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'nomor_id_pelanggan': nomorIdPelanggan,
        'nama_lengkap': namaLengkap,
        'alamat': alamat,
        'jalur_id': jalurId,
        'kode_jalur': kodeJalur,
        'golongan_id': golonganId,
        'nama_golongan': namaGolongan,
        'stan_lalu': stanLalu,
        'sudah_dicatat_periode_ini': sudahDicatatPeriodeIni,
        'catatan_periode_ini': catatanPeriodeIni?.toJson(),
        'jumlah_tunggakan': jumlahTunggakan,
        'total_tunggakan': totalTunggakan,
      };

  CustomerItem copyWith({
    int? stanLalu,
    bool? sudahDicatatPeriodeIni,
    RecordedReadingSummary? catatanPeriodeIni,
  }) =>
      CustomerItem(
        id: id,
        nomorIdPelanggan: nomorIdPelanggan,
        namaLengkap: namaLengkap,
        alamat: alamat,
        jalurId: jalurId,
        kodeJalur: kodeJalur,
        golonganId: golonganId,
        namaGolongan: namaGolongan,
        stanLalu: stanLalu ?? this.stanLalu,
        sudahDicatatPeriodeIni: sudahDicatatPeriodeIni ?? this.sudahDicatatPeriodeIni,
        catatanPeriodeIni: catatanPeriodeIni ?? this.catatanPeriodeIni,
        jumlahTunggakan: jumlahTunggakan,
        totalTunggakan: totalTunggakan,
      );
}

class PendingReadingItem {
  final String clientSubmissionId;
  final int pelangganId;
  final String nomorIdPelanggan;
  final String namaPelanggan;
  final String periode;
  final int stanLalu;
  final int stanKini;
  final String tipePembacaan;
  final String? catatanPengecualian;
  final String? localPhotoPath;
  final String dataSyncStatus;
  final String photoSyncStatus;
  final int? remoteReadingId;
  final int retryCount;
  final String? lastError;

  const PendingReadingItem({
    required this.clientSubmissionId,
    required this.pelangganId,
    required this.nomorIdPelanggan,
    required this.namaPelanggan,
    required this.periode,
    required this.stanLalu,
    required this.stanKini,
    required this.tipePembacaan,
    this.catatanPengecualian,
    this.localPhotoPath,
    this.dataSyncStatus = 'pending',
    this.photoSyncStatus = 'none',
    this.remoteReadingId,
    this.retryCount = 0,
    this.lastError,
  });

  factory PendingReadingItem.fromJson(Map<String, dynamic> json) => PendingReadingItem(
        clientSubmissionId: (json['client_submission_id'] ?? '').toString(),
        pelangganId: (json['pelanggan_id'] as num).toInt(),
        nomorIdPelanggan: (json['nomor_id_pelanggan'] ?? '').toString(),
        namaPelanggan: (json['nama_pelanggan'] ?? '').toString(),
        periode: (json['periode'] ?? '').toString(),
        stanLalu: (json['stan_lalu'] as num? ?? 0).toInt(),
        stanKini: (json['stan_kini'] as num? ?? 0).toInt(),
        tipePembacaan: (json['tipe_pembacaan'] ?? 'normal').toString(),
        catatanPengecualian: json['catatan_pengecualian']?.toString(),
        localPhotoPath: json['local_photo_path']?.toString(),
        dataSyncStatus: (json['data_sync_status'] ?? 'pending').toString(),
        photoSyncStatus: (json['photo_sync_status'] ?? 'none').toString(),
        remoteReadingId: (json['remote_reading_id'] as num?)?.toInt(),
        retryCount: (json['retry_count'] as num? ?? 0).toInt(),
        lastError: json['last_error']?.toString(),
      );

  Map<String, dynamic> toJson() => {
        'client_submission_id': clientSubmissionId,
        'pelanggan_id': pelangganId,
        'nomor_id_pelanggan': nomorIdPelanggan,
        'nama_pelanggan': namaPelanggan,
        'periode': periode,
        'stan_lalu': stanLalu,
        'stan_kini': stanKini,
        'tipe_pembacaan': tipePembacaan,
        'catatan_pengecualian': catatanPengecualian,
        'local_photo_path': localPhotoPath,
        'data_sync_status': dataSyncStatus,
        'photo_sync_status': photoSyncStatus,
        'remote_reading_id': remoteReadingId,
        'retry_count': retryCount,
        'last_error': lastError,
      };
}
