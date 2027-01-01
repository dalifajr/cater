import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/services/app_update_service.dart';
import '../../core/services/billing_calculator.dart';
import '../../core/widgets/app_toast.dart';
import '../../core/widgets/water_ui_widgets.dart';
import '../../data/models/cater_models.dart';
import '../providers/cater_providers.dart';
import 'account_tab_view.dart';
import 'cater_home_screen.dart';
import 'roles/admin_screens.dart';
import 'roles/bendahara_screens.dart';
import 'roles/notifications_screen.dart';
import 'roles/pimpinan_screens.dart';

/// Root Home pintar setelah login:
/// - Jika akun HANYA memiliki peran tunggal `cater` -> langsung tampilkan CaterHomeScreen 5-tab yang sudah familiar.
/// - Jika akun memiliki peran `pimpinan`, `bendahara`, `admin`, atau MULTI-ROLE (misal Gunadi = Pimpinan + Bendahara)
///   -> tampilkan Unified Multi-Role Shell (Varian F Sky Horizon Split) dengan Beranda berisi menu per-section role
///      dan Bottom Navigation Bar adaptif (4-5 tab).
class MultiRoleHomeScreen extends ConsumerWidget {
  const MultiRoleHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(caterAuthProvider).user;
    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (user.isCaterOnly) {
      return const CaterHomeScreen();
    }
    return _UnifiedMultiRoleShell(user: user);
  }
}

class _AdaptiveNavTab {
  final String id;
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final int badgeCount;

  const _AdaptiveNavTab({
    required this.id,
    required this.label,
    required this.icon,
    required this.selectedIcon,
    this.badgeCount = 0,
  });
}

class _UnifiedMultiRoleShell extends ConsumerStatefulWidget {
  final CaterUser user;

  const _UnifiedMultiRoleShell({required this.user});

  @override
  ConsumerState<_UnifiedMultiRoleShell> createState() =>
      _UnifiedMultiRoleShellState();
}

class _UnifiedMultiRoleShellState
    extends ConsumerState<_UnifiedMultiRoleShell> {
  int _selectedIndex = 0;
  int _tabSlideDir = 1;
  final List<int> _tabHistory = <int>[];
  DateTime? _lastBackPressedAt;
  bool _loadingHub = true;
  String? _hubError;
  Map<String, dynamic> _hub = const {};
  String _roleFilter = 'all'; // all | pimpinan | bendahara | admin | cater
  bool _updateChecked = false;

  void _selectTab(int nextIndex, {bool recordHistory = true}) {
    if (nextIndex == _selectedIndex) return;
    setState(() {
      if (recordHistory) {
        _tabHistory.remove(nextIndex);
        _tabHistory.add(_selectedIndex);
        if (_tabHistory.length > 10) {
          _tabHistory.removeAt(0);
        }
      }
      _tabSlideDir = nextIndex > _selectedIndex ? 1 : -1;
      _selectedIndex = nextIndex;
    });
  }

  void _handleBackNavigation() {
    if (_tabHistory.isNotEmpty) {
      final prev = _tabHistory.removeLast();
      _selectTab(prev, recordHistory: false);
      return;
    }
    if (_selectedIndex != 0) {
      _selectTab(0, recordHistory: false);
      return;
    }
    final now = DateTime.now();
    if (_lastBackPressedAt == null ||
        now.difference(_lastBackPressedAt!) > const Duration(seconds: 2)) {
      _lastBackPressedAt = now;
      AppToast.info(context, 'Tekan kembali sekali lagi untuk keluar.');
      return;
    }
    SystemNavigator.pop();
  }

  @override
  void initState() {
    super.initState();
    _loadHub();
    if (widget.user.canOperateCater) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        ref.read(caterDataProvider.notifier).pullFromServer();
      });
    }
    _checkAutoUpdate();
  }

  Future<void> _checkAutoUpdate() async {
    if (_updateChecked) return;
    _updateChecked = true;
    final res = await ref.read(appUpdateServiceProvider).checkForUpdate();
    if (res.update != null && mounted) {
      await AppUpdateService.showUpdateDialog(context, res.update!);
    }
  }

  Future<void> _loadHub({String? periode}) async {
    setState(() {
      _loadingHub = true;
      _hubError = null;
    });
    try {
      final res = await ref.read(apiClientProvider).getJson(
            '/api/v1/hub/summary',
            queryParameters: periode != null ? {'periode': periode} : null,
          );
      if (!mounted) return;
      setState(() {
        _hub = Map<String, dynamic>.from(res['data'] as Map);
        _loadingHub = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _hubError = e.toString();
        _loadingHub = false;
      });
    }
  }

  List<_AdaptiveNavTab> _buildNavTabs(CaterUser user) {
    final unread = (_hub['unread_notifications_count'] as num? ??
            user.unreadNotificationsCount)
        .toInt();
    final pimp = _hub['pimpinan'] is Map
        ? Map<String, dynamic>.from(_hub['pimpinan'] as Map)
        : const <String, dynamic>{};
    final bend = _hub['bendahara'] is Map
        ? Map<String, dynamic>.from(_hub['bendahara'] as Map)
        : const <String, dynamic>{};

    final pimpPending = ((pimp['tarif_menunggu'] as num? ?? 0).toInt() +
        (pimp['koreksi_menunggu'] as num? ?? 0).toInt());
    final bendPending = (bend['cater_belum_setor'] as num? ?? 0).toInt();

    // Kasus 1: Single Role Pimpinan
    if (!user.isMultiRole && user.isPimpinan) {
      return [
        const _AdaptiveNavTab(
          id: 'beranda',
          label: 'Beranda',
          icon: Icons.dashboard_outlined,
          selectedIcon: Icons.dashboard_rounded,
        ),
        const _AdaptiveNavTab(
          id: 'pimpinan_analitik',
          label: 'Analitik',
          icon: Icons.analytics_outlined,
          selectedIcon: Icons.analytics_rounded,
        ),
        _AdaptiveNavTab(
          id: 'pimpinan_audit',
          label: 'Audit',
          icon: Icons.verified_user_outlined,
          selectedIcon: Icons.verified_user_rounded,
          badgeCount: pimpPending,
        ),
        const _AdaptiveNavTab(
          id: 'pimpinan_laporan',
          label: 'Laporan',
          icon: Icons.assessment_outlined,
          selectedIcon: Icons.assessment_rounded,
        ),
        const _AdaptiveNavTab(
          id: 'akun',
          label: 'Akun',
          icon: Icons.person_outline_rounded,
          selectedIcon: Icons.person_rounded,
        ),
      ];
    }

    // Kasus 2: Single Role Bendahara
    if (!user.isMultiRole && user.isBendahara) {
      final gatewayOn = _paymentGatewayEnabled(user);
      return [
        const _AdaptiveNavTab(
          id: 'beranda',
          label: 'Beranda',
          icon: Icons.dashboard_outlined,
          selectedIcon: Icons.dashboard_rounded,
        ),
        _AdaptiveNavTab(
          id: 'bendahara_setoran',
          label: 'Setoran',
          icon: Icons.account_balance_wallet_outlined,
          selectedIcon: Icons.account_balance_wallet_rounded,
          badgeCount: bendPending,
        ),
        const _AdaptiveNavTab(
          id: 'bendahara_tunggakan',
          label: 'Tunggakan',
          icon: Icons.receipt_long_outlined,
          selectedIcon: Icons.receipt_long_rounded,
        ),
        if (gatewayOn)
          const _AdaptiveNavTab(
            id: 'bendahara_cashless',
            label: 'Cashless',
            icon: Icons.qr_code_2_rounded,
            selectedIcon: Icons.qr_code_2_rounded,
          ),
        const _AdaptiveNavTab(
          id: 'akun',
          label: 'Akun',
          icon: Icons.person_outline_rounded,
          selectedIcon: Icons.person_rounded,
        ),
      ];
    }

    // Kasus 3: Single Role Admin
    if (!user.isMultiRole && user.isAdmin) {
      return [
        const _AdaptiveNavTab(
          id: 'beranda',
          label: 'Beranda',
          icon: Icons.dashboard_outlined,
          selectedIcon: Icons.dashboard_rounded,
        ),
        const _AdaptiveNavTab(
          id: 'admin_pelanggan',
          label: 'Pelanggan',
          icon: Icons.people_outline_rounded,
          selectedIcon: Icons.people_rounded,
        ),
        const _AdaptiveNavTab(
          id: 'admin_periode',
          label: 'Periode',
          icon: Icons.calendar_month_outlined,
          selectedIcon: Icons.calendar_month_rounded,
        ),
        const _AdaptiveNavTab(
          id: 'admin_users',
          label: 'Pengguna',
          icon: Icons.manage_accounts_outlined,
          selectedIcon: Icons.manage_accounts_rounded,
        ),
        const _AdaptiveNavTab(
          id: 'akun',
          label: 'Akun',
          icon: Icons.person_outline_rounded,
          selectedIcon: Icons.person_rounded,
        ),
      ];
    }

    // Kasus 4: MULTI-ROLE (contoh: Gunadi = Pimpinan + Bendahara, atau Admin + Cater)
    // Selalu maksimal 5 tab: Beranda (seluruh section role) + maks 2 pintasan teratas + Notifikasi + Akun
    final tabs = <_AdaptiveNavTab>[
      const _AdaptiveNavTab(
        id: 'beranda',
        label: 'Beranda',
        icon: Icons.grid_view_outlined,
        selectedIcon: Icons.grid_view_rounded,
      ),
    ];

    final shortcuts = <_AdaptiveNavTab>[];
    if (user.isPimpinan) {
      shortcuts.add(_AdaptiveNavTab(
        id: 'pimpinan_audit',
        label: 'Persetujuan',
        icon: Icons.verified_user_outlined,
        selectedIcon: Icons.verified_user_rounded,
        badgeCount: pimpPending,
      ));
    }
    if (user.isBendahara) {
      shortcuts.add(_AdaptiveNavTab(
        id: 'bendahara_setoran',
        label: 'Setoran',
        icon: Icons.account_balance_wallet_outlined,
        selectedIcon: Icons.account_balance_wallet_rounded,
        badgeCount: bendPending,
      ));
    }
    if (user.isAdmin) {
      shortcuts.add(const _AdaptiveNavTab(
        id: 'admin_pelanggan',
        label: 'Pelanggan',
        icon: Icons.people_outline_rounded,
        selectedIcon: Icons.people_rounded,
      ));
    }
    if (user.isCater) {
      shortcuts.add(const _AdaptiveNavTab(
        id: 'cater_workspace',
        label: 'Catat',
        icon: Icons.speed_outlined,
        selectedIcon: Icons.speed_rounded,
      ));
    }

    tabs.addAll(shortcuts.take(2));
    tabs.add(_AdaptiveNavTab(
      id: 'notifikasi',
      label: 'Notifikasi',
      icon: Icons.notifications_outlined,
      selectedIcon: Icons.notifications_rounded,
      badgeCount: unread,
    ));
    tabs.add(const _AdaptiveNavTab(
      id: 'akun',
      label: 'Akun',
      icon: Icons.person_outline_rounded,
      selectedIcon: Icons.person_rounded,
    ));
    return tabs;
  }

  Widget _buildTabBody(String tabId, CaterUser user, bool hasNotifTab) {
    switch (tabId) {
      case 'beranda':
        return _buildUnifiedBeranda(user, hasNotifTab: hasNotifTab);
      case 'pimpinan_analitik':
        return const PimpinanDashboardScreen(embedded: true);
      case 'pimpinan_audit':
        return const PimpinanAuditScreen(embedded: true);
      case 'pimpinan_laporan':
        return const PimpinanLaporanScreen(embedded: true);
      case 'bendahara_setoran':
        return const BendaharaSetoranScreen(embedded: true);
      case 'bendahara_tunggakan':
        return const BendaharaTunggakanScreen(embedded: true);
      case 'bendahara_cashless':
        return const BendaharaCashlessScreen(embedded: true);
      case 'admin_pelanggan':
        return const AdminPelangganScreen(embedded: true);
      case 'admin_periode':
        return const AdminPeriodeScreen(embedded: true);
      case 'admin_users':
        return const AdminUsersScreen(embedded: true);
      case 'cater_workspace':
        return _buildCaterLaunchTab();
      case 'notifikasi':
        return const NotificationsScreen(embedded: true);
      case 'akun':
        return AccountTabView(user: user);
      default:
        return _buildUnifiedBeranda(user, hasNotifTab: hasNotifTab);
    }
  }

  static Color _roleBadgeColor(String role) {
    switch (role) {
      case 'pimpinan':
        return const Color(0xFF4F46E5);
      case 'bendahara':
        return const Color(0xFF0F9D58);
      case 'admin':
        return const Color(0xFF0959B8);
      case 'cater':
        return const Color(0xFF0D9488);
      default:
        return const Color(0xFF475569);
    }
  }

  static String _roleShortLabel(String role) {
    switch (role) {
      case 'pimpinan':
        return 'Pimpinan';
      case 'bendahara':
        return 'Bendahara';
      case 'admin':
        return 'Admin TU';
      case 'cater':
        return 'Cater';
      default:
        return role;
    }
  }

  bool _requireTarifApproval(CaterUser user) {
    final hubSettings = _hub['app_settings'];
    if (hubSettings is Map && hubSettings.containsKey('require_tarif_approval')) {
      final v = hubSettings['require_tarif_approval'];
      return v == true || v == 1 || v == '1';
    }
    return user.requireTarifApproval;
  }

  bool _paymentGatewayEnabled(CaterUser user) {
    final hubSettings = _hub['app_settings'];
    if (hubSettings is Map &&
        hubSettings.containsKey('payment_gateway_enabled')) {
      final v = hubSettings['payment_gateway_enabled'];
      return v == true || v == 1 || v == '1';
    }
    return user.paymentGatewayEnabled;
  }

  Widget _buildUnifiedBeranda(CaterUser user, {required bool hasNotifTab}) {
    final scheme = Theme.of(context).colorScheme;
    final api = ref.read(apiClientProvider);
    final topInset = MediaQuery.of(context).padding.top;
    final periode = (_hub['periode'] ?? '').toString();
    final unread = (_hub['unread_notifications_count'] as num? ?? 0).toInt();
    final pimp = _hub['pimpinan'] is Map
        ? Map<String, dynamic>.from(_hub['pimpinan'] as Map)
        : null;
    final bend = _hub['bendahara'] is Map
        ? Map<String, dynamic>.from(_hub['bendahara'] as Map)
        : null;
    final adm = _hub['admin'] is Map
        ? Map<String, dynamic>.from(_hub['admin'] as Map)
        : null;
    final requireTarifAcc = _requireTarifApproval(user);
    final resolvedAvatar = api.resolveMediaUrl(user.avatarUrl);

    final showPimpinan =
        user.isPimpinan && (_roleFilter == 'all' || _roleFilter == 'pimpinan');
    final showBendahara = user.isBendahara &&
        (_roleFilter == 'all' || _roleFilter == 'bendahara');
    final showAdmin =
        user.isAdmin && (_roleFilter == 'all' || _roleFilter == 'admin');
    final showCater = (user.isCater || user.isAdmin) &&
        (_roleFilter == 'all' || _roleFilter == 'cater');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Sky Horizon Sticky Hero Header (Tanpa Badge Peran & Tanpa KPI Strip) ──
        SkyHorizonHeader(
          roundedBottom: true,
          padding: EdgeInsets.fromLTRB(16, topInset + 12, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  SkyUserAvatar(
                    name: user.name,
                    avatarUrl: resolvedAvatar,
                    size: 42,
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          periode.isNotEmpty
                              ? 'Periode ${BillingCalculator.formatPeriode(periode, includeCode: false)}'
                              : 'SiTirta • KP-SPAMS Tirta Tama',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.8,
                            color: Colors.white.withValues(alpha: 0.86),
                          ),
                        ),
                      ],
                    ),
                  ),
                  SkyHeaderIconButton(
                    icon: Icons.search_rounded,
                    tooltip: 'Pencarian Cepat Pelanggan',
                    onPressed: () => showGlobalQuickSearchSheet(context, ref),
                  ),
                  const SizedBox(width: 6),
                  if (!hasNotifTab) ...[
                    SkyHeaderIconButton(
                      icon: Icons.notifications_outlined,
                      tooltip: 'Notifikasi',
                      badgeCount: unread,
                      onPressed: () => context.push('/notifications'),
                    ),
                    const SizedBox(width: 6),
                  ],
                  SkyHeaderIconButton(
                    icon: Icons.refresh_rounded,
                    tooltip: 'Muat Ulang Ringkasan',
                    loading: _loadingHub,
                    onPressed: _loadHub,
                  ),
                ],
              ),
              if (_hubError != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Gagal memuat ringkasan server: $_hubError',
                  style: const TextStyle(fontSize: 11.8, color: Color(0xFFFFD6CE)),
                ),
              ],
            ],
          ),
        ),

        // ── Scrollable Menu Sections ──
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadHub,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                if (user.isMultiRole) ...[
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _roleFilterChip('Semua Peran', 'all', scheme.primary),
                        ...user.effectiveRoles.map(
                          (r) => Padding(
                            padding: const EdgeInsets.only(left: 6),
                            child: _roleFilterChip(
                              _roleShortLabel(r),
                              r,
                              _roleBadgeColor(r),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // ── SECTION PIMPINAN ──
                if (showPimpinan) ...[
                  _buildRoleSectionHeader(
                    title: 'Menu Pimpinan (Ketua)',
                    subtitle: 'Analitik, audit & laporan strategis',
                    icon: Icons.workspace_premium_rounded,
                    accent: _roleBadgeColor('pimpinan'),
                  ),
                  const SizedBox(height: 8),
                  _buildActionGrid([
                    _HubAction(
                      title: 'Analitik & Grafik',
                      subtitle: 'KPI, kanal bayar & pertumbuhan',
                      icon: Icons.analytics_rounded,
                      color: _roleBadgeColor('pimpinan'),
                      onTap: () => context.push('/pimpinan/dashboard'),
                    ),
                    if (requireTarifAcc)
                      _HubAction(
                        title: 'Persetujuan Tarif',
                        subtitle: 'Setujui / tolak versi tarif',
                        icon: Icons.price_change_rounded,
                        color: _roleBadgeColor('pimpinan'),
                        badge: (pimp?['tarif_menunggu'] as num? ?? 0).toInt(),
                        onTap: () => context.push('/pimpinan/tarif'),
                      ),
                    _HubAction(
                      title: 'Koreksi & Audit',
                      subtitle: 'Persetujuan final & log',
                      icon: Icons.verified_user_rounded,
                      color: _roleBadgeColor('pimpinan'),
                      badge: (pimp?['koreksi_menunggu'] as num? ?? 0).toInt(),
                      onTap: () => context.push('/pimpinan/audit'),
                    ),
                    _HubAction(
                      title: 'Laporan Strategis',
                      subtitle: 'Unduh PDF kop & Excel',
                      icon: Icons.assessment_rounded,
                      color: _roleBadgeColor('pimpinan'),
                      onTap: () => context.push('/pimpinan/laporan'),
                    ),
                  ]),
                  const SizedBox(height: 16),
                ],

                // ── SECTION BENDAHARA ──
                if (showBendahara) ...[
                  _buildRoleSectionHeader(
                    title: 'Menu Bendahara',
                    subtitle: 'Verifikasi setoran FIFO, bayar tunai, Cashless & rekap',
                    icon: Icons.account_balance_wallet_rounded,
                    accent: _roleBadgeColor('bendahara'),
                  ),
                  const SizedBox(height: 8),
                  _buildActionGrid([
                    _HubAction(
                      title: 'Verifikasi Setoran',
                      subtitle: 'Terima kas tunai Cater FIFO',
                      icon: Icons.fact_check_rounded,
                      color: _roleBadgeColor('bendahara'),
                      badge: (bend?['cater_belum_setor'] as num? ?? 0).toInt(),
                      onTap: () => context.push('/bendahara/setoran'),
                    ),
                    _HubAction(
                      title: 'Pelanggan & Bayar',
                      subtitle: 'Terima bayar bulanan kantor',
                      icon: Icons.payments_rounded,
                      color: _roleBadgeColor('bendahara'),
                      onTap: () => context.push('/bendahara/pelanggan'),
                    ),
                    _HubAction(
                      title: 'Daftar Tunggakan',
                      subtitle: 'Tagihan belum bayar warga',
                      icon: Icons.receipt_long_rounded,
                      color: _roleBadgeColor('bendahara'),
                      badge:
                          (bend?['pelanggan_menunggak'] as num? ?? 0).toInt(),
                      onTap: () => context.push('/bendahara/tunggakan'),
                    ),
                    if (_paymentGatewayEnabled(user))
                      _HubAction(
                        title: 'Cashless QRIS',
                        subtitle: 'Rekonsiliasi & konfirmasi QRIS',
                        icon: Icons.qr_code_2_rounded,
                        color: _roleBadgeColor('bendahara'),
                        badge: (bend?['cashless_pending'] as num? ?? 0).toInt(),
                        onTap: () => context.push('/bendahara/midtrans'),
                      ),
                    _HubAction(
                      title: 'Rekap Kas Bulanan',
                      subtitle: 'Ekspor PDF & Excel resmi',
                      icon: Icons.summarize_rounded,
                      color: _roleBadgeColor('bendahara'),
                      onTap: () => context.push('/bendahara/rekap'),
                    ),
                  ]),
                  const SizedBox(height: 16),
                ],

                // ── SECTION ADMIN (TATA USAHA) ──
                if (showAdmin) ...[
                  _buildRoleSectionHeader(
                    title: 'Menu Admin (Tata Usaha)',
                    subtitle: 'Master pelanggan, pengguna, periode & konfigurasi',
                    icon: Icons.admin_panel_settings_rounded,
                    accent: _roleBadgeColor('admin'),
                  ),
                  const SizedBox(height: 8),
                  _buildActionGrid([
                    _HubAction(
                      title: 'Master Pelanggan',
                      subtitle: '${adm?['total_pelanggan'] ?? 0} pelanggan terdaftar',
                      icon: Icons.people_rounded,
                      color: _roleBadgeColor('admin'),
                      onTap: () => context.push('/admin/pelanggan'),
                    ),
                    _HubAction(
                      title: 'Pengguna',
                      subtitle: 'Atur akun, telepon & peran',
                      icon: Icons.manage_accounts_rounded,
                      color: _roleBadgeColor('admin'),
                      onTap: () => context.push('/admin/users'),
                    ),
                    _HubAction(
                      title: 'Periode Pencatatan',
                      subtitle: 'Buka, tutup & statistik',
                      icon: Icons.calendar_month_rounded,
                      color: _roleBadgeColor('admin'),
                      onTap: () => context.push('/admin/periode'),
                    ),
                    _HubAction(
                      title: 'Jalur & Cater',
                      subtitle: 'Wilayah & penugasan petugas',
                      icon: Icons.alt_route_rounded,
                      color: _roleBadgeColor('admin'),
                      onTap: () => context.push('/admin/jalur'),
                    ),
                    _HubAction(
                      title: requireTarifAcc
                          ? 'Usulan Tarif'
                          : 'Kelola Tarif Dasar',
                      subtitle: requireTarifAcc
                          ? 'Ajukan tarif baru ke Pimpinan'
                          : 'Tetapkan tarif langsung aktif',
                      icon: Icons.sell_rounded,
                      color: _roleBadgeColor('admin'),
                      onTap: () => context.push('/admin/tarif'),
                    ),
                    _HubAction(
                      title: 'Laporan Salah Catat',
                      subtitle: 'Verifikasi & teruskan Pimpinan',
                      icon: Icons.report_problem_rounded,
                      color: _roleBadgeColor('admin'),
                      badge: (adm?['koreksi_meter_menunggu'] as num? ?? 0).toInt(),
                      onTap: () => context.push('/admin/koreksi'),
                    ),
                    _HubAction(
                      title: 'Konfigurasi Sistem',
                      subtitle: 'Tarif, periode & akses Cater',
                      icon: Icons.tune_rounded,
                      color: _roleBadgeColor('admin'),
                      onTap: () async {
                        await context.push('/admin/settings');
                        if (mounted) await _loadHub();
                      },
                    ),
                    _HubAction(
                      title: 'Sistem & Backup VPS',
                      subtitle: 'Status server, SQL & cache',
                      icon: Icons.dns_rounded,
                      color: _roleBadgeColor('admin'),
                      onTap: () => context.push('/admin/sistem'),
                    ),
                  ]),
                  const SizedBox(height: 16),
                ],

                // ── SECTION CATER (JIKA MULTI-ROLE MEMILIKI PERAN CATER) ──
                if (showCater) ...[
                  _buildRoleSectionHeader(
                    title: 'Menu Pencatat Meter (Cater)',
                    subtitle: 'Operasional lapangan offline SQLite & Thermal 58mm',
                    icon: Icons.speed_rounded,
                    accent: _roleBadgeColor('cater'),
                  ),
                  const SizedBox(height: 8),
                  _buildActionGrid([
                    _HubAction(
                      title: 'Workspace Cater',
                      subtitle: 'Catat meter, belum bayar & setoran',
                      icon: Icons.water_drop_rounded,
                      color: _roleBadgeColor('cater'),
                      onTap: () => context.push('/cater-workspace'),
                    ),
                    _HubAction(
                      title: 'Sinkronisasi SQLite',
                      subtitle: 'Antrean offline & pull server',
                      icon: Icons.storage_rounded,
                      color: _roleBadgeColor('cater'),
                      badge: ref.watch(caterDataProvider).pendingQueue.length,
                      onTap: () => context.push('/sync'),
                    ),
                  ]),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _roleFilterChip(String label, String value, Color accent) {
    final active = _roleFilter == value;
    return ChoiceChip(
      label: Text(label,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
      selected: active,
      selectedColor: accent.withValues(alpha: 0.16),
      onSelected: (_) => setState(() => _roleFilter = value),
    );
  }

  Widget _buildRoleSectionHeader({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color accent,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, size: 17, color: accent),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    TextStyle(fontSize: 11.2, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActionGrid(List<_HubAction> actions) {
    final scheme = Theme.of(context).colorScheme;
    return GridView.builder(
      padding: EdgeInsets.zero,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 1.72,
      ),
      itemCount: actions.length,
      itemBuilder: (context, idx) {
        final a = actions[idx];
        return Card(
          margin: EdgeInsets.zero,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: a.onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: a.color.withValues(alpha: 0.13),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(a.icon, size: 18, color: a.color),
                      ),
                      const Spacer(),
                      if (a.badge > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.error,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${a.badge}',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    a.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    a.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 10.8, color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCaterLaunchTab() {
    return SkyHorizonPageShell(
      title: 'Workspace Cater',
      subtitle: 'Operasional lapangan offline SQLite & Thermal 58mm',
      embedded: true,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const WaterDialogIconBadge(icon: Icons.speed_rounded),
                  const SizedBox(height: 12),
                  const Text(
                    'Workspace Pencatat Meter (Cater)',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Buka tampilan lapangan khusus Cater untuk catat meter, kelola belum bayar, cetak struk 58mm, dan setoran.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () => context.push('/cater-workspace'),
                    icon: const Icon(Icons.open_in_new_rounded),
                    label: const Text('Buka Workspace Cater'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(caterAuthProvider).user ?? widget.user;
    final tabs = _buildNavTabs(user);
    final safeIdx = _selectedIndex.clamp(0, tabs.length - 1);
    final activeTab = tabs[safeIdx];
    final hasNotifTab = tabs.any((t) => t.id == 'notifikasi');

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBackNavigation();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          body: AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            reverseDuration: const Duration(milliseconds: 180),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              final isIncoming = child.key == ValueKey(activeTab.id);
              final beginOffset = Offset(
                isIncoming ? 0.055 * _tabSlideDir : -0.04 * _tabSlideDir,
                0,
              );
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: beginOffset,
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              );
            },
            child: KeyedSubtree(
              key: ValueKey(activeTab.id),
              child: _buildTabBody(activeTab.id, user, hasNotifTab),
            ),
          ),
          bottomNavigationBar: Container(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFF234162)
                      : const Color(0xFFBDD5EE),
                ),
              ),
            ),
            child: NavigationBar(
              selectedIndex: safeIdx,
              onDestinationSelected: (idx) => _selectTab(idx),
              destinations: tabs.map((t) {
                Widget iconWidget = Icon(t.icon);
                Widget selectedWidget = Icon(t.selectedIcon);
                if (t.badgeCount > 0) {
                  iconWidget = Badge.count(count: t.badgeCount, child: iconWidget);
                  selectedWidget =
                      Badge.count(count: t.badgeCount, child: selectedWidget);
                }
                return NavigationDestination(
                  icon: iconWidget,
                  selectedIcon: selectedWidget,
                  label: t.label,
                );
              }).toList(),
            ),
          ),
        ),
      ),
    );
  }
}

class _HubAction {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final int badge;
  final VoidCallback onTap;

  const _HubAction({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    this.badge = 0,
    required this.onTap,
  });
}
