import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/application/auth_controller.dart';
import '../data/check_in_repository.dart';
import '../domain/check_in_models.dart';

/// QR que el cliente muestra en recepción. Se renueva solo antes de vencer,
/// para que una captura de pantalla no sirva más tarde.
class MyQrPage extends ConsumerStatefulWidget {
  const MyQrPage({super.key});

  @override
  ConsumerState<MyQrPage> createState() => _MyQrPageState();
}

class _MyQrPageState extends ConsumerState<MyQrPage>
    with WidgetsBindingObserver {
  /// Se pide uno nuevo unos segundos antes de que venza.
  static const _refreshMargin = 8;

  QrToken? _qr;

  /// Segundos de vigencia que le quedan al QR mostrado.
  int _secondsLeft = 0;
  String? _error;
  Timer? _ticker;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  void _tick() {
    if (!mounted || _qr == null) return;
    setState(() => _secondsLeft = (_secondsLeft - 1).clamp(0, 9999));
    if (_secondsLeft <= _refreshMargin && !_loading) _load();
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final qr = await ref.read(checkInRepositoryProvider).qrToken();
      if (!mounted) return;
      setState(() {
        _qr = qr;
        _secondsLeft = qr.expiresIn;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = ApiException.from(e).message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = ref.watch(authControllerProvider).value;
    final qr = _qr;

    return Scaffold(
      appBar: AppBar(title: const Text('Mi QR de ingreso')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                children: [
                  if (user != null)
                    Text(user.fullName, style: theme.textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text(
                    'Muestra este código en recepción',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 24),
                  AspectRatio(
                    aspectRatio: 1,
                    child: Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        // Fondo blanco: los lectores leen mejor el QR oscuro sobre claro.
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: AppColors.red, width: 3),
                      ),
                      child: qr == null
                          ? Center(
                              child: _error == null
                                  ? const CircularProgressIndicator()
                                  : const Icon(
                                      Icons.qr_code_2,
                                      size: 96,
                                      color: Colors.black26,
                                    ),
                            )
                          : QrImageView(
                              key: const Key('qr'),
                              data: qr.token,
                              padding: EdgeInsets.zero,
                              backgroundColor: Colors.white,
                              eyeStyle: const QrEyeStyle(
                                eyeShape: QrEyeShape.square,
                                color: Colors.black,
                              ),
                              dataModuleStyle: const QrDataModuleStyle(
                                dataModuleShape: QrDataModuleShape.square,
                                color: Colors.black,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (_error != null) ...[
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.tonal(
                      onPressed: _load,
                      child: const Text('Reintentar'),
                    ),
                  ] else if (qr != null)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.autorenew,
                          size: 18,
                          color: AppColors.grey,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Se actualiza en ${(_secondsLeft - _refreshMargin).clamp(0, 9999)} s',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
