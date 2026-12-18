import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/rootu_branding.dart';
import '../auth/login_screen.dart';
import '../auth/services/auth_api_service.dart';
import '../chat/chat_hub_screen.dart';
import '../convoy/group_trips_hub_screen.dart';
import '../convoy/services/group_trip_api_service.dart';
import '../home/home_screen.dart';
import '../map/map_screen.dart';
import 'settings_screen.dart';

class ProfileScreen extends StatefulWidget {
  final String? initialFullName;
  final String? initialUsername;
  final int? initialTripsCount;
  final int? initialFriendsCount;
  final bool skipInitialFetch;

  const ProfileScreen({
    super.key,
    this.initialFullName,
    this.initialUsername,
    this.initialTripsCount,
    this.initialFriendsCount,
    this.skipInitialFetch = false,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String _fullName = 'RootU Explorer';
  String? _username;
  int _tripsCount = 0;
  int _friendsCount = 0;

  @override
  void initState() {
    super.initState();
    if (widget.initialFullName != null) _fullName = widget.initialFullName!;
    _username = widget.initialUsername;
    if (widget.initialTripsCount != null) _tripsCount = widget.initialTripsCount!;
    if (widget.initialFriendsCount != null) _friendsCount = widget.initialFriendsCount!;

    if (!widget.skipInitialFetch) {
      _loadProfileStats();
    }
  }

  Future<void> _loadProfileStats() async {
    final profileRes = await AuthApiService.getProfile();
    final tripsRes = await GroupTripApiService.listMyTrips();
    final friendsRes = await GroupTripApiService.listFriends();

    if (!mounted) return;
    setState(() {
      if (profileRes.success && profileRes.data != null) {
        _fullName = (profileRes.data!['fullName'] as String?) ?? _fullName;
        _username = profileRes.data!['username'] as String?;
      }
      if (tripsRes.success && tripsRes.data != null) {
        _tripsCount = tripsRes.data!.length;
      }
      if (friendsRes.success && friendsRes.data != null) {
        _friendsCount = (friendsRes.data!['friends'] ?? []).length;
      }
    });
  }

  Future<void> _handleLogout() async {
    await AuthApiService.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  void _onBottomNavTap(int index) {
    if (index == 4) return;
    if (index == 0) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const HomeScreen()));
    } else if (index == 1) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const GroupTripsHubScreen()));
    } else if (index == 2) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const MapScreen()));
    } else if (index == 3) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const ChatHubScreen()));
    }
  }

  Widget _statItem(IconData icon, String value, String label) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppTheme.textPrimary),
          ),
          const SizedBox(height: 2),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: AppTheme.primaryDark),
              const SizedBox(width: 4),
              Text(label, style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _menuRow(IconData icon, String title, VoidCallback onTap) {
    return ListTile(
      onTap: onTap,
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: AppTheme.mintSurface,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: AppTheme.primaryDark, size: 20),
      ),
      title: Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.w600, color: AppTheme.textPrimary, fontSize: 15),
      ),
      trailing: const Icon(Icons.chevron_right_rounded, color: AppTheme.primaryDark),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundCream,
      body: Column(
        children: [
          RootuMountainHeader(
            title: '',
            trailing: IconButton(
              icon: const Icon(Icons.settings_outlined, color: AppTheme.primaryDark),
              onPressed: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()));
              },
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                Row(
                  children: [
                    Stack(
                      children: [
                        CircleAvatar(
                          radius: 44,
                          backgroundColor: AppTheme.mintSurface,
                          child: Text(
                            _fullName.isNotEmpty ? _fullName[0].toUpperCase() : 'R',
                            style: const TextStyle(
                              fontSize: 32,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primaryDark,
                            ),
                          ),
                        ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: AppTheme.primaryDark,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: const Icon(Icons.camera_alt_outlined, color: Colors.white, size: 14),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _fullName,
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primaryDark,
                            ),
                          ),
                          Text(
                            _username != null ? '@$_username' : 'Username not set',
                            style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                          ),
                          const SizedBox(height: 8),
                          InkWell(
                            onTap: () {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Edit Profile page design is pending.')),
                              );
                            },
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                              decoration: BoxDecoration(
                                color: AppTheme.mintSurface,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.edit_outlined, size: 15, color: AppTheme.primaryDark),
                                  SizedBox(width: 6),
                                  Text(
                                    'Edit Profile',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.primaryDark,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    _statItem(Icons.card_travel_rounded, '$_tripsCount', 'Trips'),
                    Container(width: 1, height: 32, color: AppTheme.inputBorder),
                    _statItem(Icons.people_outline_rounded, '$_friendsCount', 'Friends'),
                    Container(width: 1, height: 32, color: AppTheme.inputBorder),
                    _statItem(Icons.verified_user_outlined, '100%', 'Verified'),
                  ],
                ),
                const SizedBox(height: 18),
                Card(
                  color: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: const BorderSide(color: AppTheme.inputBorder),
                  ),
                  child: Column(
                    children: [
                      _menuRow(Icons.work_outline_rounded, 'My Trips', () {
                        Navigator.push(context, MaterialPageRoute(builder: (_) => const GroupTripsHubScreen()));
                      }),
                      const Divider(height: 1, color: AppTheme.inputBorder),
                      _menuRow(Icons.groups_outlined, 'My Friends', () {
                        Navigator.push(context, MaterialPageRoute(builder: (_) => const ChatHubScreen()));
                      }),
                      const Divider(height: 1, color: AppTheme.inputBorder),
                      _menuRow(Icons.settings_outlined, 'Settings', () {
                        Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()));
                      }),
                      const Divider(height: 1, color: AppTheme.inputBorder),
                      _menuRow(Icons.headset_mic_outlined, 'Help & Support', () {
                        Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()));
                      }),
                      const Divider(height: 1, color: AppTheme.inputBorder),
                      _menuRow(Icons.info_outline_rounded, 'About RootU', () {
                        Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen()));
                      }),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.mintSurface,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.terrain_rounded, color: AppTheme.primaryDark, size: 32),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Explore More Together',
                              style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.primaryDark),
                            ),
                            Text(
                              'Plan your next adventure with RootU',
                              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: AppTheme.primaryDark,
                        child: IconButton(
                          padding: EdgeInsets.zero,
                          icon: const Icon(Icons.chevron_right_rounded, color: Colors.white),
                          onPressed: () {
                            Navigator.push(context, MaterialPageRoute(builder: (_) => const GroupTripsHubScreen()));
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: _handleLogout,
                  icon: const Icon(Icons.logout_rounded, color: AppTheme.primaryDark),
                  label: const Text(
                    'Log Out',
                    style: TextStyle(color: AppTheme.primaryDark, fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: RootuBottomNavBar(currentIndex: 4, onTap: _onBottomNavTap),
    );
  }
}

