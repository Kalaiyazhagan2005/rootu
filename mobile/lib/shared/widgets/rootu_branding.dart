import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

/// Minimalist smooth misty-ridge painter replacing jagged silhouettes for a calm header/footer.
class MountainSilhouettePainter extends CustomPainter {
  final bool isFooter;

  const MountainSilhouettePainter({this.isFooter = false});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final backPaint = Paint()..color = const Color(0xFFE6ECE8);
    final midPaint = Paint()..color = const Color(0xFFD6E0DA);

    final backPath = Path()
      ..moveTo(0, h)
      ..lineTo(0, h * 0.56)
      ..quadraticBezierTo(w * 0.25, h * 0.30, w * 0.52, h * 0.48)
      ..quadraticBezierTo(w * 0.78, h * 0.64, w, h * 0.36)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(backPath, backPaint);

    final midPath = Path()
      ..moveTo(0, h)
      ..lineTo(0, h * 0.72)
      ..quadraticBezierTo(w * 0.32, h * 0.48, w * 0.64, h * 0.66)
      ..quadraticBezierTo(w * 0.85, h * 0.76, w, h * 0.56)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(midPath, midPaint);

    if (!isFooter) {
      final curvePaint = Paint()..color = AppTheme.backgroundCream;
      final curvePath = Path()
        ..moveTo(0, h)
        ..quadraticBezierTo(w * 0.5, h * 0.76, w, h)
        ..close();
      canvas.drawPath(curvePath, curvePaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Atmospheric misty mountain ridge + hiker silhouette banner for Auth screens.
class AuthScenicBannerPainter extends CustomPainter {
  final bool showSecondHiker;

  const AuthScenicBannerPainter({this.showSecondHiker = false});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Soft atmospheric gradient sky
    final skyPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFFEEF3EF), Color(0xFFDDE7E0)],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), skyPaint);

    // Distant ridge
    final distant = Path()
      ..moveTo(0, h)
      ..lineTo(0, h * 0.56)
      ..quadraticBezierTo(w * 0.30, h * 0.38, w * 0.58, h * 0.54)
      ..quadraticBezierTo(w * 0.82, h * 0.24, w, h * 0.42)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(distant, Paint()..color = const Color(0xFFC3D5C9));

    // Mid ridge
    final mid = Path()
      ..moveTo(0, h)
      ..lineTo(0, h * 0.68)
      ..quadraticBezierTo(w * 0.22, h * 0.52, w * 0.50, h * 0.72)
      ..quadraticBezierTo(w * 0.78, h * 0.55, w, h * 0.60)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(mid, Paint()..color = const Color(0xFF8FB09D));

    // Foreground cliff ledge on right
    final cliff = Path()
      ..moveTo(w * 0.55, h)
      ..quadraticBezierTo(w * 0.72, h * 0.54, w, h * 0.58)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(cliff, Paint()..color = const Color(0xFF204836));

    // Minimalist hiker silhouette standing on cliff
    final hikerPaint = Paint()..color = const Color(0xFF122C20);
    final hx = w * 0.86;
    final hy = h * 0.55;
    canvas.drawCircle(Offset(hx, hy - 22), 3.6, hikerPaint); // head
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(hx - 4.5, hy - 18, 9, 13), const Radius.circular(3)),
      hikerPaint,
    ); // backpack/torso
    final limb = Paint()
      ..color = const Color(0xFF122C20)
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(hx - 2, hy - 5), Offset(hx - 4, hy + 6), limb);
    canvas.drawLine(Offset(hx + 2, hy - 5), Offset(hx + 4, hy + 6), limb);
    canvas.drawLine(Offset(hx - 7, hy - 13), Offset(hx - 7, hy + 6), limb..strokeWidth = 1.4); // trekking pole

    if (showSecondHiker) {
      final sx = w * 0.77;
      final sy = h * 0.63;
      canvas.drawCircle(Offset(sx, sy - 12), 3.2, hikerPaint);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(sx - 4, sy - 9, 8, 10), const Radius.circular(3)),
        hikerPaint,
      );
    }

    // Smooth asymmetric cream wave cutout into form body
    final wave = Path()
      ..moveTo(0, h)
      ..lineTo(0, h * 0.84)
      ..cubicTo(w * 0.30, h * 0.70, w * 0.68, h * 0.96, w, h * 0.80)
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(wave, Paint()..color = AppTheme.backgroundCream);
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
              color: const Color(0xFFF1F3F1),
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

