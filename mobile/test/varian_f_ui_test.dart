import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sitirta/core/config/api_config.dart';
import 'package:sitirta/core/widgets/water_ui_widgets.dart';
import 'package:sitirta/data/models/cater_models.dart';
import 'package:sitirta/presentation/providers/cater_providers.dart';
import 'package:sitirta/presentation/screens/account_tab_view.dart';

void main() {
  test('SkyStatusLabels formats all API snake_case enums into Indonesian labels', () {
    expect(SkyStatusLabels.format('diterima_petugas'), 'Diterima Petugas');
    expect(SkyStatusLabels.format('masuk_kas'), 'Masuk Kas');
    expect(SkyStatusLabels.format('belum_bayar'), 'Belum Bayar');
    expect(SkyStatusLabels.format('pembacaan_meter'), 'Koreksi Meter');
    expect(SkyStatusLabels.format('setoran_cater'), 'Pembatalan Setoran');
    expect(SkyStatusLabels.format('settlement'), 'Lunas');
    expect(SkyStatusLabels.format('pending'), 'Menunggu Bayar');
    expect(SkyStatusLabels.format('tunai_cater'), 'Tunai Petugas');
    expect(SkyStatusLabels.format('tunai_bendahara'), 'Tunai Kantor');
    expect(SkyStatusLabels.format('midtrans'), 'Cashless');
  });

  testWidgets('AccountTabView renders dynamic multi-role profile without Cater hardcode', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    const user = CaterUser(
      id: 2,
      name: 'Gunadi',
      username: 'pimpinan',
      email: 'pimpinan@tirtatama.local',
      role: 'pimpinan',
      roleLabel: 'Pimpinan (Ketua)',
      roles: ['pimpinan', 'bendahara'],
      roleLabels: ['Pimpinan (Ketua)', 'Bendahara'],
      jalurPenugasan: [],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: AccountTabView(user: user),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Gunadi'), findsOneWidget);
    expect(find.text('Pimpinan (Ketua)'), findsOneWidget);
    expect(find.text('Bendahara'), findsOneWidget);
    expect(find.text('Ubah Kata Sandi'), findsOneWidget);
    expect(find.text('Mode Gelap'), findsOneWidget);
    expect(find.text('Online'), findsOneWidget);
    expect(find.text('Server API'), findsNothing);
    expect(find.text('Online (HTTPS)'), findsNothing);
    expect(find.textContaining('Peran Tunggal'), findsNothing);
  });

  test('ApiConfig defaultBaseUrl points to production domain and CaterUser parses avatar & settings', () {
    expect(ApiConfig.defaultBaseUrl, 'https://cater.belajaridn.com');
    expect(SkyUserAvatar.initialsOf('Dzulfikri Alifajri'), 'DA');
    expect(SkyUserAvatar.initialsOf('Gunadi'), 'GU');

    final user = CaterUser.fromJson({
      'id': 7,
      'name': 'Admin TU',
      'username': 'admin',
      'role': 'admin',
      'role_label': 'Admin',
      'roles': ['admin'],
      'role_labels': ['Admin'],
      'avatar_url': '/api/v1/media/avatars/7?v=123',
      'app_settings': {
        'require_tarif_approval': false,
        'auto_period_rollover': true,
        'cater_customer_write_enabled': true,
      },
      'jalur_penugasan': [],
    });

    expect(user.avatarUrl, '/api/v1/media/avatars/7?v=123');
    expect(user.requireTarifApproval, isFalse);
    expect(user.autoPeriodRollover, isTrue);
    expect(user.caterCustomerWriteEnabled, isTrue);
  });
}
