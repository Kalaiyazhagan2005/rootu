import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/rootu_branding.dart';
import '../auth/services/auth_api_service.dart';
import '../chat/chat_hub_screen.dart';
import '../chat/direct_chat_screen.dart';
import '../home/home_screen.dart';
import '../profile/profile_screen.dart';
import '../trips/create_trip_screen.dart';
import 'group_trip_detail_screen.dart';
import 'join_by_code_screen.dart';
import 'models/group_trip_models.dart';
import 'services/group_trip_api_service.dart';

class GroupTripsHubScreen extends StatefulWidget {
  const GroupTripsHubScreen({super.key});

  @override
  State<GroupTripsHubScreen> createState() => _GroupTripsHubScreenState();
}

class _GroupTripsHubScreenState extends State<GroupTripsHubScreen> {
  final _tripFilterController = TextEditingController();
  final _friendSearchController = TextEditingController();

  int _selectedTab = 0; // 0: Group Trips, 1: Friends & Chat
  String _currentUserId = '';
  String? _myUsername;
  String _myFullName = '';

  List<GroupTrip> _trips = [];
  List<FriendConnection> _friends = [];
  List<FriendConnection> _incomingRequests = [];
  List<FriendConnection> _outgoingRequests = [];
  List<PublicUser> _searchResults = [];

  bool _isLoading = true;
  bool _isSearching = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  @override
  void dispose() {
    _tripFilterController.dispose();
    _friendSearchController.dispose();
    super.dispose();
  }

  Future<void> _loadDashboard() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    final profileRes = await AuthApiService.getProfile();
    final tripsRes = await GroupTripApiService.listMyTrips();
    final friendsRes = await GroupTripApiService.listFriends();

    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (profileRes.success && profileRes.data != null) {
        _currentUserId = profileRes.data!['id'] as String? ?? '';
        _myFullName = profileRes.data!['fullName'] as String? ?? '';
        _myUsername = profileRes.data!['username'] as String?;
      }
      if (tripsRes.success && tripsRes.data != null) {
        _trips = tripsRes.data!;
      } else if (!tripsRes.success) {
        _error = tripsRes.message;
      }
      if (friendsRes.success && friendsRes.data != null) {
        _friends = friendsRes.data!['friends'] ?? [];
        _incomingRequests = friendsRes.data!['incomingRequests'] ?? [];
        _outgoingRequests = friendsRes.data!['outgoingRequests'] ?? [];
      }
    });
  }

  Future<void> _performFriendSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) {
      setState(() {
        _searchResults = [];
        _isSearching = false;
      });
      return;
    }

    setState(() => _isSearching = true);
    final res = await GroupTripApiService.searchUsers(trimmed);
    if (!mounted) return;
    setState(() {
      _isSearching = false;
      if (res.success && res.data != null) {
        _searchResults = res.data!;
      }
    });
  }

  Future<void> _showSetUsernameDialog() async {
    final controller = TextEditingController(text: _myUsername ?? '');
    String? dialogError;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Set Your RootU Username'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                decoration: const InputDecoration(
                  labelText: 'Username',
                  hintText: 'e.g. arjun_rides',
                  prefixText: '@',
                ),
              ),
              if (dialogError != null) ...[
                const SizedBox(height: 8),
                Text(dialogError!, style: const TextStyle(color: AppTheme.errorRed, fontSize: 12)),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final res = await GroupTripApiService.setUsername(controller.text.trim());
                if (res.success && res.data != null) {
                  if (ctx.mounted) Navigator.pop(ctx);
                  _loadDashboard();
                } else {
                  setDialogState(() => dialogError = res.message);
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
  }

  Future<void> _openCreateTrip() async {
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const CreateTripScreen(initialTripType: 'Group Trip')),
    );
    if (created == true && mounted) {
      await _loadDashboard();
    }
  }

  Future<void> _openJoinByCode() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const JoinGroupTripScreen()),
    );
    if (mounted) {
      await _loadDashboard();
    }
  }

  void _onBottomNavTap(int index) {
    if (index == 1) return;
    if (index == 0) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const HomeScreen()));
    } else if (index == 2) {
      _openCreateTrip();
    } else if (index == 3) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const ChatHubScreen()));
    } else if (index == 4) {
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const ProfileScreen()));
    }
  }

  List<GroupTrip> get _filteredTrips {
    final q = _tripFilterController.text.trim().toLowerCase();
    if (q.isEmpty) return _trips;
    return _trips.where((t) {
      return t.title.toLowerCase().contains(q) ||
          (t.destinationName ?? '').toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundCream,
      body: Column(
        children: [
          RootuMountainHeader(
            title: 'Group Trips & Friends',
            trailing: IconButton(
              icon: const Icon(Icons.refresh_rounded, color: AppTheme.primaryDark),
              onPressed: _loadDashboard,
            ),
          ),
          // Segmented Toggle Pill
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 18),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: AppTheme.inputBorder),
            ),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedTab = 0),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      decoration: BoxDecoration(
                        color: _selectedTab == 0 ? AppTheme.primaryDark : Colors.transparent,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.groups_rounded,
                            size: 18,
                            color: _selectedTab == 0 ? Colors.white : AppTheme.primaryDark,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Group Trips',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: _selectedTab == 0 ? Colors.white : AppTheme.primaryDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedTab = 1),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      decoration: BoxDecoration(
                        color: _selectedTab == 1 ? AppTheme.primaryDark : Colors.transparent,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 18,
                            color: _selectedTab == 1 ? Colors.white : AppTheme.primaryDark,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Friends & Chat',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: _selectedTab == 1 ? Colors.white : AppTheme.primaryDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
              child: Text(_error!, style: const TextStyle(color: AppTheme.errorRed, fontSize: 13)),
            ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _selectedTab == 0
                    ? _buildGroupTripsBody()
                    : _buildFriendsTab(),
          ),
        ],
      ),
      bottomNavigationBar: RootuBottomNavBar(
        currentIndex: 1,
        centerIsCreateFab: true,
        onTap: _onBottomNavTap,
      ),
    );
  }

  Widget _buildGroupTripsBody() {
    final visible = _filteredTrips;
    return RefreshIndicator(
      onRefresh: _loadDashboard,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
        children: [
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _openCreateTrip,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.mintSurface,
                    foregroundColor: AppTheme.primaryDark,
                    elevation: 0,
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Create Trip'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _openJoinByCode,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.mintSurface,
                    foregroundColor: AppTheme.primaryDark,
                    elevation: 0,
                  ),
                  icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                  label: const Text('Join by Code'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _tripFilterController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search trips...',
              hintStyle: const TextStyle(color: AppTheme.textHint),
              prefixIcon: const Icon(Icons.search_rounded, color: AppTheme.primaryDark),
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(28),
                borderSide: const BorderSide(color: AppTheme.inputBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(28),
                borderSide: const BorderSide(color: AppTheme.primaryDark),
              ),
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'My Trips',
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: AppTheme.textPrimary),
          ),
          const SizedBox(height: 10),
          if (visible.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Column(
                children: [
                  Container(
                    width: 160,
                    height: 120,
                    decoration: BoxDecoration(
                      color: AppTheme.mintSurface,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: const Icon(Icons.groups_rounded, size: 64, color: AppTheme.primaryDark),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'No group trips yet.',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Create one or join using an invite code.',
                    style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                  ),
                ],
              ),
            )
          else
            ...visible.map(
              (trip) => Card(
                color: Colors.white,
                elevation: 0,
                margin: const EdgeInsets.only(bottom: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: const BorderSide(color: AppTheme.inputBorder),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => GroupTripDetailScreen(
                          tripId: trip.id,
                          currentUserId: _currentUserId,
                        ),
                      ),
                    ).then((_) => _loadDashboard());
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Container(
                          width: 96,
                          height: 82,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [AppTheme.primaryDark, AppTheme.primaryMid],
                            ),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(Icons.terrain_rounded, color: Colors.white, size: 42),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                trip.title,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                trip.destinationName ?? 'Convoy Route',
                                style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                children: [
                                  const Icon(Icons.people_outline, size: 15, color: AppTheme.textSecondary),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${trip.memberCount} joined · ${trip.myRole}',
                                    style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AppTheme.mintSurface,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  'Code: ${trip.joinCode}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.primaryDark,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: AppTheme.primaryDark),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFriendsTab() {
    return RefreshIndicator(
      onRefresh: _loadDashboard,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 20),
        children: [
          Card(
            color: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: AppTheme.inputBorder),
            ),
            child: ListTile(
              title: Text(_myFullName, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(_myUsername != null ? '@$_myUsername' : 'No username set yet'),
              trailing: TextButton(
                onPressed: _showSetUsernameDialog,
                child: Text(_myUsername != null ? 'Edit Username' : 'Set Username'),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _friendSearchController,
            onChanged: _performFriendSearch,
            decoration: InputDecoration(
              hintText: 'Search contacts by username or name...',
              prefixIcon: const Icon(Icons.search_rounded, color: AppTheme.primaryDark),
              filled: true,
              fillColor: Colors.white,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(28),
                borderSide: const BorderSide(color: AppTheme.inputBorder),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(28),
                borderSide: const BorderSide(color: AppTheme.primaryDark),
              ),
            ),
          ),
          if (_isSearching)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (_searchResults.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Text('Search Results', style: TextStyle(fontWeight: FontWeight.bold)),
            ..._searchResults.map(
              (user) => ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(user.fullName),
                subtitle: Text(user.username != null ? '@${user.username}' : 'No username'),
                trailing: user.relationshipStatus == 'FRIENDS'
                    ? TextButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => DirectChatScreen(friend: user, currentUserId: _currentUserId),
                            ),
                          );
                        },
                        child: const Text('Message'),
                      )
                    : user.relationshipStatus == 'PENDING_OUTGOING'
                        ? const Text('Requested', style: TextStyle(color: AppTheme.textSecondary))
                        : ElevatedButton(
                            onPressed: () async {
                              if (user.relationshipStatus == 'PENDING_INCOMING') {
                                await GroupTripApiService.respondFriendRequest(user.id, 'ACCEPT');
                              } else {
                                await GroupTripApiService.sendFriendRequest(targetUserId: user.id);
                              }
                              await _loadDashboard();
                              _performFriendSearch(_friendSearchController.text);
                            },
                            child: Text(user.relationshipStatus == 'PENDING_INCOMING' ? 'Accept' : 'Add Friend'),
                          ),
              ),
            ),
          ],
          if (_incomingRequests.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text('Friend Requests', style: TextStyle(fontWeight: FontWeight.bold)),
            ..._incomingRequests.map(
              (req) => ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(req.user.fullName),
                subtitle: Text(req.user.username != null ? '@${req.user.username}' : ''),
                trailing: Wrap(
                  spacing: 6,
                  children: [
                    ElevatedButton(
                      onPressed: () async {
                        await GroupTripApiService.respondFriendRequest(req.user.id, 'ACCEPT');
                        _loadDashboard();
                      },
                      child: const Text('Accept'),
                    ),
                    TextButton(
                      onPressed: () async {
                        await GroupTripApiService.respondFriendRequest(req.user.id, 'DECLINE');
                        _loadDashboard();
                      },
                      child: const Text('Decline'),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (_outgoingRequests.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text('Sent Requests', style: TextStyle(fontWeight: FontWeight.bold)),
            ..._outgoingRequests.map(
              (req) => ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(req.user.fullName),
                subtitle: Text(req.user.username != null ? '@${req.user.username}' : ''),
                trailing: TextButton(
                  onPressed: () async {
                    await GroupTripApiService.removeFriend(req.user.id);
                    _loadDashboard();
                  },
                  child: const Text('Cancel'),
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          const Text('My Friends', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 6),
          if (_friends.isEmpty)
            const Text('No friends yet. Search by username above to connect.')
          else
            ..._friends.map(
              (f) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: AppTheme.mintSurface,
                  child: Text(
                    f.user.fullName.isNotEmpty ? f.user.fullName[0].toUpperCase() : 'F',
                    style: const TextStyle(color: AppTheme.primaryDark, fontWeight: FontWeight.w700),
                  ),
                ),
                title: Text(f.user.fullName, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(f.user.username != null ? '@${f.user.username}' : ''),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ElevatedButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => DirectChatScreen(friend: f.user, currentUserId: _currentUserId),
                          ),
                        );
                      },
                      child: const Text('Chat'),
                    ),
                    IconButton(
                      icon: const Icon(Icons.person_remove_outlined),
                      onPressed: () async {
                        await GroupTripApiService.removeFriend(f.user.id);
                        _loadDashboard();
                      },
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
