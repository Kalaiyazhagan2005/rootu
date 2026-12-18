import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/rootu_branding.dart';
import '../auth/services/auth_api_service.dart';
import '../convoy/group_trip_detail_screen.dart';
import '../convoy/group_trips_hub_screen.dart';
import '../convoy/models/group_trip_models.dart';
import '../convoy/services/group_trip_api_service.dart';
import '../home/home_screen.dart';
import '../map/map_screen.dart';
import '../profile/profile_screen.dart';
import 'direct_chat_screen.dart';

class ChatHubScreen extends StatefulWidget {
  final List<FriendConnection>? initialFriends;
  final List<GroupTrip>? initialTrips;
  final bool skipInitialFetch;

  const ChatHubScreen({
    super.key,
    this.initialFriends,
    this.initialTrips,
    this.skipInitialFetch = false,
  });

  @override
  State<ChatHubScreen> createState() => _ChatHubScreenState();
}

class _ChatHubScreenState extends State<ChatHubScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  List<FriendConnection> _friends = [];
  List<GroupTrip> _trips = [];
  String _currentUserId = '';
  bool _isLoading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    if (widget.initialFriends != null) _friends = List.of(widget.initialFriends!);
    if (widget.initialTrips != null) _trips = List.of(widget.initialTrips!);
    if (!widget.skipInitialFetch) {
      _loadChats();
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadChats() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    final profileRes = await AuthApiService.getProfile();
    final friendsRes = await GroupTripApiService.listFriends();
    final tripsRes = await GroupTripApiService.listMyTrips();

    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (profileRes.success && profileRes.data != null) {
        _currentUserId = profileRes.data!['id'] as String? ?? '';
      }
      if (friendsRes.success && friendsRes.data != null) {
        _friends = friendsRes.data!['friends'] ?? [];
      } else if (!friendsRes.success) {
        _error = friendsRes.message;
      }
      if (tripsRes.success && tripsRes.data != null) {
        _trips = tripsRes.data!;
      }
    });
  }

  void _onBottomNavTap(int index) {
    if (index == 3) return;
    if (index == 0) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const HomeScreen()));
    } else if (index == 1) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const GroupTripsHubScreen()));
    } else if (index == 2) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const MapScreen()));
    } else if (index == 4) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const ProfileScreen()));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundCream,
      body: Column(
        children: [
          const RootuMountainHeader(title: 'Friends & Chat'),
          TabBar(
            controller: _tabController,
            labelColor: AppTheme.primaryDark,
            unselectedLabelColor: AppTheme.textSecondary,
            indicatorColor: AppTheme.primaryDark,
            indicatorWeight: 2.5,
            tabs: const [
              Tab(text: 'Friends'),
              Tab(text: 'Groups'),
            ],
          ),
          if (_error != null)
            Container(
              width: double.infinity,
              color: Colors.amber.shade50,
              padding: const EdgeInsets.all(8),
              child: Text(_error!, style: const TextStyle(fontSize: 13)),
            ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : TabBarView(
                    controller: _tabController,
                    children: [
                      _friends.isEmpty
                          ? const Center(
                              child: Text(
                                'No friends yet. Add friends in Group Trips & Friends.',
                                style: TextStyle(color: AppTheme.textSecondary),
                              ),
                            )
                          : RefreshIndicator(
                              onRefresh: _loadChats,
                              child: ListView.separated(
                                padding: const EdgeInsets.all(14),
                                itemCount: _friends.length,
                                separatorBuilder: (_, __) => const Divider(color: AppTheme.inputBorder),
                                itemBuilder: (_, idx) {
                                  final fc = _friends[idx];
                                  return ListTile(
                                    leading: CircleAvatar(
                                      radius: 24,
                                      backgroundColor: AppTheme.mintSurface,
                                      child: Text(
                                        fc.user.fullName.isNotEmpty
                                            ? fc.user.fullName[0].toUpperCase()
                                            : 'F',
                                        style: const TextStyle(
                                          color: AppTheme.primaryDark,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    title: Text(
                                      fc.user.fullName,
                                      style: const TextStyle(fontWeight: FontWeight.w700),
                                    ),
                                    subtitle: Text(
                                      fc.user.username != null ? '@${fc.user.username}' : 'Tap to message',
                                      style: const TextStyle(color: AppTheme.textSecondary),
                                    ),
                                    trailing: const Icon(Icons.chat_bubble_outline_rounded, color: AppTheme.primaryDark),
                                    onTap: () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => DirectChatScreen(
                                            friend: fc.user,
                                            currentUserId: _currentUserId,
                                          ),
                                        ),
                                      );
                                    },
                                  );
                                },
                              ),
                            ),
                      _trips.isEmpty
                          ? const Center(
                              child: Text(
                                'No group trip chats yet.',
                                style: TextStyle(color: AppTheme.textSecondary),
                              ),
                            )
                          : RefreshIndicator(
                              onRefresh: _loadChats,
                              child: ListView.separated(
                                padding: const EdgeInsets.all(14),
                                itemCount: _trips.length,
                                separatorBuilder: (_, __) => const Divider(color: AppTheme.inputBorder),
                                itemBuilder: (_, idx) {
                                  final trip = _trips[idx];
                                  return ListTile(
                                    leading: const CircleAvatar(
                                      radius: 24,
                                      backgroundColor: AppTheme.primaryDark,
                                      child: Icon(Icons.groups_rounded, color: Colors.white),
                                    ),
                                    title: Text(trip.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                                    subtitle: Text(
                                      '${trip.memberCount} riders${trip.destinationName != null ? ' · ${trip.destinationName}' : ''}',
                                      style: const TextStyle(color: AppTheme.textSecondary),
                                    ),
                                    trailing: const Icon(Icons.chevron_right_rounded),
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
                                  );
                                },
                              ),
                            ),
                    ],
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: AppTheme.primaryDark,
        foregroundColor: Colors.white,
        onPressed: () {
          Navigator.push(context, MaterialPageRoute(builder: (_) => const GroupTripsHubScreen()));
        },
        child: const Icon(Icons.chat_rounded),
      ),
      bottomNavigationBar: RootuBottomNavBar(currentIndex: 3, onTap: _onBottomNavTap),
    );
  }
}
