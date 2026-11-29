import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../app/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../result/presentation/result_screen.dart';

/// Full-screen camera with a framing guide for the clock drawing.
class CaptureScreen extends StatefulWidget {
  const CaptureScreen({super.key});

  static const String routePath = '/capture';

  @override
  State<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends State<CaptureScreen> {
  CameraController? _controller;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Future<void> _initCamera() async {
    setState(() => _error = null);
    try {
      if (!kIsWeb && !(await Permission.camera.request()).isGranted) {
        setState(() => _error = 'Camera permission is needed to photograph the drawing.');
        return;
      }
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        setState(() => _error = 'No camera found on this device.');
        return;
      }
      final camera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(camera, ResolutionPreset.high, enableAudio: false, imageFormatGroup: ImageFormatGroup.jpeg);
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
    } catch (error) {
      if (mounted) setState(() => _error = 'Unable to start the camera.\n$error');
    }
  }

  Future<void> _capture() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized || _busy) return;
    setState(() => _busy = true);
    try {
      final photo = await controller.takePicture();
      await _analyse(photo);
    } catch (error) {
      _snack('Capture failed: $error');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _gallery() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 95);
    if (file != null) await _analyse(file);
  }

  Future<void> _analyse(XFile file) async {
    final payload = UploadPayload(bytes: await file.readAsBytes(), fileName: file.name);
    if (!mounted) return;
    context.pushReplacement(ResultScreen.analysisRoutePath, extra: payload);
  }

  void _snack(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final ready = controller != null && controller.value.isInitialized;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (ready)
            Center(child: CameraPreview(controller))
          else if (_error != null)
            _CameraError(message: _error!, onRetry: _initCamera, onGallery: _gallery)
          else
            const Center(child: CircularProgressIndicator(color: Colors.white)),
          if (ready) const IgnorePointer(child: _FramingGuide()),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Row(
                    children: [
                      IconButton(
                        onPressed: () => context.pop(),
                        icon: const Icon(Icons.close_rounded, color: Colors.white),
                      ),
                      const Spacer(),
                      Text('Capture drawing', style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.white)),
                      const Spacer(),
                      const SizedBox(width: 48),
                    ],
                  ),
                ),
                const Spacer(),
                if (ready) ...[
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 32),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(999)),
                    child: const Text(
                      'Fit the whole drawing inside the frame · avoid shadows',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ),
                  const SizedBox(height: 26),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _RoundButton(icon: Icons.photo_library_rounded, onTap: _gallery, label: 'Gallery'),
                      _ShutterButton(busy: _busy, onTap: _capture),
                      const SizedBox(width: 64),
                    ],
                  ),
                  const SizedBox(height: 26),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FramingGuide extends StatelessWidget {
  const _FramingGuide();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final side = box.maxWidth * 0.8;
      final rect = Rect.fromCenter(center: Offset(box.maxWidth / 2, box.maxHeight / 2 - 30), width: side, height: side);
      return CustomPaint(painter: _GuidePainter(rect));
    });
  }
}

class _GuidePainter extends CustomPainter {
  _GuidePainter(this.frame);

  final Rect frame;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(frame, const Radius.circular(28));
    final shade = Path()
      ..addRect(Offset.zero & size)
      ..addRRect(rrect)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(shade, Paint()..color = Colors.black.withValues(alpha: 0.5));

    final corner = Paint()
      ..color = AppColors.cyan
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const len = 34.0;
    final r = frame;
    for (final (p, dx, dy) in [
      (r.topLeft, 1.0, 1.0),
      (r.topRight, -1.0, 1.0),
      (r.bottomLeft, 1.0, -1.0),
      (r.bottomRight, -1.0, -1.0),
    ]) {
      final path = Path()
        ..moveTo(p.dx, p.dy + dy * len)
        ..lineTo(p.dx, p.dy + dy * 10)
        ..quadraticBezierTo(p.dx, p.dy, p.dx + dx * 10, p.dy)
        ..lineTo(p.dx + dx * len, p.dy);
      canvas.drawPath(path, corner);
    }
  }

  @override
  bool shouldRepaint(covariant _GuidePainter old) => old.frame != frame;
}

class _ShutterButton extends StatelessWidget {
  const _ShutterButton({required this.busy, required this.onTap});

  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: busy ? null : onTap,
      child: Container(
        width: 78,
        height: 78,
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 4)),
        child: DecoratedBox(
          decoration: BoxDecoration(shape: BoxShape.circle, color: busy ? Colors.white38 : Colors.white),
          child: busy ? const Padding(padding: EdgeInsets.all(18), child: CircularProgressIndicator(strokeWidth: 3)) : null,
        ),
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.onTap, required this.label});

  final IconData icon;
  final VoidCallback onTap;
  final String label;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 64,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: Colors.white.withValues(alpha: 0.16),
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: Padding(padding: const EdgeInsets.all(13), child: Icon(icon, color: Colors.white)),
            ),
          ),
          const SizedBox(height: 6),
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
        ],
      ),
    );
  }
}

class _CameraError extends StatelessWidget {
  const _CameraError({required this.message, required this.onRetry, required this.onGallery});

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onGallery;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.no_photography_outlined, color: Colors.white70, size: 48),
            const SizedBox(height: 14),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white)),
            const SizedBox(height: 20),
            FilledButton.icon(onPressed: onGallery, icon: const Icon(Icons.photo_library_rounded), label: const Text('Upload from gallery')),
            const SizedBox(height: 8),
            TextButton(onPressed: onRetry, child: const Text('Try the camera again', style: TextStyle(color: Colors.white70))),
          ],
        ),
      ),
    );
  }
}
