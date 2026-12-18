import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../auth/services/auth_api_service.dart';
import '../convoy/models/group_trip_models.dart';
import '../convoy/services/group_trip_api_service.dart';
import '../home/home_screen.dart';
import '../profile/services/platform_api_service.dart';
import 'onboarding_screen.dart';

/// Custom painter drawing a serene, slow-moving motorcycle (bike) and touring car
/// gliding along a minimalist horizon road without visual clutter.
class TravelRoadAnimationPainter extends CustomPainter {
  final double progress; // 0.0 -> 1.0 smooth cycle

  const TravelRoadAnimationPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Soft morning sun glow & calm rolling mist hills
    canvas.drawCircle(
      Offset(w * 0.78, h * 0.25),
      20,
      Paint()..color = const Color(0xFFF4D38B).withValues(alpha: 0.75),
    );

    final hillBack = Path()
      ..moveTo(0, h * 0.68)
      ..quadraticBezierTo(w * 0.26, h * 0.38, w * 0.56, h * 0.60)
      ..quadraticBezierTo(w * 0.80, h * 0.44, w, h * 0.62)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(hillBack, Paint()..color = const Color(0xFFE7ECE9));

    final hillFront = Path()
      ..moveTo(0, h * 0.72)
      ..quadraticBezierTo(w * 0.35, h * 0.56, w * 0.70, h * 0.70)
      ..quadraticBezierTo(w * 0.88, h * 0.63, w, h * 0.70)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(hillFront, Paint()..color = const Color(0xFFD8E1DC));

    // 2. Smooth dark slate road strip
    final roadTop = h * 0.71;
    final roadHeight = h * 0.22;
    final roadRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, roadTop, w, roadHeight),
      const Radius.circular(14),
    );
    canvas.drawRRect(roadRect, Paint()..color = const Color(0xFF283532));

    // 3. Gently scrolling road dashes moving smoothly leftward
    final dashPaint = Paint()
      ..color = const Color(0xFFD8DFDC).withValues(alpha: 0.65)
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round;
    const double spacing = 36.0;
    const double dashLen = 16.0;
    final double offset = (progress * spacing * 3) % spacing;
    final double laneY = roadTop + roadHeight * 0.52;
    for (double x = -spacing + (spacing - offset); x < w + spacing; x += spacing) {
      canvas.drawLine(Offset(x, laneY), Offset(x + dashLen, laneY), dashPaint);
    }

    // 4. Slow calm glide X positions & soft suspension bounce
    final double cycleAngle = progress * 2 * math.pi;
    final double driftX = math.sin(cycleAngle) * 14.0;
    final double bounceY = math.sin(cycleAngle * 4) * 1.1;

    _drawTouringCar(canvas, Offset(w * 0.30 + driftX * 0.7, roadTop + 3 + bounceY * 0.7), cycleAngle);
    _drawMotorbike(canvas, Offset(w * 0.63 + driftX, roadTop + 4 + bounceY), cycleAngle);
  }

  void _drawWheel(Canvas canvas, Offset center, double radius, double angle) {
    canvas.drawCircle(center, radius, Paint()..color = const Color(0xFF171E1C));
    canvas.drawCircle(center, radius * 0.52, Paint()..color = const Color(0xFFDDE3E0));
    final spokePaint = Paint()
      ..color = const Color(0xFF475752)
      ..strokeWidth = 1.4;
    for (int i = 0; i < 2; i++) {
      final a = angle * 6 + i * (math.pi / 2);
      canvas.drawLine(
        Offset(center.dx + math.cos(a) * radius * 0.48, center.dy + math.sin(a) * radius * 0.48),
        Offset(center.dx - math.cos(a) * radius * 0.48, center.dy - math.sin(a) * radius * 0.48),
        spokePaint,
      );
    }
  }

  void _drawTouringCar(Canvas canvas, Offset origin, double cycleAngle) {
    final x = origin.dx;
    final y = origin.dy;

    // Warm subtle headlight beam
    final beam = Path()
      ..moveTo(x + 48, y - 5)
      ..lineTo(x + 76, y - 10)
      ..lineTo(x + 76, y + 4)
      ..close();
    canvas.drawPath(beam, Paint()..color = const Color(0xFFF6D58E).withValues(alpha: 0.35));

    // Car body (warm ivory-slate SUV)
    final body = Path()
      ..moveTo(x - 36, y)
      ..lineTo(x - 34, y - 13)
      ..quadraticBezierTo(x - 26, y - 16, x - 18, y - 24)
      ..lineTo(x + 12, y - 24)
      ..quadraticBezierTo(x + 22, y - 24, x + 29, y - 13)
      ..lineTo(x + 45, y - 10)
      ..quadraticBezierTo(x + 49, y - 8, x + 48, y)
      ..close();
    canvas.drawPath(body, Paint()..color = const Color(0xFF3E5E54));

    // Roof luggage pod (travel accent)
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x - 14, y - 28, 22, 4), const Radius.circular(2)),
      Paint()..color = AppTheme.accentAmber,
    );

    // Cabin windows
    final window = Path()
      ..moveTo(x - 15, y - 14)
      ..lineTo(x - 10, y - 21)
      ..lineTo(x + 10, y - 21)
      ..lineTo(x + 19, y - 14)
      ..close();
    canvas.drawPath(window, Paint()..color = const Color(0xFFDDE9E5));

    _drawWheel(canvas, Offset(x - 20, y + 1), 7.5, cycleAngle);
    _drawWheel(canvas, Offset(x + 28, y + 1), 7.5, cycleAngle);
  }

  void _drawMotorbike(Canvas canvas, Offset origin, double cycleAngle) {
    final x = origin.dx;
    final y = origin.dy;

    // Headlight glow
    final beam = Path()
      ..moveTo(x + 21, y - 12)
      ..lineTo(x + 45, y - 17)
      ..lineTo(x + 45, y - 5)
      ..close();
    canvas.drawPath(beam, Paint()..color = const Color(0xFFF6D58E).withValues(alpha: 0.42));

    // Wheels
    _drawWheel(canvas, Offset(x - 16, y + 1), 7.0, cycleAngle);
    _drawWheel(canvas, Offset(x + 17, y + 1), 7.0, cycleAngle);

    // Frame + Tank (warm terracotta amber)
    final framePaint = Paint()
      ..color = const Color(0xFF1F2D29)
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(x - 16, y + 1), Offset(x - 2, y - 9), framePaint);
    canvas.drawLine(Offset(x + 17, y + 1), Offset(x + 11, y - 16), framePaint);
    canvas.drawLine(Offset(x - 2, y - 9), Offset(x + 12, y - 12), framePaint);

    // Fuel tank & seat
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x - 3, y - 15, 14, 6), const Radius.circular(3)),
      Paint()..color = AppTheme.accentAmber,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x - 14, y - 14, 12, 4), const Radius.circular(2)),
      Paint()..color = const Color(0xFF283532),
    );

    // Minimalist rider silhouette with helmet
    canvas.drawCircle(Offset(x - 3, y - 24), 4.2, Paint()..color = const Color(0xFF1F2D29));
    final torso = Paint()
      ..color = const Color(0xFF2C4A3F)
      ..strokeWidth = 4.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(x - 7, y - 13), Offset(x - 2, y - 20), torso);
    canvas.drawLine(Offset(x - 2, y - 19), Offset(x + 10, y - 15), torso..strokeWidth = 2.4);
  }

  @override
  bool shouldRepaint(covariant TravelRoadAnimationPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Smooth reusable travel loading screen used on Cold Start, Login, and Registration.
class TravelLoadingScreen extends StatefulWidget {
  final Duration minDisplayDuration;
  final Future<Widget> Function()? loadNextScreen;

  const TravelLoadingScreen({
    super.key,
    this.minDisplayDuration = const Duration(milliseconds: 1600),
    this.loadNextScreen,
  });

  /// Helper that preloads profile, trips, and notifications smoothly after Login/Register.
  static Future<void> openAfterAuth(BuildContext context) async {
    await Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(
        builder: (_) => TravelLoadingScreen(
          minDisplayDuration: const Duration(milliseconds: 1200),
          loadNextScreen: () async {
            String userName = 'Explorer';
            List<GroupTrip> trips = const [];
            int unreadCount = 0;

            try {
              final results = await Future.wait([
                AuthApiService.getProfile(),
                GroupTripApiService.listMyTrips(),
                PlatformApiService.listNotifications(),
              ]).timeout(const Duration(seconds: 3));

              final profileRes = results[0] as ApiResult<Map<String, dynamic>>;
              final tripsRes = results[1] as ApiResult<List<GroupTrip>>;
              final notifRes = results[2] as ApiResult<List<NotificationItem>>;

              if (profileRes.success && profileRes.data != null) {
                final full = (profileRes.data!['fullName'] as String?)?.trim() ?? '';
                if (full.isNotEmpty) userName = full.split(' ').first;
              }
              if (tripsRes.success && tripsRes.data != null) {
                trips = tripsRes.data!.take(3).toList();
              }
              if (notifRes.success && notifRes.data != null) {
                unreadCount = notifRes.data!.where((n) => n.isUnread).length;
              }
            } catch (_) {
              // Proceed cleanly so user is never stuck waiting
            }

            return HomeScreen(
              initialUserName: userName,
              initialTrips: trips,
              initialUnreadCount: unreadCount,
            );
          },
        ),
      ),
      (route) => false,
    );
  }

  @override
  State<TravelLoadingScreen> createState() => _TravelLoadingScreenState();
}

class _TravelLoadingScreenState extends State<TravelLoadingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Timer? _minDelayTimer;
  final Completer<void> _minDelayCompleter = Completer<void>();

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3600),
    )..repeat();
    _minDelayTimer = Timer(widget.minDisplayDuration, () {
      if (!_minDelayCompleter.isCompleted) {
        _minDelayCompleter.complete();
      }
    });
    _runLoadAndNavigate();
  }

  Future<void> _runLoadAndNavigate() async {
    final Widget nextWidget = widget.loadNextScreen != null
        ? await widget.loadNextScreen!()
        : const OnboardingScreen();
    await _minDelayCompleter.future;
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => nextWidget),
    );
  }

  @override
  void dispose() {
    _minDelayTimer?.cancel();
    if (!_minDelayCompleter.isCompleted) {
      _minDelayCompleter.complete();
    }
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFCFBF8), Color(0xFFF1F4F2)],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
            child: Column(
              children: [
                const Spacer(flex: 2),
                Container(
                  width: 68,
                  height: 68,
                  decoration: BoxDecoration(
                    color: AppTheme.primaryDark,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.primaryDark.withValues(alpha: 0.16),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: const Icon(Icons.location_on_rounded, color: Colors.white, size: 36),
                ),
                const SizedBox(height: 16),
                const Text(
                  'RootU',
                  style: TextStyle(
                    fontSize: 36,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.textPrimary,
                    letterSpacing: -0.6,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Plan · Explore · Travel Together',
                  style: TextStyle(
                    fontSize: 14,
                    color: AppTheme.textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const Spacer(),
                SizedBox(
                  height: 150,
                  width: double.infinity,
                  child: AnimatedBuilder(
                    animation: _controller,
                    builder: (_, __) => CustomPaint(
                      painter: TravelRoadAnimationPainter(progress: _controller.value),
                    ),
                  ),
                ),
                const SizedBox(height: 26),
                const SizedBox(
                  width: 150,
                  child: ClipRRect(
                    borderRadius: BorderRadius.all(Radius.circular(8)),
                    child: LinearProgressIndicator(
                      minHeight: 4,
                      backgroundColor: Color(0xFFE0E5E2),
                      valueColor: AlwaysStoppedAnimation<Color>(AppTheme.accentAmber),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'Loading...',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary,
                    letterSpacing: 0.2,
                  ),
                ),
                const Spacer(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// App entry Splash Screen wrapping TravelLoadingScreen cleanly.
class SplashScreen extends StatelessWidget {
  final Duration delay;

  const SplashScreen({
    super.key,
    this.delay = const Duration(milliseconds: 1800),
  });

  @override
  Widget build(BuildContext context) {
    return TravelLoadingScreen(
      minDisplayDuration: delay,
      loadNextScreen: () async => const OnboardingScreen(),
    );
  }
}
