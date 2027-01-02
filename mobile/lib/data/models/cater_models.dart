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
  final int totalPelanggan;
  final int sudahDicatat;
  final int sudahBayar;
  final int pendapatanKotor;
  final int pendapatanDiterima;
  final int pendapatanDiterimaCash;
  final int pendapatanDiterimaCashless;
  final int totalPemakaianM3;

  const PeriodeAktifInfo({
    required this.periode,
    required this.status,
    required this.isOpen,
    this.isAktif = false,
    this.tanggalMulai,
    this.tanggalSelesai,
    this.jatuhTempoHari = 25,
    this.catatan,
    this.totalPelanggan = 0,
    this.sudahDicatat = 0,
    this.sudahBayar = 0,
    this.pendapatanKotor = 0,
    this.pendapatanDiterima = 0,
    this.pendapatanDiterimaCash = 0,
    this.pendapatanDiterimaCashless = 0,
    this.totalPemakaianM3 = 0,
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
      totalPelanggan: (json['total_pelanggan'] as num? ?? 0).toInt(),
      sudahDicatat: (json['sudah_dicatat'] as num? ?? 0).toInt(),
      sudahBayar: (json['sudah_bayar'] as num? ?? 0).toInt(),
      pendapatanKotor: (json['pendapatan_kotor'] as num? ?? 0).toInt(),
      pendapatanDiterima: (json['pendapatan_diterima'] as num? ?? 0).toInt(),
      pendapatanDiterimaCash:
          (json['pendapatan_diterima_cash'] as num? ?? 0).toInt(),
      pendapatanDiterimaCashless:
          (json['pendapatan_diterima_cashless'] as num? ?? 0).toInt(),
      totalPemakaianM3: (json['total_pemakaian_m3'] as num? ?? 0).toInt(),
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
        'total_pelanggan': totalPelanggan,
        'sudah_dicatat': sudahDicatat,
        'sudah_bayar': sudahBayar,
        'pendapatan_kotor': pendapatanKotor,
        'pendapatan_diterima': pendapatanDiterima,
        'pendapatan_diterima_cash': pendapatanDiterimaCash,
        'pendapatan_diterima_cashless': pendapatanDiterimaCashless,
        'total_pemakaian_m3': totalPemakaianM3,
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
  final String? tanggalBayar;
  final String? kanalBayar;
  final String? photoUrl;
  final LaporanSalahCatatInfo? laporanSalahCatat;
  final int? caterId;
  final String? caterName;

  const RecordedReadingSummary({
    this.readingId,
    this.caterId,
    this.caterName,
    required this.stanLalu,
    required this.stanKini,
    required this.pemakaianM3,
    required this.biayaPemakaian,
    required this.biayaAbodemen,
    required this.totalTagihan,
    this.statusTagihan = 'belum_bayar',
    this.tanggalBaca,
    this.tanggalBayar,
    this.kanalBayar,
    this.photoUrl,
    this.laporanSalahCatat,
  });

  factory RecordedReadingSummary.fromJson(Map<String, dynamic> json) =>
      RecordedReadingSummary(
        readingId: (json['reading_id'] as num?)?.toInt(),
        caterId: (json['cater_id'] as num?)?.toInt(),
        caterName: json['cater_name']?.toString(),
        stanLalu: (json['stan_lalu'] as num? ?? 0).toInt(),
        stanKini: (json['stan_kini'] as num? ?? 0).toInt(),
        pemakaianM3: (json['pemakaian_m3'] as num? ?? 0).toInt(),
        biayaPemakaian: (json['biaya_pemakaian'] as num? ?? 0).toInt(),
        biayaAbodemen: (json['biaya_abodemen'] as num? ?? 5000).toInt(),
        totalTagihan: (json['total_tagihan'] as num? ?? 0).toInt(),
        statusTagihan: (json['status_tagihan'] ?? 'belum_bayar').toString(),
        tanggalBaca: json['tanggal_baca']?.toString(),
        tanggalBayar: json['tanggal_bayar']?.toString(),
        kanalBayar: json['kanal_bayar']?.toString(),
        photoUrl: json['photo_url']?.toString(),
        laporanSalahCatat: json['laporan_salah_catat'] is Map
            ? LaporanSalahCatatInfo.fromJson(
                Map<String, dynamic>.from(json['laporan_salah_catat'] as Map),
              )
            : null,
      );

  Map<String, dynamic> toJson() => {
        'reading_id': readingId,
        'cater_id': caterId,
        'cater_name': caterName,
        'stan_lalu': stanLalu,
        'stan_kini': stanKini,
        'pemakaian_m3': pemakaianM3,
        'biaya_pemakaian': biayaPemakaian,
        'biaya_abodemen': biayaAbodemen,
        'total_tagihan': totalTagihan,
        'status_tagihan': statusTagihan,
        'tanggal_baca': tanggalBaca,
        'tanggal_bayar': tanggalBayar,
        'kanal_bayar': kanalBayar,
        'photo_url': photoUrl,
        'laporan_salah_catat': laporanSalahCatat?.toJson(),
      };

  RecordedReadingSummary copyWith({
    int? stanKini,
    int? pemakaianM3,
    int? totalTagihan,
    LaporanSalahCatatInfo? laporanSalahCatat,
  }) =>
      RecordedReadingSummary(
        readingId: readingId,
        caterId: caterId,
        caterName: caterName,
        stanLalu: stanLalu,
        stanKini: stanKini ?? this.stanKini,
        pemakaianM3: pemakaianM3 ?? this.pemakaianM3,
        biayaPemakaian: biayaPemakaian,
        biayaAbodemen: biayaAbodemen,
        totalTagihan: totalTagihan ?? this.totalTagihan,
        statusTagihan: statusTagihan,
        tanggalBaca: tanggalBaca,
        tanggalBayar: tanggalBayar,
        kanalBayar: kanalBayar,
        photoUrl: photoUrl,
        laporanSalahCatat: laporanSalahCatat ?? this.laporanSalahCatat,
      );
}

class CaterUser {
  final int id;
  final String name;
  final String username;
  final String? email;
  final String? phone;
  final String? avatarUrl;
  final String role;
  final String roleLabel;
  final List<String> roles;
  final List<String> roleLabels;
  final int unreadNotificationsCount;
  final Map<String, bool> appSettings;
  final Map<String, dynamic> signatories;
  final Map<String, dynamic>? impersonatedBy;
  final List<JalurPenugasan> jalurPenugasan;

  const CaterUser({
    required this.id,
    required this.name,
    required this.username,
    this.email,
    this.phone,
    this.avatarUrl,
    required this.role,
    required this.roleLabel,
    this.roles = const [],
    this.roleLabels = const [],
    this.unreadNotificationsCount = 0,
    this.appSettings = const {},
    this.signatories = const {},
    this.impersonatedBy,
    required this.jalurPenugasan,
  });

  List<String> get effectiveRoles => roles.isNotEmpty ? roles : [role];
  List<String> get effectiveRoleLabels =>
      roleLabels.isNotEmpty ? roleLabels : [roleLabel];

  bool hasRole(String r) => effectiveRoles.contains(r);
  bool get isAdmin => hasRole('admin');
  bool get isBendahara => hasRole('bendahara');
  bool get isPimpinan => hasRole('pimpinan');
  bool get isCater => hasRole('cater');
  bool get canOperateCater => isCater || isAdmin;
  bool get isMultiRole => effectiveRoles.length > 1;
  bool get isCaterOnly => effectiveRoles.length == 1 && isCater;
  bool get isImpersonating => impersonatedBy != null && impersonatedBy!.isNotEmpty;

  bool get requireTarifApproval => appSettings['require_tarif_approval'] == true;
  bool get autoPeriodRollover => appSettings['auto_period_rollover'] ?? true;
  bool get caterCustomerWriteEnabled =>
      isAdmin || appSettings['cater_customer_write_enabled'] == true;
  bool get paymentGatewayEnabled =>
      appSettings['payment_gateway_enabled'] ?? true;
  bool get skipSetoranApproval =>
      appSettings['skip_setoran_approval'] == true;
  bool get canAdjustSetoranDirect =>
      skipSetoranApproval || (isAdmin && isPimpinan);

  CaterUser copyWith({
    String? name,
    String? email,
    String? phone,
    String? avatarUrl,
    bool clearAvatar = false,
    int? unreadNotificationsCount,
    Map<String, bool>? appSettings,
    Map<String, dynamic>? signatories,
    Map<String, dynamic>? impersonatedBy,
    bool clearImpersonator = false,
    List<JalurPenugasan>? jalurPenugasan,
  }) =>
      CaterUser(
        id: id,
        name: name ?? this.name,
        username: username,
        email: email ?? this.email,
        phone: phone ?? this.phone,
        avatarUrl: clearAvatar ? null : (avatarUrl ?? this.avatarUrl),
        role: role,
        roleLabel: roleLabel,
        roles: roles,
        roleLabels: roleLabels,
        unreadNotificationsCount:
            unreadNotificationsCount ?? this.unreadNotificationsCount,
        appSettings: appSettings ?? this.appSettings,
        signatories: signatories ?? this.signatories,
        impersonatedBy:
            clearImpersonator ? null : (impersonatedBy ?? this.impersonatedBy),
        jalurPenugasan: jalurPenugasan ?? this.jalurPenugasan,
      );

  factory CaterUser.fromJson(Map<String, dynamic> json) {
    final primaryRole = (json['role'] ?? 'cater').toString();
    final primaryLabel = (json['role_label'] ?? 'Pengurus').toString();
    final parsedRoles = ((json['roles'] as List?) ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList();
    final parsedLabels = ((json['role_labels'] as List?) ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList();
    final parsedSettings = <String, bool>{};
    if (json['app_settings'] is Map) {
      (json['app_settings'] as Map).forEach((k, v) {
        parsedSettings[k.toString()] = v == true || v == 1 || v == '1';
      });
    }

    return CaterUser(
      id: (json['id'] as num).toInt(),
      name: (json['name'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      email: json['email']?.toString(),
      phone: json['phone']?.toString(),
      avatarUrl: json['avatar_url']?.toString(),
      role: primaryRole,
      roleLabel: primaryLabel,
      roles: parsedRoles.isNotEmpty ? parsedRoles : [primaryRole],
      roleLabels: parsedLabels.isNotEmpty ? parsedLabels : [primaryLabel],
      unreadNotificationsCount:
          (json['unread_notifications_count'] as num? ?? 0).toInt(),
      appSettings: parsedSettings,
      signatories: json['signatories'] is Map
          ? Map<String, dynamic>.from(json['signatories'] as Map)
          : const {},
      impersonatedBy: json['impersonated_by'] is Map
          ? Map<String, dynamic>.from(json['impersonated_by'] as Map)
          : null,
      jalurPenugasan: ((json['jalur_penugasan'] as List?) ?? const [])
          .map((e) => JalurPenugasan.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'username': username,
        'email': email,
        'phone': phone,
        'avatar_url': avatarUrl,
        'role': role,
        'role_label': roleLabel,
        'roles': effectiveRoles,
        'role_labels': effectiveRoleLabels,
        'unread_notifications_count': unreadNotificationsCount,
        'app_settings': appSettings,
        'signatories': signatories,
        'impersonated_by': impersonatedBy,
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
  final String? nomorTelepon;
  final String status;
  final double avgPemakaianM3;
  final int jalurId;
  final String kodeJalur;
  final String namaJalur;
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
    this.nomorTelepon,
    this.status = 'aktif',
    this.avgPemakaianM3 = 0,
    required this.jalurId,
    required this.kodeJalur,
    this.namaJalur = '',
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
        nomorTelepon: json['nomor_telepon']?.toString(),
        status: (json['status'] ?? 'aktif').toString(),
        avgPemakaianM3: (json['avg_pemakaian_m3'] as num? ?? 0).toDouble(),
        jalurId: (json['jalur_id'] as num? ?? 0).toInt(),
        kodeJalur: (json['kode_jalur'] ?? '').toString(),
        namaJalur: (json['nama_jalur'] ?? '').toString(),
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
        'nomor_telepon': nomorTelepon,
        'status': status,
        'avg_pemakaian_m3': avgPemakaianM3,
        'jalur_id': jalurId,
        'kode_jalur': kodeJalur,
        'nama_jalur': namaJalur,
        'golongan_id': golonganId,
        'nama_golongan': namaGolongan,
        'stan_lalu': stanLalu,
        'sudah_dicatat_periode_ini': sudahDicatatPeriodeIni,
        'catatan_periode_ini': catatanPeriodeIni?.toJson(),
        'jumlah_tunggakan': jumlahTunggakan,
        'total_tunggakan': totalTunggakan,
      };

  bool get sudahBayarPeriodeIni =>
      sudahDicatatPeriodeIni &&
      catatanPeriodeIni != null &&
      catatanPeriodeIni!.statusTagihan != 'belum_bayar';

  CustomerItem copyWith({
    int? stanLalu,
    bool? sudahDicatatPeriodeIni,
    RecordedReadingSummary? catatanPeriodeIni,
    String? nomorTelepon,
    String? status,
    double? avgPemakaianM3,
  }) =>
      CustomerItem(
        id: id,
        nomorIdPelanggan: nomorIdPelanggan,
        namaLengkap: namaLengkap,
        alamat: alamat,
        nomorTelepon: nomorTelepon ?? this.nomorTelepon,
        status: status ?? this.status,
        avgPemakaianM3: avgPemakaianM3 ?? this.avgPemakaianM3,
        jalurId: jalurId,
        kodeJalur: kodeJalur,
        namaJalur: namaJalur,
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
  final String? photoBase64;
  final String? photoFilename;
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
    this.photoBase64,
    this.photoFilename,
    this.dataSyncStatus = 'pending',
    this.photoSyncStatus = 'none',
    this.remoteReadingId,
    this.retryCount = 0,
    this.lastError,
  });

  PendingReadingItem copyWith({
    String? dataSyncStatus,
    String? photoSyncStatus,
    int? remoteReadingId,
    int? retryCount,
    String? lastError,
    bool clearError = false,
  }) =>
      PendingReadingItem(
        clientSubmissionId: clientSubmissionId,
        pelangganId: pelangganId,
        nomorIdPelanggan: nomorIdPelanggan,
        namaPelanggan: namaPelanggan,
        periode: periode,
        stanLalu: stanLalu,
        stanKini: stanKini,
        tipePembacaan: tipePembacaan,
        catatanPengecualian: catatanPengecualian,
        localPhotoPath: localPhotoPath,
        photoBase64: photoBase64,
        photoFilename: photoFilename,
        dataSyncStatus: dataSyncStatus ?? this.dataSyncStatus,
        photoSyncStatus: photoSyncStatus ?? this.photoSyncStatus,
        remoteReadingId: remoteReadingId ?? this.remoteReadingId,
        retryCount: retryCount ?? this.retryCount,
        lastError: clearError ? null : (lastError ?? this.lastError),
      );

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
        photoBase64: json['photo_base64']?.toString(),
        photoFilename: json['photo_filename']?.toString(),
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
        'photo_base64': photoBase64,
        'photo_filename': photoFilename,
        'data_sync_status': dataSyncStatus,
        'photo_sync_status': photoSyncStatus,
        'remote_reading_id': remoteReadingId,
        'retry_count': retryCount,
        'last_error': lastError,
      };
}

class BillPaymentInfo {
  final int id;
  final String nomorBukti;
  final String kanalBayar;
  final int nominalBayar;
  final String statusDana;
  final bool isLocked;
  final String? tanggalBayar;
  final LaporanSalahCatatInfo? laporanSalahBayar;

  const BillPaymentInfo({
    required this.id,
    required this.nomorBukti,
    required this.kanalBayar,
    required this.nominalBayar,
    required this.statusDana,
    required this.isLocked,
    this.tanggalBayar,
    this.laporanSalahBayar,
  });

  factory BillPaymentInfo.fromJson(Map<String, dynamic> json) => BillPaymentInfo(
        id: (json['id'] as num? ?? 0).toInt(),
        nomorBukti: (json['nomor_bukti'] ?? '').toString(),
        kanalBayar: (json['kanal_bayar'] ?? 'tunai_cater').toString(),
        nominalBayar: (json['nominal_bayar'] as num? ?? 0).toInt(),
        statusDana: (json['status_dana'] ?? 'diterima_petugas').toString(),
        isLocked: json['is_locked'] != false,
        tanggalBayar: json['tanggal_bayar']?.toString(),
        laporanSalahBayar: json['laporan_salah_bayar'] is Map
            ? LaporanSalahCatatInfo.fromJson(
                Map<String, dynamic>.from(json['laporan_salah_bayar'] as Map),
              )
            : null,
      );
}

class CustomerBillItem {
  final int tagihanId;
  final String nomorTagihan;
  final String periode;
  final int stanLalu;
  final int stanKini;
  final int pemakaianM3;
  final int biayaPemakaian;
  final int biayaAbodemen;
  final int totalTagihan;
  final String status; // belum_bayar | menunggu_verifikasi_setoran | lunas
  final String? jatuhTempo;
  final String? tanggalBaca;
  final String? photoUrl;
  final BillPaymentInfo? pembayaran;

  const CustomerBillItem({
    required this.tagihanId,
    required this.nomorTagihan,
    required this.periode,
    required this.stanLalu,
    required this.stanKini,
    required this.pemakaianM3,
    required this.biayaPemakaian,
    required this.biayaAbodemen,
    required this.totalTagihan,
    required this.status,
    this.jatuhTempo,
    this.tanggalBaca,
    this.photoUrl,
    this.pembayaran,
  });

  factory CustomerBillItem.fromJson(Map<String, dynamic> json) => CustomerBillItem(
        tagihanId: (json['tagihan_id'] as num? ?? 0).toInt(),
        nomorTagihan: (json['nomor_tagihan'] ?? '').toString(),
        periode: (json['periode'] ?? '').toString(),
        stanLalu: (json['stan_lalu'] as num? ?? 0).toInt(),
        stanKini: (json['stan_kini'] as num? ?? 0).toInt(),
        pemakaianM3: (json['pemakaian_m3'] as num? ?? 0).toInt(),
        biayaPemakaian: (json['biaya_pemakaian'] as num? ?? 0).toInt(),
        biayaAbodemen: (json['biaya_abodemen'] as num? ?? 5000).toInt(),
        totalTagihan: (json['total_tagihan'] as num? ?? 0).toInt(),
        status: (json['status'] ?? 'belum_bayar').toString(),
        jatuhTempo: json['jatuh_tempo']?.toString(),
        tanggalBaca: json['tanggal_baca']?.toString(),
        photoUrl: json['photo_url']?.toString(),
        pembayaran: json['pembayaran'] is Map
            ? BillPaymentInfo.fromJson(Map<String, dynamic>.from(json['pembayaran'] as Map))
            : null,
      );
}

class SetoranPeriodRow {
  final String periode;
  final int jumlahTransaksi;
  final int totalDiterimaCater;
  final int totalSudahDisetor;
  final int sisaKewajiban;
  final String status; // lunas | parsial | belum_disetor
  final bool isPeriodeSebelumnya;
  final bool isPeriodeIni;

  const SetoranPeriodRow({
    required this.periode,
    required this.jumlahTransaksi,
    required this.totalDiterimaCater,
    required this.totalSudahDisetor,
    required this.sisaKewajiban,
    required this.status,
    this.isPeriodeSebelumnya = false,
    this.isPeriodeIni = false,
  });

  factory SetoranPeriodRow.fromJson(Map<String, dynamic> json) => SetoranPeriodRow(
        periode: (json['periode'] ?? '').toString(),
        jumlahTransaksi: (json['jumlah_transaksi'] as num? ?? 0).toInt(),
        totalDiterimaCater: (json['total_diterima_cater'] as num? ?? 0).toInt(),
        totalSudahDisetor: (json['total_sudah_disetor'] as num? ?? 0).toInt(),
        sisaKewajiban: (json['sisa_kewajiban'] as num? ?? 0).toInt(),
        status: (json['status'] ?? 'belum_disetor').toString(),
        isPeriodeSebelumnya: json['is_periode_sebelumnya'] == true,
        isPeriodeIni: json['is_periode_ini'] == true,
      );
}

class SetoranAlokasiItem {
  final String periode;
  final int nominalDialokasikan;
  final String statusPeriodeSesudah;

  const SetoranAlokasiItem({
    required this.periode,
    required this.nominalDialokasikan,
    required this.statusPeriodeSesudah,
  });

  factory SetoranAlokasiItem.fromJson(Map<String, dynamic> json) => SetoranAlokasiItem(
        periode: (json['periode'] ?? '').toString(),
        nominalDialokasikan: (json['nominal_dialokasikan'] as num? ?? 0).toInt(),
        statusPeriodeSesudah: (json['status_periode_sesudah'] ?? 'parsial').toString(),
      );
}

class SetoranHistoryItem {
  final int id;
  final String kodeSetoran;
  final String periodeUtama;
  final String? tanggalSerahTerima;
  final int nominalFisik;
  final int sisaSebelumSetor;
  final int sisaSesudahSetor;
  final String status; // masuk_kas | parsial | selisih | dibatalkan
  final String bendaharaNama;
  final String? catatan;
  final String? koreksiStatus; // menunggu | disetujui | ditolak
  final String? koreksiAlasan;
  final String? koreksiCatatanPimpinan;
  final List<SetoranAlokasiItem> alokasi;

  const SetoranHistoryItem({
    required this.id,
    required this.kodeSetoran,
    required this.periodeUtama,
    this.tanggalSerahTerima,
    required this.nominalFisik,
    required this.sisaSebelumSetor,
    required this.sisaSesudahSetor,
    required this.status,
    required this.bendaharaNama,
    this.catatan,
    this.koreksiStatus,
    this.koreksiAlasan,
    this.koreksiCatatanPimpinan,
    this.alokasi = const [],
  });

  factory SetoranHistoryItem.fromJson(Map<String, dynamic> json) => SetoranHistoryItem(
        id: (json['id'] as num? ?? 0).toInt(),
        kodeSetoran: (json['kode_setoran'] ?? '').toString(),
        periodeUtama: (json['periode_utama'] ?? '').toString(),
        tanggalSerahTerima: json['tanggal_serah_terima']?.toString(),
        nominalFisik: (json['nominal_fisik'] as num? ?? 0).toInt(),
        sisaSebelumSetor: (json['sisa_sebelum_setor'] as num? ?? 0).toInt(),
        sisaSesudahSetor: (json['sisa_sesudah_setor'] as num? ?? 0).toInt(),
        status: (json['status'] ?? 'masuk_kas').toString(),
        bendaharaNama: (json['bendahara_nama'] ?? 'Bendahara').toString(),
        catatan: json['catatan']?.toString(),
        koreksiStatus: json['koreksi_status']?.toString(),
        koreksiAlasan: json['koreksi_alasan']?.toString(),
        koreksiCatatanPimpinan: json['koreksi_catatan_pimpinan']?.toString(),
        alokasi: ((json['alokasi'] as List?) ?? const [])
            .map((e) => SetoranAlokasiItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

class PendingCashPaymentItem {
  final int id;
  final String nomorBukti;
  final int tagihanId;
  final int? pelangganId;
  final String periode;
  final String nomorIdPelanggan;
  final String namaPelanggan;
  final String alamat;
  final int nominalBayar;
  final String? tanggalBayar;
  final bool isLocked;
  final String statusDana;
  final String? coverageStatus; // tercukupi | sebagian | belum
  final int nominalTercukupi;
  final int sisaBelumTercukupi;
  final LaporanSalahCatatInfo? laporanSalahBayar;

  const PendingCashPaymentItem({
    required this.id,
    required this.nomorBukti,
    required this.tagihanId,
    this.pelangganId,
    required this.periode,
    required this.nomorIdPelanggan,
    required this.namaPelanggan,
    required this.alamat,
    required this.nominalBayar,
    this.tanggalBayar,
    this.isLocked = true,
    this.statusDana = 'diterima_petugas',
    this.coverageStatus,
    this.nominalTercukupi = 0,
    this.sisaBelumTercukupi = 0,
    this.laporanSalahBayar,
  });

  factory PendingCashPaymentItem.fromJson(Map<String, dynamic> json) {
    final nominal = (json['nominal_bayar'] as num? ?? 0).toInt();
    final covStatus = json['coverage_status']?.toString();
    final covNominal = (json['nominal_tercukupi'] as num? ?? 0).toInt();
    final sisaCov = json['sisa_belum_tercukupi'] != null
        ? (json['sisa_belum_tercukupi'] as num).toInt()
        : (nominal - covNominal).clamp(0, nominal);

    return PendingCashPaymentItem(
      id: (json['id'] as num? ?? 0).toInt(),
      nomorBukti: (json['nomor_bukti'] ?? '').toString(),
      tagihanId: (json['tagihan_id'] as num? ?? 0).toInt(),
      pelangganId: (json['pelanggan_id'] as num?)?.toInt(),
      periode: (json['periode'] ?? '').toString(),
      nomorIdPelanggan: (json['nomor_id_pelanggan'] ?? '').toString(),
      namaPelanggan: (json['nama_pelanggan'] ?? '').toString(),
      alamat: (json['alamat'] ?? '').toString(),
      nominalBayar: nominal,
      tanggalBayar: json['tanggal_bayar']?.toString(),
      isLocked: json['is_locked'] != false,
      statusDana: (json['status_dana'] ?? 'diterima_petugas').toString(),
      coverageStatus: covStatus,
      nominalTercukupi: covNominal,
      sisaBelumTercukupi: sisaCov,
      laporanSalahBayar: json['laporan_salah_bayar'] is Map
          ? LaporanSalahCatatInfo.fromJson(
              Map<String, dynamic>.from(json['laporan_salah_bayar'] as Map),
            )
          : null,
    );
  }
}

class CaterSetoranOverview {
  final String periodeAktif;
  final int sisaPeriodeIni;
  final int sisaPeriodeSebelumnya;
  final int totalSisaBelumDisetor;
  final int totalSudahDisetorAllTime;
  final String? periodeTertuaMenunggak;
  final bool hasTunggakanLama;
  final List<SetoranPeriodRow> rincianPerPeriode;
  final List<PendingCashPaymentItem> belumDisetor;
  final List<SetoranHistoryItem> riwayatSetoran;

  const CaterSetoranOverview({
    required this.periodeAktif,
    this.sisaPeriodeIni = 0,
    this.sisaPeriodeSebelumnya = 0,
    this.totalSisaBelumDisetor = 0,
    this.totalSudahDisetorAllTime = 0,
    this.periodeTertuaMenunggak,
    this.hasTunggakanLama = false,
    this.rincianPerPeriode = const [],
    this.belumDisetor = const [],
    this.riwayatSetoran = const [],
  });

  factory CaterSetoranOverview.fromJson(Map<String, dynamic> json) {
    final s = Map<String, dynamic>.from((json['summary'] as Map?) ?? const {});
    return CaterSetoranOverview(
      periodeAktif: (s['periode_aktif'] ?? '').toString(),
      sisaPeriodeIni: (s['sisa_periode_ini'] as num? ?? 0).toInt(),
      sisaPeriodeSebelumnya: (s['sisa_periode_sebelumnya'] as num? ?? 0).toInt(),
      totalSisaBelumDisetor: (s['total_sisa_belum_disetor'] as num? ?? 0).toInt(),
      totalSudahDisetorAllTime: (s['total_sudah_disetor_all_time'] as num? ?? 0).toInt(),
      periodeTertuaMenunggak: s['periode_tertua_menunggak']?.toString(),
      hasTunggakanLama: s['has_tunggakan_lama'] == true,
      rincianPerPeriode: ((s['rincian_per_periode'] as List?) ?? const [])
          .map((e) => SetoranPeriodRow.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      belumDisetor: ((json['belum_disetor'] as List?) ?? const [])
          .map((e) => PendingCashPaymentItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      riwayatSetoran: ((json['riwayat_setoran'] as List?) ?? const [])
          .map((e) => SetoranHistoryItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }
}

class ArrearsBillItem {
  final int tagihanId;
  final String nomorTagihan;
  final String periode;
  final int stanLalu;
  final int stanKini;
  final int pemakaianM3;
  final int biayaPemakaian;
  final int biayaAbodemen;
  final int totalTagihan;
  final String? jatuhTempo;
  final String? tanggalBaca;
  final String? photoUrl;

  const ArrearsBillItem({
    required this.tagihanId,
    required this.nomorTagihan,
    required this.periode,
    required this.stanLalu,
    required this.stanKini,
    required this.pemakaianM3,
    required this.biayaPemakaian,
    required this.biayaAbodemen,
    required this.totalTagihan,
    this.jatuhTempo,
    this.tanggalBaca,
    this.photoUrl,
  });

  factory ArrearsBillItem.fromJson(Map<String, dynamic> json) => ArrearsBillItem(
        tagihanId: (json['tagihan_id'] as num? ?? 0).toInt(),
        nomorTagihan: (json['nomor_tagihan'] ?? '').toString(),
        periode: (json['periode'] ?? '').toString(),
        stanLalu: (json['stan_lalu'] as num? ?? 0).toInt(),
        stanKini: (json['stan_kini'] as num? ?? 0).toInt(),
        pemakaianM3: (json['pemakaian_m3'] as num? ?? 0).toInt(),
        biayaPemakaian: (json['biaya_pemakaian'] as num? ?? 0).toInt(),
        biayaAbodemen: (json['biaya_abodemen'] as num? ?? 5000).toInt(),
        totalTagihan: (json['total_tagihan'] as num? ?? 0).toInt(),
        jatuhTempo: json['jatuh_tempo']?.toString(),
        tanggalBaca: json['tanggal_baca']?.toString(),
        photoUrl: json['photo_url']?.toString(),
      );
}

class ArrearsCustomerItem {
  final int id;
  final String nomorIdPelanggan;
  final String namaLengkap;
  final String alamat;
  final String? nomorTelepon;
  final int jalurId;
  final String kodeJalur;
  final String namaJalur;
  final int golonganId;
  final String namaGolongan;
  final int jumlahTunggakan;
  final int totalTunggakan;
  final List<ArrearsBillItem> tagihan;

  const ArrearsCustomerItem({
    required this.id,
    required this.nomorIdPelanggan,
    required this.namaLengkap,
    required this.alamat,
    this.nomorTelepon,
    required this.jalurId,
    required this.kodeJalur,
    required this.namaJalur,
    required this.golonganId,
    required this.namaGolongan,
    required this.jumlahTunggakan,
    required this.totalTunggakan,
    required this.tagihan,
  });

  factory ArrearsCustomerItem.fromJson(Map<String, dynamic> json) => ArrearsCustomerItem(
        id: (json['id'] as num? ?? 0).toInt(),
        nomorIdPelanggan: (json['nomor_id_pelanggan'] ?? '').toString(),
        namaLengkap: (json['nama_lengkap'] ?? '').toString(),
        alamat: (json['alamat'] ?? '').toString(),
        nomorTelepon: json['nomor_telepon']?.toString(),
        jalurId: (json['jalur_id'] as num? ?? 0).toInt(),
        kodeJalur: (json['kode_jalur'] ?? '-').toString(),
        namaJalur: (json['nama_jalur'] ?? '-').toString(),
        golonganId: (json['golongan_id'] as num? ?? 0).toInt(),
        namaGolongan: (json['nama_golongan'] ?? '-').toString(),
        jumlahTunggakan: (json['jumlah_tunggakan'] as num? ?? 0).toInt(),
        totalTunggakan: (json['total_tunggakan'] as num? ?? 0).toInt(),
        tagihan: ((json['tagihan'] as List?) ?? const [])
            .map((e) => ArrearsBillItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

class ArrearsOverview {
  final int totalPelangganMenunggak;
  final int totalTagihanBelumBayar;
  final int totalNominalTunggakan;
  final List<String> availableYears;
  final List<ArrearsCustomerItem> pelanggan;

  const ArrearsOverview({
    this.totalPelangganMenunggak = 0,
    this.totalTagihanBelumBayar = 0,
    this.totalNominalTunggakan = 0,
    this.availableYears = const [],
    this.pelanggan = const [],
  });

  factory ArrearsOverview.fromJson(Map<String, dynamic> json) {
    final s = Map<String, dynamic>.from((json['summary'] as Map?) ?? const {});
    return ArrearsOverview(
      totalPelangganMenunggak: (s['total_pelanggan_menunggak'] as num? ?? 0).toInt(),
      totalTagihanBelumBayar: (s['total_tagihan_belum_bayar'] as num? ?? 0).toInt(),
      totalNominalTunggakan: (s['total_nominal_tunggakan'] as num? ?? 0).toInt(),
      availableYears: ((json['available_years'] as List?) ?? const [])
          .map((e) => e.toString())
          .toList(),
      pelanggan: ((json['pelanggan'] as List?) ?? const [])
          .map((e) => ArrearsCustomerItem.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
    );
  }
}

class BatchPaidItem {
  final int id;
  final String nomorBukti;
  final int tagihanId;
  final String periode;
  final int stanLalu;
  final int stanKini;
  final int pemakaianM3;
  final int nominalBayar;
  final String? tanggalBayar;

  const BatchPaidItem({
    required this.id,
    required this.nomorBukti,
    required this.tagihanId,
    required this.periode,
    required this.stanLalu,
    required this.stanKini,
    required this.pemakaianM3,
    required this.nominalBayar,
    this.tanggalBayar,
  });

  factory BatchPaidItem.fromJson(Map<String, dynamic> json) => BatchPaidItem(
        id: (json['id'] as num? ?? 0).toInt(),
        nomorBukti: (json['nomor_bukti'] ?? '').toString(),
        tagihanId: (json['tagihan_id'] as num? ?? 0).toInt(),
        periode: (json['periode'] ?? '').toString(),
        stanLalu: (json['stan_lalu'] as num? ?? 0).toInt(),
        stanKini: (json['stan_kini'] as num? ?? 0).toInt(),
        pemakaianM3: (json['pemakaian_m3'] as num? ?? 0).toInt(),
        nominalBayar: (json['nominal_bayar'] as num? ?? 0).toInt(),
        tanggalBayar: json['tanggal_bayar']?.toString(),
      );
}

class BatchPaymentResult {
  final int jumlahTagihan;
  final int totalNominal;
  final String tanggalBayar;
  final List<BatchPaidItem> pembayaran;

  const BatchPaymentResult({
    required this.jumlahTagihan,
    required this.totalNominal,
    required this.tanggalBayar,
    required this.pembayaran,
  });

  factory BatchPaymentResult.fromJson(Map<String, dynamic> json) => BatchPaymentResult(
        jumlahTagihan: (json['jumlah_tagihan'] as num? ?? 0).toInt(),
        totalNominal: (json['total_nominal'] as num? ?? 0).toInt(),
        tanggalBayar: (json['tanggal_bayar'] ?? '').toString(),
        pembayaran: ((json['pembayaran'] as List?) ?? const [])
            .map((e) => BatchPaidItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

class CaterMidtransQrisSession {
  final String provider;
  final String orderId;
  final String displayMode; // core_qris | snap_redirect | simulation
  final bool isSimulation;
  final bool isProduction;
  final int baseAmount;
  final int uniqueCode;
  final int grossAmount;
  final String? merchantName;
  final String? merchantCity;
  final String? qrCodeUrl;
  final String? qrString;
  final String? snapToken;
  final String? snapRedirectUrl;
  final String? expiredAt;
  final String? coreFallbackHint;

  const CaterMidtransQrisSession({
    this.provider = 'android_listener',
    required this.orderId,
    required this.displayMode,
    required this.isSimulation,
    required this.isProduction,
    this.baseAmount = 0,
    this.uniqueCode = 0,
    required this.grossAmount,
    this.merchantName,
    this.merchantCity,
    this.qrCodeUrl,
    this.qrString,
    this.snapToken,
    this.snapRedirectUrl,
    this.expiredAt,
    this.coreFallbackHint,
  });

  factory CaterMidtransQrisSession.fromJson(Map<String, dynamic> json) {
    final gross = (json['gross_amount'] as num? ?? 0).toInt();
    final base = (json['base_amount'] as num?)?.toInt() ?? gross;
    return CaterMidtransQrisSession(
      provider: (json['provider'] ?? 'android_listener').toString(),
      orderId: (json['order_id'] ?? '').toString(),
      displayMode: (json['display_mode'] ?? 'core_qris').toString(),
      isSimulation: json['is_simulation'] == true || json['is_demo'] == true,
      isProduction: json['is_production'] == true,
      baseAmount: base,
      uniqueCode: (json['unique_code'] as num? ?? 0).toInt(),
      grossAmount: gross,
      merchantName: json['merchant_name']?.toString(),
      merchantCity: json['merchant_city']?.toString(),
      qrCodeUrl: json['qr_code_url']?.toString(),
      qrString: json['qr_string']?.toString(),
      snapToken: json['snap_token']?.toString(),
      snapRedirectUrl: json['snap_redirect_url']?.toString(),
      expiredAt: json['expired_at']?.toString(),
      coreFallbackHint: json['core_fallback_hint']?.toString(),
    );
  }
}

class CaterMidtransStatusResult {
  final String orderId;
  final String transactionStatus;
  final String paymentType;
  final int grossAmount;
  final bool isPaid;
  final String? settledAt;
  final int jumlahTagihan;
  final int totalNominal;
  final List<BatchPaidItem> pembayaran;

  const CaterMidtransStatusResult({
    required this.orderId,
    required this.transactionStatus,
    required this.paymentType,
    required this.grossAmount,
    required this.isPaid,
    this.settledAt,
    required this.jumlahTagihan,
    required this.totalNominal,
    required this.pembayaran,
  });

  factory CaterMidtransStatusResult.fromJson(Map<String, dynamic> json) =>
      CaterMidtransStatusResult(
        orderId: (json['order_id'] ?? '').toString(),
        transactionStatus: (json['transaction_status'] ?? 'pending').toString(),
        paymentType: (json['payment_type'] ?? 'qris').toString(),
        grossAmount: (json['gross_amount'] as num? ?? 0).toInt(),
        isPaid: json['is_paid'] == true,
        settledAt: json['settled_at']?.toString(),
        jumlahTagihan: (json['jumlah_tagihan'] as num? ?? 0).toInt(),
        totalNominal: (json['total_nominal'] as num? ?? 0).toInt(),
        pembayaran: ((json['pembayaran'] as List?) ?? const [])
            .map((e) => BatchPaidItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}
