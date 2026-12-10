import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../data/check_in_repository.dart';
import '../domain/check_in_models.dart';
import 'check_in_result_view.dart';

/// Recepción: escanea el QR del cliente y muestra si puede entrar.
class ScanPage extends ConsumerStatefulWidget {
  const ScanPage({super.key});

  @override
  ConsumerState<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends ConsumerState<ScanPage> {
  final _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _onDetect(BarcodeCapture capture) async {
    final raw = capture.barcodes.firstOrNull?.rawValue;
    if (_busy || raw == null || raw.isEmpty) return;
    setState(() => _busy = true);
    await _controller.stop();

    CheckInResult? result;
    ApiException? error;
    try {
      result = await ref.read(checkInRepositoryProvider).scan(raw);
      await (result.allowed
          ? HapticFeedback.mediumImpact()
          : HapticFeedback.heavyImpact());
    } catch (e) {
      error = ApiException.from(e);
      await HapticFeedback.heavyImpact();
    }
    if (!mounted) return;
    final pay = await showCheckInResult(
      context,
      result: result,
      error: error,
      offerPayment: true,
    );
    // Rechazado por falta de plan: se cobra sin salir del flujo de recepción.
    if (pay && result != null && mounted) {
      await context.push(Routes.newPayment, extra: result.person.asClient());
    }

    if (!mounted) return;
    setState(() => _busy = false);
    await _controller.start();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Escanear ingreso'),
        actions: [
          IconButton(
            tooltip: 'Linterna',
            icon: const Icon(Icons.flashlight_on_outlined),
            onPressed: () => _controller.toggleTorch(),
          ),
          IconButton(
            tooltip: 'Cambiar cámara',
            icon: const Icon(Icons.cameraswitch_outlined),
            onPressed: () => _controller.switchCamera(),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                MobileScanner(
                  controller: _controller,
                  onDetect: _onDetect,
                  errorBuilder: (context, error) => _CameraError(error),
                ),
                const _ScanFrame(),
                if (_busy)
                  const ColoredBox(
                    color: Colors.black54,
                    child: Center(child: CircularProgressIndicator()),
                  ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        foregroundColor: AppColors.white,
                      ),
                      onPressed: () => context.push(Routes.manualCheckIn),
                      icon: const Icon(Icons.person_search_outlined),
                      label: const Text('Sin QR'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        foregroundColor: AppColors.white,
                      ),
                      onPressed: () => context.push(Routes.todayCheckIns),
                      icon: const Icon(Icons.list_alt_outlined),
                      label: const Text('Ingresos de hoy'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Marco rojo que indica dónde poner el QR.
class _ScanFrame extends StatelessWidget {
  const _ScanFrame();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, box) {
          final side = (box.biggest.shortestSide * 0.68).clamp(180.0, 340.0);
          return Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: side,
                height: side,
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.red, width: 4),
                  borderRadius: BorderRadius.circular(24),
                ),
              ),
              const SizedBox(height: 20),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text('Apunta al QR del cliente'),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CameraError extends StatelessWidget {
  const _CameraError(this.error);
  final MobileScannerException error;

  @override
  Widget build(BuildContext context) {
    final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;
    return ColoredBox(
      color: AppColors.black,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.no_photography_outlined,
                size: 56,
                color: AppColors.grey,
              ),
              const SizedBox(height: 16),
              Text(
                denied
                    ? 'Permite el acceso a la cámara en los ajustes del teléfono para escanear.'
                    : 'No se pudo abrir la cámara. Puedes registrar el ingreso con "Sin QR".',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
