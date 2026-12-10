import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../../core/theme/app_theme.dart';

/// Animación del ejercicio: arranca sola, en bucle y sin sonido.
/// Un toque la pausa o la reanuda.
class ExerciseAnimation extends StatefulWidget {
  const ExerciseAnimation({super.key, required this.url, this.placeholder});

  final String url;

  /// Imagen o widget mientras carga o si falla.
  final Widget? placeholder;

  @override
  State<ExerciseAnimation> createState() => _ExerciseAnimationState();
}

class _ExerciseAnimationState extends State<ExerciseAnimation> {
  late final VideoPlayerController _controller =
      VideoPlayerController.networkUrl(
        Uri.parse(widget.url),
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    try {
      await _controller.initialize();
      await _controller.setLooping(true);
      await _controller.setVolume(0);
      await _controller.play();
    } catch (_) {
      _failed = true;
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() {
      _controller.value.isPlaying ? _controller.pause() : _controller.play();
    });
  }

  @override
  Widget build(BuildContext context) {
    final ready = _controller.value.isInitialized && !_failed;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: ColoredBox(
        color: AppColors.black,
        child: AspectRatio(
          aspectRatio: 1,
          child: ready
              ? GestureDetector(
                  onTap: _toggle,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      FittedBox(
                        fit: BoxFit.cover,
                        child: SizedBox(
                          width: _controller.value.size.width,
                          height: _controller.value.size.height,
                          child: VideoPlayer(_controller),
                        ),
                      ),
                      if (!_controller.value.isPlaying)
                        const Center(
                          child: Icon(
                            Icons.play_circle_fill,
                            size: 72,
                            color: Colors.white70,
                          ),
                        ),
                    ],
                  ),
                )
              : Stack(
                  fit: StackFit.expand,
                  children: [
                    ?widget.placeholder,
                    Center(
                      child: _failed
                          ? const Text(
                              'No se pudo cargar la animación',
                              style: TextStyle(color: AppColors.grey),
                            )
                          : const CircularProgressIndicator(),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
