import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

/// Custom painter rendering layered pine mountain silhouettes matching the RootU header/footer theme.
class MountainSilhouettePainter extends CustomPainter {
  final bool isFooter;

  const MountainSilhouettePainter({this.isFooter = false});

  @override
  void paint(Canvas canvas, Size size) {
    final backPaint = Paint()..color = const Color(0xFFD6EADF);
    final midPaint = Paint()..color = const Color(0xFF9AC8AD);
    final frontPaint = Paint()..color = AppTheme.primaryDark.withValues(alpha: 0.9);

    final w = size.width;
    final h = size.height;

    final backPath = Path()
      ..moveTo(0, h)
      ..lineTo(0, h * 0.55)
      ..lineTo(w * 0.22, h * 0.28)
      ..lineTo(w * 0.45, h * 0.48)
      ..lineTo(w * 0.72, h * 0.18)
      ..lineTo(w, h * 0.45)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(backPath, backPaint);

    final midPath = Path()
      ..moveTo(0, h)
      ..lineTo(0, h * 0.68)
      ..lineTo(w * 0.18, h * 0.42)
      ..lineTo(w * 0.38, h * 0.62)
      ..lineTo(w * 0.62, h * 0.35)
      ..lineTo(w * 0.85, h * 0.58)
      ..lineTo(w, h * 0.42)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(midPath, midPaint);

    // Subtle pine silhouettes near edges
    for (var i = 0; i < 6; i++) {
      final px = w * (0.04 + i * 0.035);
      final py = h * 0.78;
      _drawPine(canvas, Offset(px, py), 18 + (i % 3) * 6.0, frontPaint);
    }
    for (var i = 0; i < 6; i++) {
      final px = w * (0.78 + i * 0.04);
      final py = h * 0.78;
      _drawPine(canvas, Offset(px, py), 16 + (i % 3) * 7.0, frontPaint);
    }

    if (!isFooter) {
      final curvePaint = Paint()..color = AppTheme.backgroundCream;
      final curvePath = Path()
        ..moveTo(0, h)
        ..quadraticBezierTo(w * 0.5, h * 0.72, w, h)
        ..close();
      canvas.drawPath(curvePath, curvePaint);
    }
  }

  void _drawPine(Canvas canvas, Offset base, double height, Paint paint) {
    final path = Path()
      ..moveTo(base.dx, base.dy - height)
      ..lineTo(base.dx - height * 0.35, base.dy)
      ..lineTo(base.dx + height * 0.35, base.dy)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class RootuLogoMark extends StatelessWidget {
  final double size;
  const RootuLogoMark({super.key, this.size = 44});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: AppTheme.primaryDark,
        shape: BoxShape.circle,
      ),
      child: Icon(
        Icons.terrain_rounded,
        color: Colors.white,
        size: size * 0.58,
      ),
    );
  }
}

class RootuMountainHeader extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final bool showBack;
  final VoidCallback? onBack;

  const RootuMountainHeader({
    super.key,
    required this.title,
    this.trailing,
    this.showBack = true,
    this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 118,
      width: double.infinity,
      child: Stack(
        children: [
          Positioned.fill(
            child: Container(
              color: const Color(0xFFEAF3EC),
              child: const CustomPaint(painter: MountainSilhouettePainter()),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                children: [
                  if (showBack)
                    _CircleIconButton(
                      icon: Icons.arrow_back_rounded,
                      onTap: onBack ?? () => Navigator.of(context).maybePop(),
                    )
                  else
                    const SizedBox(width: 40),
                  Expanded(
                    child: Text(
                      title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primaryDark,
                      ),
                    ),
                  ),
                  trailing ?? const SizedBox(width: 40),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _CircleIconButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.92),
      shape: const CircleBorder(),
      elevation: 1,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, color: AppTheme.primaryDark, size: 20),
        ),
      ),
    );
  }
}

class RootuMountainFooter extends StatelessWidget {
  final double height;
  const RootuMountainFooter({super.key, this.height = 72});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: const CustomPaint(painter: MountainSilhouettePainter(isFooter: true)),
    );
  }
}

class RootuBottomNavBar extends StatelessWidget {
  final int currentIndex; // 0: Home, 1: Trips, 2: Explore/Create, 3: Chat, 4: Profile
  final bool centerIsCreateFab;
  final ValueChanged<int> onTap;

  const RootuBottomNavBar({
    super.key,
    required this.currentIndex,
    this.centerIsCreateFab = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(top: BorderSide(color: AppTheme.inputBorder)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _NavItem(
                icon: Icons.home_rounded,
                outlinedIcon: Icons.home_outlined,
                label: 'Home',
                active: currentIndex == 0,
                onTap: () => onTap(0),
              ),
              _NavItem(
                icon: Icons.groups_rounded,
                outlinedIcon: Icons.groups_outlined,
                label: 'Trips',
                active: currentIndex == 1,
                onTap: () => onTap(1),
              ),
              if (centerIsCreateFab)
                GestureDetector(
                  onTap: () => onTap(2),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: const BoxDecoration(
                          color: AppTheme.primaryDark,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.add_rounded, color: Colors.white, size: 26),
                      ),
                    ],
                  ),
                )
              else
                _NavItem(
                  icon: Icons.map_rounded,
                  outlinedIcon: Icons.map_outlined,
                  label: 'Explore',
                  active: currentIndex == 2,
                  onTap: () => onTap(2),
                ),
              _NavItem(
                icon: Icons.chat_bubble_rounded,
                outlinedIcon: Icons.chat_bubble_outline_rounded,
                label: 'Chat',
                active: currentIndex == 3,
                onTap: () => onTap(3),
              ),
              _NavItem(
                icon: Icons.person_rounded,
                outlinedIcon: Icons.person_outline_rounded,
                label: 'Profile',
                active: currentIndex == 4,
                onTap: () => onTap(4),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  final IconData icon;
  final IconData outlinedIcon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.outlinedIcon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = active ? AppTheme.primaryDark : AppTheme.textSecondary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(active ? icon : outlinedIcon, color: color, size: 23),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                color: color,
              ),
            ),
            if (active)
              Container(
                margin: const EdgeInsets.only(top: 2),
                height: 2,
                width: 18,
                color: AppTheme.primaryDark,
              ),
          ],
        ),
      ),
    );
  }
}

