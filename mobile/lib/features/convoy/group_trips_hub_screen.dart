import 'package:flutter/material.dart';
import '../auth/services/auth_api_service.dart';
import '../chat/direct_chat_screen.dart';
import 'group_trip_detail_screen.dart';
import 'models/group_trip_models.dart';
import 'services/group_trip_api_service.dart';

class GroupTripsHubScreen extends StatefulWidget {
  const GroupTripsHubScreen({super.key});

  @override
  State<GroupTripsHubScreen> createState() => _GroupTripsHubScreenState();
}

class _GroupTripsHubScreenState extends State<GroupTripsHubScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final _searchController = TextEditingController();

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
    _tabController = TabController(length: 2, vsync: this);
    _loadDashboard();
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

  Future<void> _performSearch(String query) async {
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
          title: const Text('Set Your Username'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Friends can search and add you using this username.'),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                decoration: const InputDecoration(
                  labelText: 'Username',
                  hintText: 'e.g. rider_arjun',
                  border: OutlineInputBorder(),
                ),
              ),
              if (dialogError != null) ...[
                const SizedBox(height: 8),
                Text(dialogError!, style: const TextStyle(color: Colors.red, fontSize: 12)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final res = await GroupTripApiService.setUsername(controller.text.trim());
                if (res.success && res.data != null) {
                  if (mounted) {
                    setState(() => _myUsername = res.data!.username);
                  }
                  if (ctx.mounted) Navigator.of(ctx).pop();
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
  }

  Future<void> _showCreateTripDialog() async {
    final titleController = TextEditingController();
    final destinationController = TextEditingController();
    final selectedFriendIds = <String>{};
    String? dialogError;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Create Group Trip'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: titleController,
                  decoration: const InputDecoration(
                    labelText: 'Trip Name',
                    hintText: 'e.g. Goa Weekend Ride',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: destinationController,
                  decoration: const InputDecoration(
                    labelText: 'Destination (Optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (_friends.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  const Text(
                    'Add Friends Now:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  ..._friends.map((f) {
                    final checked = selectedFriendIds.contains(f.user.id);
                    return CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(f.user.fullName),
                      subtitle: f.user.username != null ? Text('@${f.user.username}') : null,
                      value: checked,
                      onChanged: (val) {
                        setDialogState(() {
                          if (val == true) {
                            selectedFriendIds.add(f.user.id);
                          } else {
                            selectedFriendIds.remove(f.user.id);
                          }
                        });
                      },
                    );
                  }),
                ],
                if (dialogError != null) ...[
                  const SizedBox(height: 8),
                  Text(dialogError!, style: const TextStyle(color: Colors.red, fontSize: 12)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final title = titleController.text.trim();
                if (title.length < 2) {
                  setDialogState(() => dialogError = 'Enter a trip name (min 2 chars)');
                  return;
                }
                final res = await GroupTripApiService.createTrip(
                  title: title,
                  destinationName: destinationController.text.trim(),
                  friendIds: selectedFriendIds.toList(),
                );
                if (res.success && res.data != null) {
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  await _loadDashboard();
                  if (mounted) {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => GroupTripDetailScreen(
                          tripId: res.data!.id,
                          currentUserId: _currentUserId,
                        ),
                      ),
                    ).then((_) => _loadDashboard());
                  }
                } else {
                  setDialogState(() => dialogError = res.message);
                }
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showJoinByCodeDialog() async {
    final codeController = TextEditingController();
    String? dialogError;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Join Group Trip'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: codeController,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Invite Code',
                  hintText: 'Enter 8-character join code',
                  border: OutlineInputBorder(),
                ),
              ),
              if (dialogError != null) ...[
                const SizedBox(height: 8),
                Text(dialogError!, style: const TextStyle(color: Colors.red, fontSize: 12)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final code = codeController.text.trim();
                if (code.length < 4) {
                  setDialogState(() => dialogError = 'Enter a valid invite code');
                  return;
                }
                final res = await GroupTripApiService.joinTripByCode(code);
                if (res.success && res.data != null) {
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  await _loadDashboard();
                  if (mounted) {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => GroupTripDetailScreen(
                          tripId: res.data!.id,
                          currentUserId: _currentUserId,
                        ),
                      ),
                    ).then((_) => _loadDashboard());
                  }
                } else {
                  setDialogState(() => dialogError = res.message);
                }
              },
              child: const Text('Join'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Group Trips & Friends'),
        actions: [
          IconButton(
            onPressed: _loadDashboard,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Group Trips'),
            Tab(text: 'Friends & Chat'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (_error != null)
                  Container(
                    width: double.infinity,
                    color: Colors.red.shade50,
                    padding: const EdgeInsets.all(8),
                    child: Text(_error!, style: const TextStyle(color: Colors.red)),
                  ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildTripsTab(),
                      _buildFriendsTab(),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildTripsTab() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _showCreateTripDialog,
                  icon: const Icon(Icons.add),
                  label: const Text('Create Trip'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _showJoinByCodeDialog,
                  icon: const Icon(Icons.login),
                  label: const Text('Join by Code'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: _trips.isEmpty
                ? const Center(
                    child: Text('No group trips yet. Create one or join using an invite code.'),
                  )
                : ListView.separated(
                    itemCount: _trips.length,
                    separatorBuilder: (_, __) => const Divider(),
                    itemBuilder: (context, idx) {
                      final trip = _trips[idx];
                      return ListTile(
                        title: Text(trip.title),
                        subtitle: Text(
                          '${trip.destinationName ?? 'No destination set'} - ${trip.memberCount} members'
                          '${trip.isAdmin ? ' (ADMIN)' : ''}',
                        ),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () {
                          Navigator.of(context)
                              .push(
                                MaterialPageRoute(
                                  builder: (_) => GroupTripDetailScreen(
                                    tripId: trip.id,
                                    currentUserId: _currentUserId,
                                  ),
                                ),
                              )
                              .then((_) => _loadDashboard());
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildFriendsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade400),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_myFullName, style: const TextStyle(fontWeight: FontWeight.bold)),
                      Text(
                        _myUsername != null ? '@$_myUsername' : 'No username set yet',
                        style: const TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: _showSetUsernameDialog,
                  child: Text(_myUsername != null ? 'Edit Username' : 'Set Username'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Friend Search Bar
          TextField(
            controller: _searchController,
            onChanged: _performSearch,
            decoration: const InputDecoration(
              labelText: 'Search contacts by username or name',
              hintText: 'Type at least 2 characters...',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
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
            ..._searchResults.map((user) {
              Widget trailing;
              if (user.relationshipStatus == 'FRIENDS') {
                trailing = TextButton(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => DirectChatScreen(
                          friend: user,
                          currentUserId: _currentUserId,
                        ),
                      ),
                    );
                  },
                  child: const Text('Message'),
                );
              } else if (user.relationshipStatus == 'PENDING_OUTGOING') {
                trailing = const Text('Requested', style: TextStyle(color: Colors.grey));
              } else if (user.relationshipStatus == 'PENDING_INCOMING') {
                trailing = ElevatedButton(
                  onPressed: () async {
                    await GroupTripApiService.respondFriendRequest(user.id, 'ACCEPT');
                    await _loadDashboard();
                    _performSearch(_searchController.text);
                  },
                  child: const Text('Accept'),
                );
              } else {
                trailing = ElevatedButton(
                  onPressed: () async {
                    await GroupTripApiService.sendFriendRequest(targetUserId: user.id);
                    await _loadDashboard();
                    _performSearch(_searchController.text);
                  },
                  child: const Text('Add Friend'),
                );
              }

              return ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(user.fullName),
                subtitle: Text(user.username != null ? '@${user.username}' : 'No username'),
                trailing: trailing,
              );
            }),
          ],
          const SizedBox(height: 16),

          if (_incomingRequests.isNotEmpty) ...[
            const Text('Friend Requests', style: TextStyle(fontWeight: FontWeight.bold)),
            ..._incomingRequests.map((req) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(req.user.fullName),
                  subtitle: Text(req.user.username != null ? '@${req.user.username}' : ''),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ElevatedButton(
                        onPressed: () async {
                          await GroupTripApiService.respondFriendRequest(req.user.id, 'ACCEPT');
                          _loadDashboard();
                        },
                        child: const Text('Accept'),
                      ),
                      const SizedBox(width: 8),
                      TextButton(
                        onPressed: () async {
                          await GroupTripApiService.respondFriendRequest(req.user.id, 'DECLINE');
                          _loadDashboard();
                        },
                        child: const Text('Decline'),
                      ),
                    ],
                  ),
                )),
            const SizedBox(height: 16),
          ],

          if (_outgoingRequests.isNotEmpty) ...[
            const Text('Sent Requests', style: TextStyle(fontWeight: FontWeight.bold)),
            ..._outgoingRequests.map((req) => ListTile(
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
                )),
            const SizedBox(height: 16),
          ],

          const Text('My Friends', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          if (_friends.isEmpty)
            const Text('No friends yet. Search by username or name above to connect.')
          else
            ..._friends.map((f) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(f.user.fullName),
                  subtitle: Text(f.user.username != null ? '@${f.user.username}' : 'No username'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ElevatedButton(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => DirectChatScreen(
                                friend: f.user,
                                currentUserId: _currentUserId,
                              ),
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
                        tooltip: 'Remove Friend',
                      ),
                    ],
                  ),
                )),
        ],
      ),
    );
  }
}

