import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/config/api_config.dart';
import '../../core/services/app_update_service.dart';
import '../../core/widgets/water_ui_widgets.dart';
import '../providers/cater_providers.dart';

/// Layar Login Mobile Cater — 100% persis Mockup Login Android KP-SPAMS Tirta Tama
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  late final TextEditingController _serverController;
  bool _obscurePassword = true;
  bool _showServerField = false;

  @override
  void initState() {
    super.initState();
    final savedUrl = ref.read(localCacheProvider).readBaseUrl() ?? ApiConfig.defaultBaseUrl;
    _serverController = TextEditingController(text: savedUrl);
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    _serverController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final ok = await ref.read(caterAuthProvider.notifier).login(
          username: _usernameController.text,
          password: _passwordController.text,
          baseUrl: _serverController.text,
        );
    if (ok && mounted) {
      await ref.read(caterDataProvider.notifier).pullFromServer();
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(caterAuthProvider);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: scheme.surface,
      body: Stack(
        children: [
          const Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: WaterHorizonBackground(height: 190, primaryOpacity: 0.10, secondaryOpacity: 0.06),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(22, 26, 22, 22),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Logo Resmi KP-SPAMS Tirta Tama berbingkai tonal air
                            Center(
                              child: Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: scheme.primaryContainer,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: scheme.primary.withValues(alpha: 0.25)),
                                ),
                                child: ClipOval(
                                  child: Image.asset(
                                    'assets/images/logo_tirta_tama.png',
                                    width: 78,
                                    height: 78,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              ),
                            ),
                    const SizedBox(height: 16),
                    Text(
                      'KP-SPAMS Tirta Tama',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Aplikasi Lapangan Cater • Unit Teknis',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 28),

                    if (auth.errorMessage != null) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: scheme.errorContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          auth.errorMessage!,
                          style: TextStyle(
                            color: scheme.onErrorContainer,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    Text(
                      'Username Petugas',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _usernameController,
                      textInputAction: TextInputAction.next,
                      style: TextStyle(color: scheme.onSurface),
                      decoration: const InputDecoration(
                        hintText: 'contoh: cater1',
                        prefixIcon: Icon(Icons.person_outline_rounded),
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Username wajib diisi' : null,
                    ),
                    const SizedBox(height: 16),

                    Text(
                      'Kata Sandi',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextFormField(
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      textInputAction: TextInputAction.done,
                      style: TextStyle(color: scheme.onSurface),
                      onFieldSubmitted: (_) => _submit(),
                      decoration: InputDecoration(
                        hintText: 'Masukkan kata sandi',
                        suffixIcon: IconButton(
                          onPressed: () =>
                              setState(() => _obscurePassword = !_obscurePassword),
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                        ),
                      ),
                      validator: (v) =>
                          (v == null || v.isEmpty) ? 'Kata sandi wajib diisi' : null,
                    ),

                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: auth.isLoading ? null : _submit,
                      child: auth.isLoading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('Masuk'),
                    ),

                    const SizedBox(height: 16),
                    // Pill Offline SQLite (Persis Mockup)
                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainer,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: scheme.outlineVariant),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.storage_rounded, size: 15, color: scheme.primary),
                            const SizedBox(width: 6),
                            Text(
                              'Mendukung Penyimpanan Offline SQLite',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),
                    Center(
                      child: TextButton.icon(
                        onPressed: () =>
                            setState(() => _showServerField = !_showServerField),
                        icon: const Icon(Icons.dns_outlined, size: 16),
                        label: Text(
                          _showServerField ? 'Sembunyikan Server API' : 'Atur Server API',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                    ),
                    if (_showServerField) ...[
                      TextFormField(
                        controller: _serverController,
                        keyboardType: TextInputType.url,
                        style: TextStyle(color: scheme.onSurface, fontSize: 13),
                        decoration: const InputDecoration(
                          labelText: 'URL Server VPS / API',
                          hintText: 'https://kpspams.belajaridn.com',
                          prefixIcon: Icon(Icons.cloud_outlined),
                        ),
                      ),
                    ],

                    const SizedBox(height: 24),
                    Text(
                      'Khusus 3 Petugas Pencatat Meter Unit Teknis\n${AppUpdateService.currentVersionLabel} • Unit Teknis KP-SPAMS Tirta Tama',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11.5,
                        height: 1.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
          ),
        ],
      ),
    );
  }
}
