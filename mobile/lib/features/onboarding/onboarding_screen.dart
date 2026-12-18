import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../auth/login_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _pageIndex = 0;

  static const List<({String title, String subtitle, IconData icon})> _slides = [
    (
      title: 'Map. Plan. Travel\nTogether.',
      subtitle: 'Find routes, create group trips\nand explore more.',
      icon: Icons.map_outlined,
    ),
    (
      title: 'Live Convoy &\nRoute Safety',
      subtitle: 'Stay synced on the road with Safe Ride\nand live convoy tracking.',
      icon: Icons.shield_outlined,
    ),
    (
      title: 'Discover Nearby\nTravelers',
      subtitle: 'Post a meet point, verify matches,\nand ride with confidence.',
      icon: Icons.explore_outlined,
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _goToLogin() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundCream,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
          child: Column(
            children: [
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _slides.length,
                  onPageChanged: (idx) => setState(() => _pageIndex = idx),
                  itemBuilder: (_, idx) {
                    final slide = _slides[idx];
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 210,
                          height: 185,
                          decoration: BoxDecoration(
                            color: AppTheme.mintSurface,
                            borderRadius: BorderRadius.circular(28),
                            border: Border.all(color: AppTheme.inputBorder),
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              Icon(slide.icon, size: 92, color: AppTheme.primaryDark),
                              const Positioned(
                                top: 24,
                                left: 36,
                                child: Icon(Icons.location_on, color: AppTheme.primaryDark, size: 28),
                              ),
                              const Positioned(
                                bottom: 28,
                                right: 38,
                                child: Icon(Icons.location_on, color: AppTheme.primaryMid, size: 24),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 36),
                        Text(
                          slide.title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          slide.subtitle,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 15,
                            color: AppTheme.textSecondary,
                            height: 1.45,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  _slides.length,
                  (i) => Container(
                    margin: const EdgeInsets.symmetric(horizontal: 5),
                    width: i == _pageIndex ? 10 : 8,
                    height: i == _pageIndex ? 10 : 8,
                    decoration: BoxDecoration(
                      color: i == _pageIndex ? AppTheme.primaryDark : const Color(0xFFC8D5CB),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: () {
                    if (_pageIndex < _slides.length - 1) {
                      _pageController.nextPage(
                        duration: const Duration(milliseconds: 260),
                        curve: Curves.easeOut,
                      );
                    } else {
                      _goToLogin();
                    }
                  },
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(_pageIndex == _slides.length - 1 ? 'Get Started' : 'Next'),
                      const SizedBox(width: 8),
                      const Icon(Icons.arrow_forward_rounded, size: 18),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: _goToLogin,
                child: const Text(
                  'Skip',
                  style: TextStyle(color: AppTheme.textSecondary, fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

