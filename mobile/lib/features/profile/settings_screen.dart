import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/rootu_branding.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _notificationsEnabled = true;

  void _showComingDesignNotice(String pageName) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$pageName screen design is pending.')),
    );
  }

  Widget _tile({
    required IconData icon,
    required String title,
    String? subtitle,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    return ListTile(
      onTap: onTap,
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: AppTheme.mintSurface,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: AppTheme.primaryDark, size: 22),
      ),
      title: Text(
        title,
        style: const TextStyle(
          fontWeight: FontWeight.w700,
          color: AppTheme.textPrimary,
          fontSize: 15,
        ),
      ),
      subtitle: subtitle != null
          ? Text(subtitle, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12))
          : null,
      trailing: trailing ?? const Icon(Icons.chevron_right_rounded, color: AppTheme.primaryDark),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundCream,
      body: Column(
        children: [
          const RootuMountainHeader(title: 'Settings'),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
              children: [
                Card(
                  color: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: const BorderSide(color: AppTheme.inputBorder),
                  ),
                  child: Column(
                    children: [
                      _tile(
                        icon: Icons.person_outline_rounded,
                        title: 'Account Settings',
                        subtitle: 'Manage your account details',
                        onTap: () => _showComingDesignNotice('Account Settings'),
                      ),
                      const Divider(height: 1, color: AppTheme.inputBorder),
                      _tile(
                        icon: Icons.notifications_none_rounded,
                        title: 'Notifications',
                        subtitle: 'Control your notifications',
                        trailing: Switch(
                          value: _notificationsEnabled,
                          activeThumbColor: Colors.white,
                          activeTrackColor: AppTheme.primaryDark,
                          onChanged: (v) => setState(() => _notificationsEnabled = v),
                        ),
                      ),
                      const Divider(height: 1, color: AppTheme.inputBorder),
                      _tile(
                        icon: Icons.shield_outlined,
                        title: 'Privacy & Security',
                        subtitle: 'Your data is safe with us',
                        onTap: () => _showComingDesignNotice('Privacy & Security'),
                      ),
                      const Divider(height: 1, color: AppTheme.inputBorder),
                      _tile(
                        icon: Icons.location_on_outlined,
                        title: 'Map Preferences',
                        subtitle: 'Customize map view',
                        onTap: () => _showComingDesignNotice('Map Preferences'),
                      ),
                      const Divider(height: 1, color: AppTheme.inputBorder),
                      _tile(
                        icon: Icons.wb_sunny_outlined,
                        title: 'Appearance',
                        subtitle: 'Light mode',
                        trailing: const Text('System >', style: TextStyle(color: AppTheme.textSecondary)),
                        onTap: () => _showComingDesignNotice('Appearance'),
                      ),
                      const Divider(height: 1, color: AppTheme.inputBorder),
                      _tile(
                        icon: Icons.language_rounded,
                        title: 'Language',
                        subtitle: 'Choose your language',
                        trailing: const Text('English >', style: TextStyle(color: AppTheme.textSecondary)),
                        onTap: () => _showComingDesignNotice('Language'),
                      ),
                      const Divider(height: 1, color: AppTheme.inputBorder),
                      _tile(
                        icon: Icons.headset_mic_outlined,
                        title: 'Help & Support',
                        subtitle: 'Get help and contact us',
                        onTap: () => _showComingDesignNotice('Help & Support'),
                      ),
                      const Divider(height: 1, color: AppTheme.inputBorder),
                      _tile(
                        icon: Icons.info_outline_rounded,
                        title: 'About RootU',
                        subtitle: 'App information & version 1.0.0',
                        onTap: () => _showComingDesignNotice('About RootU'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

