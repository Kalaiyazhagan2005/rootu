import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/rootu_branding.dart';
import 'onboarding_screen.dart';

class SplashScreen extends StatefulWidget {
  final Duration delay;
  const SplashScreen({super.key, this.delay = const Duration(milliseconds: 1600)});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Timer? _navTimer;

  @override
  void initState() {
    super.initState();
    _navTimer = Timer(widget.delay, () {
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const OnboardingScreen()),
      );
    });
  }

  @override
  void dispose() {
    _navTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundCream,
      body: Column(
        children: [
          const Spacer(flex: 2),
          Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(
              color: AppTheme.primaryDark,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.location_on_rounded, color: Colors.white, size: 42),
          ),
          const SizedBox(height: 14),
          const Text(
            'RootU',
            style: TextStyle(
              fontSize: 38,
              fontWeight: FontWeight.w800,
              color: AppTheme.primaryDark,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Plan · Explore · Travel Together',
            style: TextStyle(
              fontSize: 15,
              color: AppTheme.textSecondary,
              fontWeight: FontWeight.w500,
            ),
          ),
          const Spacer(),
          const SizedBox(
            height: 170,
            width: double.infinity,
            child: CustomPaint(painter: MountainSilhouettePainter(isFooter: true)),
          ),
          Container(
            width: double.infinity,
            color: AppTheme.primaryDark,
            padding: const EdgeInsets.symmetric(vertical: 28),
            child: const SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 28,
                    height: 28,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      color: Color(0xFF9ED5B2),
                    ),
                  ),
                  SizedBox(height: 12),
                  Text(
                    'Getting started...',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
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

