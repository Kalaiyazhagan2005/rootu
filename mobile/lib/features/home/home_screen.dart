import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/rootu_branding.dart';
import '../auth/services/auth_api_service.dart';
import '../chat/chat_hub_screen.dart';
import '../convoy/group_trip_detail_screen.dart';
import '../convoy/group_trips_hub_screen.dart';
import '../convoy/models/group_trip_models.dart';
import '../convoy/services/group_trip_api_service.dart';
import '../map/map_screen.dart';
import '../notifications/notifications_screen.dart';
import '../profile/profile_screen.dart';
import '../profile/services/platform_api_service.dart';
import '../stranger_trip/stranger_trips_screen.dart';
import '../trips/create_trip_screen.dart';

class HomeScreen extends StatefulWidget {
  final String? initialUserName;
  final List<GroupTrip>? initialTrips;
  final int? initialUnreadCount;
  final bool skipInitialFetch;

  const HomeScreen({
    super.key,
    this.initialUserName,
    this.initialTrips,
    this.initialUnreadCount,
    this.skipInitialFetch = false,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _userName = 'Explorer';
  String _currentUserId = '';
  int _unreadCount = 0;
  List<GroupTrip> _upcomingTrips = [];

  @override
  void initState() {
    super.initState();
    if (widget.initialUserName != null && widget.initialUserName!.isNotEmpty) {
      _userName = widget.initialUserName!;
    }
    if (widget.initialTrips != null) {
      _upcomingTrips = List.of(widget.initialTrips!);
    }
    if (widget.initialUnreadCount != null) {
      _unreadCount = widget.initialUnreadCount!;
    }
    if (!widget.skipInitialFetch && widget.initialTrips == null) {
      _loadHomeData();
    }
  }

  Future<void> _loadHomeData() async {
    final profileRes = await AuthApiService.getProfile();
    final tripsRes = await GroupTripApiService.listMyTrips();
    final notifRes = await PlatformApiService.listNotifications();

    if (!mounted) return;
    setState(() {
      if (profileRes.success && profileRes.data != null) {
        _currentUserId = profileRes.data!['id'] as String? ?? '';
        final full = (profileRes.data!['fullName'] as String?)?.trim() ?? '';
        if (full.isNotEmpty) {
          _userName = full.split(' ').first;
        }
      }
      if (tripsRes.success && tripsRes.data != null) {
        _upcomingTrips = tripsRes.data!.take(3).toList();
      }
      if (notifRes.success && notifRes.data != null) {
        _unreadCount = notifRes.data!.where((n) => n.isUnread).length;
      }
    });
  }

  void _onBottomNavTap(int index) {
    if (index == 0) return;
    if (index == 1) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const GroupTripsHubScreen()));
    } else if (index == 2) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const MapScreen()));
    } else if (index == 3) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const ChatHubScreen()));
    } else if (index == 4) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen()));
    }
  }

  Widget _quickExploreTile({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            Container(
              height: 64,
              decoration: BoxDecoration(
                color: AppTheme.mintSurface,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Center(
                child: Icon(icon, color: AppTheme.primaryDark, size: 28),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundCream,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _loadHomeData,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
              // Top Greeting Row
              Row(
                children: [
                  const RootuLogoMark(size: 46),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Welcome back',
                          style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                        ),
                        Text(
                          'Hello, $_userName!',
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        const Text(
                          'Where will your next journey take you?',
                          style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  Stack(
                    children: [
                      CircleAvatar(
                        radius: 21,
                        backgroundColor: AppTheme.mintSurface,
                        child: IconButton(
                          icon: const Icon(Icons.notifications_none_rounded, color: AppTheme.primaryDark),
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => const NotificationsScreen()),
                            ).then((_) => _loadHomeData());
                          },
                        ),
                      ),
                      if (_unreadCount > 0)
                        Positioned(
                          right: 4,
                          top: 4,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: const BoxDecoration(
                              color: AppTheme.errorRed,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              '$_unreadCount',
                              style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileScreen()));
                    },
                    child: CircleAvatar(
                      radius: 21,
                      backgroundColor: AppTheme.primaryDark,
                      child: Text(
                        _userName.isNotEmpty ? _userName[0].toUpperCase() : 'E',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Search destinations pill
              GestureDetector(
                onTap: () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const MapScreen()));
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: AppTheme.inputBorder),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.search_rounded, color: AppTheme.primaryDark),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Search destinations...',
                          style: TextStyle(color: AppTheme.textHint, fontSize: 15),
                        ),
                      ),
                      Icon(Icons.tune_rounded, color: AppTheme.primaryDark, size: 20),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Hero Banner: Travel Together
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF1A352D), Color(0xFF2B4D42)],
                  ),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.accentAmber,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Text(
                        'TRAVEL TOGETHER',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Adventure is better\nwith friends.',
                      style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        height: 1.15,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Create a group trip and\nstart planning.',
                      style: TextStyle(fontSize: 13, color: Colors.white70),
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppTheme.primaryDark,
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                      ),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const CreateTripScreen()),
                        ).then((_) => _loadHomeData());
                      },
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Create Trip', style: TextStyle(fontWeight: FontWeight.w700)),
                          SizedBox(width: 6),
                          Icon(Icons.arrow_forward_rounded, size: 17),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Explore 4 Quick Icons
              const Text(
                'Explore',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppTheme.textPrimary),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  _quickExploreTile(
                    icon: Icons.map_outlined,
                    label: 'Maps',
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MapScreen())),
                  ),
                  const SizedBox(width: 10),
                  _quickExploreTile(
                    icon: Icons.groups_outlined,
                    label: 'Groups',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const GroupTripsHubScreen()),
                    ),
                  ),
                  const SizedBox(width: 10),
                  _quickExploreTile(
                    icon: Icons.shield_outlined,
                    label: 'Safe Ride',
                    onTap: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Safe Ride Check-In page design is pending.')),
                      );
                    },
                  ),
                  const SizedBox(width: 10),
                  _quickExploreTile(
                    icon: Icons.explore_outlined,
                    label: 'Discover',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const StrangerTripsScreen()),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Upcoming Trips (real data)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Upcoming Trips',
                    style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppTheme.textPrimary),
                  ),
                  TextButton(
                    onPressed: () {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const GroupTripsHubScreen()));
                    },
                    child: const Text(
                      'View all ->',
                      style: TextStyle(color: AppTheme.primaryDark, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
              if (_upcomingTrips.isEmpty)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.inputBorder),
                  ),
                  child: const Text(
                    'No upcoming trips yet. Tap Create Trip above to organize one.',
                    style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                  ),
                )
              else
                ..._upcomingTrips.map(
                  (trip) => Card(
                    color: Colors.white,
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 10),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                      side: const BorderSide(color: AppTheme.inputBorder),
                    ),
                    child: ListTile(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => GroupTripDetailScreen(
                              tripId: trip.id,
                              currentUserId: _currentUserId,
                            ),
                          ),
                        );
                      },
                      leading: Container(
                        width: 56,
                        height: 56,
                        decoration: BoxDecoration(
                          color: AppTheme.primaryDark,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(Icons.terrain_rounded, color: Colors.white),
                      ),
                      title: Text(trip.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('${trip.memberCount} members · ${trip.destinationName ?? "Convoy"}'),
                      trailing: const Icon(Icons.chevron_right_rounded, color: AppTheme.primaryDark),
                    ),
                  ),
                ),

              const SizedBox(height: 16),
              // Quick Module Directory Cards (keeps existing navigation & test visibility)
              _moduleCard(
                icon: Icons.groups_rounded,
                title: 'Group Trips & Convoy',
                subtitle: 'Connect with friends and riders with live convoy tracking',
                badge: 'Live Convoy',
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const GroupTripsHubScreen())),
              ),
              const SizedBox(height: 10),
              _moduleCard(
                icon: Icons.explore_outlined,
                title: 'Stranger Trip Discovery',
                subtitle: 'Match with 18+ verified travelers along overlapping routes',
                badge: 'Double Opt-In',
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StrangerTripsScreen())),
              ),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: RootuBottomNavBar(currentIndex: 0, onTap: _onBottomNavTap),
    );
  }

  Widget _moduleCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required String badge,
    required VoidCallback onTap,
  }) {
    return Card(
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppTheme.inputBorder),
      ),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: AppTheme.mintSurface,
          child: Icon(icon, color: AppTheme.primaryDark),
        ),
        title: Row(
          children: [
            Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: AppTheme.mintSurface, borderRadius: BorderRadius.circular(10)),
              child: Text(
                badge,
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppTheme.primaryDark),
              ),
            ),
          ],
        ),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
      ),
    );
  }
}
