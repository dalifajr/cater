import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/services/app_update_service.dart';
import '../../core/services/billing_calculator.dart';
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
  bool _loadingHub = true;
  String? _hubError;
  Map<String, dynamic> _hub = const {};
  String _roleFilter = 'all'; // all | pimpinan | bendahara | admin | cater
  bool _updateChecked = false;

  @override
  void initState() {
    super.initState();
    _loadHub();
    if (widget.user.isCater) {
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

  static String _initials(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((e) => e.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'U';
    if (parts.length == 1) {
      return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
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

  Widget _buildUnifiedBeranda(CaterUser user, {required bool hasNotifTab}) {
    final scheme = Theme.of(context).colorScheme;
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

    final showPimpinan = user.isPimpinan && (_roleFilter == 'all' || _roleFilter == 'pimpinan');
    final showBendahara = user.isBendahara && (_roleFilter == 'all' || _roleFilter == 'bendahara');
    final showAdmin = user.isAdmin && (_roleFilter == 'all' || _roleFilter == 'admin');
    final showCater = user.isCater && (_roleFilter == 'all' || _roleFilter == 'cater');

    return RefreshIndicator(
      onRefresh: _loadHub,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          // ── Sky Horizon Hero Header Tunggal (Varian F) ──
          SkyHorizonHeader(
            padding: EdgeInsets.fromLTRB(16, topInset + 12, 16, 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.5),
                          width: 1.5,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        _initials(user.name),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Wrap(
                            spacing: 5,
                            runSpacing: 4,
                            children: user.effectiveRoles.map((r) {
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(999),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.35),
                                  ),
                                ),
                                child: Text(
                                  _roleShortLabel(r),
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              );
                            }).toList(),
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
                const SizedBox(height: 14),
                if (periode.isNotEmpty)
                  Text(
                    'Periode Aktif: ${BillingCalculator.formatPeriode(periode)}',
                    style: TextStyle(
                      fontSize: 11.8,
                      color: Colors.white.withValues(alpha: 0.86),
                    ),
                  ),
                const SizedBox(height: 8),
                // Ringkasan KPI Cepat pada Header
                if (_loadingHub)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 10),
                    child: LinearProgressIndicator(
                      color: Colors.white,
                      backgroundColor: Colors.white24,
                    ),
                  )
                else if (_hubError != null)
                  Text(
                    'Gagal memuat ringkasan server: $_hubError',
                    style: const TextStyle(fontSize: 12, color: Color(0xFFFFD6CE)),
                  )
                else
                  _buildHeaderKpiStrip(pimp: pimp, bend: bend, adm: adm),
              ],
            ),
          ),

          // ── Lembar Melengkung Berisi Menu Terpisah Per Section Role ──
          SkyHorizonSheet(
            overlapTop: 22,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Filter Chip Lompat Peran (khusus Multi-Role)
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
                    const SizedBox(height: 14),
                  ],

                  // ── SECTION PIMPINAN ──
                  if (showPimpinan) ...[
                    _buildRoleSectionHeader(
                      title: 'Menu Pimpinan (Ketua)',
                      subtitle: 'Analitik, persetujuan tarif, audit & laporan strategis',
                      icon: Icons.workspace_premium_rounded,
                      accent: _roleBadgeColor('pimpinan'),
                    ),
                    const SizedBox(height: 10),
                    _buildActionGrid([
                      _HubAction(
                        title: 'Analitik & Grafik',
                        subtitle: 'KPI, kanal bayar & pertumbuhan',
                        icon: Icons.analytics_rounded,
                        color: _roleBadgeColor('pimpinan'),
                        onTap: () => context.push('/pimpinan/dashboard'),
                      ),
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
                    const SizedBox(height: 20),
                  ],

                  // ── SECTION BENDAHARA ──
                  if (showBendahara) ...[
                    _buildRoleSectionHeader(
                      title: 'Menu Bendahara',
                      subtitle: 'Verifikasi setoran FIFO, bayar tunai, Cashless & rekap',
                      icon: Icons.account_balance_wallet_rounded,
                      accent: _roleBadgeColor('bendahara'),
                    ),
                    const SizedBox(height: 10),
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
                        badge: (bend?['pelanggan_menunggak'] as num? ?? 0).toInt(),
                        onTap: () => context.push('/bendahara/tunggakan'),
                      ),
                      _HubAction(
                        title: 'Cashless Midtrans',
                        subtitle: 'Rekonsiliasi & sinkronisasi',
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
                    const SizedBox(height: 20),
                  ],

                  // ── SECTION ADMIN (TATA USAHA) ──
                  if (showAdmin) ...[
                    _buildRoleSectionHeader(
                      title: 'Menu Admin (Tata Usaha)',
                      subtitle: 'Master pelanggan, multi-role user, periode & sistem VPS',
                      icon: Icons.admin_panel_settings_rounded,
                      accent: _roleBadgeColor('admin'),
                    ),
                    const SizedBox(height: 10),
                    _buildActionGrid([
                      _HubAction(
                        title: 'Master Pelanggan',
                        subtitle: '${adm?['total_pelanggan'] ?? 0} pelanggan terdaftar',
                        icon: Icons.people_rounded,
                        color: _roleBadgeColor('admin'),
                        onTap: () => context.push('/admin/pelanggan'),
                      ),
                      _HubAction(
                        title: 'Pengguna & Multi-Role',
                        subtitle: 'Atur akun & peran ganda',
                        icon: Icons.manage_accounts_rounded,
                        color: _roleBadgeColor('admin'),
                        onTap: () => context.push('/admin/users'),
                      ),
                      _HubAction(
                        title: 'Periode Pencatatan',
                        subtitle: 'Buka, tutup & aktifkan',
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
                        title: 'Usulan Tarif',
                        subtitle: 'Ajukan tarif baru ke Pimpinan',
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
                        title: 'Sistem & Backup VPS',
                        subtitle: 'Status server, SQL & cache',
                        icon: Icons.dns_rounded,
                        color: _roleBadgeColor('admin'),
                        onTap: () => context.push('/admin/sistem'),
                      ),
                    ]),
                    const SizedBox(height: 20),
                  ],

                  // ── SECTION CATER (JIKA MULTI-ROLE MEMILIKI PERAN CATER) ──
                  if (showCater) ...[
                    _buildRoleSectionHeader(
                      title: 'Menu Pencatat Meter (Cater)',
                      subtitle: 'Operasional lapangan offline SQLite, QRIS & Thermal 58mm',
                      icon: Icons.speed_rounded,
                      accent: _roleBadgeColor('cater'),
                    ),
                    const SizedBox(height: 10),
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
      ),
    );
  }

  Widget _buildHeaderKpiStrip({
    Map<String, dynamic>? pimp,
    Map<String, dynamic>? bend,
    Map<String, dynamic>? adm,
  }) {
    final tiles = <Widget>[];
    if (pimp != null) {
      tiles.add(_headerKpiTile(
        'Kas Periode Ini',
        BillingCalculator.formatRupiah((pimp['total_diterima'] as num? ?? 0).toInt()),
        'Rasio ${pimp['rasio_penagihan'] ?? 0}%',
      ));
    }
    if (bend != null) {
      tiles.add(_headerKpiTile(
        'Sisa Setoran Cater',
        BillingCalculator.formatRupiah((bend['total_belum_disetor'] as num? ?? 0).toInt()),
        '${bend['cater_belum_setor'] ?? 0} Cater aktif',
      ));
    }
    if (adm != null && tiles.length < 2) {
      tiles.add(_headerKpiTile(
        'Pelanggan Aktif',
        '${adm['pelanggan_aktif'] ?? 0}',
        '${adm['total_jalur'] ?? 0} Jalur • ${adm['total_users'] ?? 0} Akun',
      ));
    }
    if (tiles.isEmpty) return const SizedBox.shrink();

    return Row(
      children: [
        for (var i = 0; i < tiles.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(child: tiles[i]),
        ],
      ],
    );
  }

  Widget _headerKpiTile(String label, String value, String sub) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.24)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: 0.85)),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10.5, color: Colors.white.withValues(alpha: 0.82)),
          ),
        ],
      ),
    );
  }

  Widget _roleFilterChip(String label, String value, Color accent) {
    final active = _roleFilter == value;
    return ChoiceChip(
      label: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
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
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 19, color: accent),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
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
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.52,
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
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: a.color.withValues(alpha: 0.13),
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(a.icon, size: 20, color: a.color),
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
                    style: const TextStyle(fontSize: 13.2, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    a.subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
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
    final user = widget.user;
    final tabs = _buildNavTabs(user);
    final safeIdx = _selectedIndex.clamp(0, tabs.length - 1);
    final activeTab = tabs[safeIdx];
    final hasNotifTab = tabs.any((t) => t.id == 'notifikasi');

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: KeyedSubtree(
            key: ValueKey(activeTab.id),
            child: _buildTabBody(activeTab.id, user, hasNotifTab),
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: safeIdx,
          onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
          destinations: tabs.map((t) {
            Widget iconWidget = Icon(t.icon);
            Widget selectedWidget = Icon(t.selectedIcon);
            if (t.badgeCount > 0) {
              iconWidget = Badge.count(count: t.badgeCount, child: iconWidget);
              selectedWidget = Badge.count(count: t.badgeCount, child: selectedWidget);
            }
            return NavigationDestination(
              icon: iconWidget,
              selectedIcon: selectedWidget,
              label: t.label,
            );
          }).toList(),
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
