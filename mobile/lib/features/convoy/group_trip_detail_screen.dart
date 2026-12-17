import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'models/group_trip_models.dart';
import 'services/group_trip_api_service.dart';

class GroupTripDetailScreen extends StatefulWidget {
  final String tripId;
  final String currentUserId;

  const GroupTripDetailScreen({
    super.key,
    required this.tripId,
    required this.currentUserId,
  });

  @override
  State<GroupTripDetailScreen> createState() => _GroupTripDetailScreenState();
}

class _GroupTripDetailScreenState extends State<GroupTripDetailScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final _chatController = TextEditingController();
  final _scrollController = ScrollController();
  final _socket = RealtimeChatSocket();
  StreamSubscription<Map<String, dynamic>>? _socketSub;

  GroupTrip? _trip;
  List<TripMember> _members = [];
  TripInvite? _invite;
  List<ChatMessage> _messages = [];
  bool _isLoading = true;
  bool _isSending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadAll();
    _initRealtime();
  }

  Future<void> _initRealtime() async {
    await _socket.connect(tripId: widget.tripId);
    _socketSub = _socket.events.listen((event) {
      final type = event['type'];
      if (type == 'ws:reconnected') {
        _syncMessagesOnly();
        return;
      }
      if (type == 'trip:removed' && event['tripId'] == widget.tripId) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('You were removed from this group trip.')),
        );
        Navigator.of(context).pop();
        return;
      }
      if (type == 'chat:trip_message' &&
          event['tripId'] == widget.tripId &&
          event['message'] is Map<String, dynamic>) {
        final msg = ChatMessage.fromJson(event['message'] as Map<String, dynamic>);
        if (!_messages.any((m) => m.id == msg.id)) {
          if (!mounted) return;
          setState(() => _messages.add(msg));
          _scrollToBottom();
        }
      }
    });
  }

  Future<void> _syncMessagesOnly() async {
    final msgRes = await GroupTripApiService.getTripMessages(widget.tripId);
    if (!mounted) return;
    if (msgRes.success && msgRes.data != null) {
      setState(() => _messages = msgRes.data!);
      _scrollToBottom();
    }
  }

  Future<void> _loadAll() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    final detailRes = await GroupTripApiService.getTripDetail(widget.tripId);
    final msgRes = await GroupTripApiService.getTripMessages(widget.tripId);

    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (detailRes.success && detailRes.data != null) {
        _trip = detailRes.data!['trip'] as GroupTrip;
        _members = detailRes.data!['members'] as List<TripMember>;
        _invite = detailRes.data!['invite'] as TripInvite;
      } else {
        _error = detailRes.message;
      }
      if (msgRes.success && msgRes.data != null) {
        _messages = msgRes.data!;
      }
    });
    _scrollToBottom();
  }

  Future<void> _sendMessage() async {
    final text = _chatController.text.trim();
    if (text.isEmpty || _isSending) return;

    setState(() {
      _isSending = true;
      _error = null;
    });

    final res = await GroupTripApiService.sendTripMessage(widget.tripId, text);
    if (!mounted) return;
    setState(() => _isSending = false);

    if (res.success && res.data != null) {
      _chatController.clear();
      if (!_messages.any((m) => m.id == res.data!.id)) {
        setState(() => _messages.add(res.data!));
      }
      _scrollToBottom();
    } else {
      setState(() => _error = res.message);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  Future<void> _showInviteDialog() async {
    if (_invite == null) return;
    final isAdmin = _trip?.isAdmin ?? false;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: const Text('Invite Friends (With or Without App)'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Share this join code or link with friends. Friends without RootU can open the link to install and join automatically:'),
                  const SizedBox(height: 12),
                  SelectableText(
                    'Join Code: ${_invite!.joinCode}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 8),
                  SelectableText(
                    'Link: ${_invite!.shareUrl}',
                    style: const TextStyle(fontSize: 13),
                  ),
                  if (_invite!.expiresAt != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Expires: ${_invite!.expiresAt!.toLocal().toString().split('.').first}',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                  ],
                ],
              ),
              actions: [
                if (isAdmin)
                  TextButton(
                    onPressed: () async {
                      final regen = await GroupTripApiService.regenerateInvite(widget.tripId);
                      if (regen.success && regen.data != null) {
                        setState(() => _invite = regen.data);
                        setDialogState(() {});
                      }
                    },
                    child: const Text('Regenerate Code'),
                  ),
                TextButton(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _invite!.shareMessage));
                    Navigator.of(ctx).pop();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Invite message copied to clipboard')),
                    );
                  },
                  child: const Text('Copy Invite'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('Close'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _showAddFriendDialog() async {
    final friendsRes = await GroupTripApiService.listFriends();
    if (!mounted) return;
    if (!friendsRes.success || friendsRes.data == null) {
      setState(() => _error = friendsRes.message);
      return;
    }

    final currentIds = _members.map((m) => m.userId).toSet();
    final availableFriends = (friendsRes.data!['friends'] ?? [])
        .where((f) => !currentIds.contains(f.user.id))
        .toList();

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Friend to Group Trip'),
        content: SizedBox(
          width: double.maxFinite,
          child: availableFriends.isEmpty
              ? const Text('All your current friends are already in this trip, or you have no accepted friends yet.')
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: availableFriends.length,
                  itemBuilder: (context, idx) {
                    final f = availableFriends[idx];
                    return ListTile(
                      title: Text(f.user.fullName),
                      subtitle: Text(f.user.username != null ? '@${f.user.username}' : 'No username set'),
                      trailing: ElevatedButton(
                        onPressed: () async {
                          final addRes = await GroupTripApiService.addFriendToTrip(
                            widget.tripId,
                            f.user.id,
                          );
                          if (ctx.mounted) Navigator.of(ctx).pop();
                          if (addRes.success && addRes.data != null && mounted) {
                            setState(() => _members = addRes.data!);
                            _loadAll();
                          } else if (mounted) {
                            setState(() => _error = addRes.message);
                          }
                        },
                        child: const Text('Add'),
                      ),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleAdmin(TripMember member) async {
    final nextRole = member.isAdmin ? 'RIDER' : 'ADMIN';
    final res = await GroupTripApiService.updateMemberRole(widget.tripId, member.userId, nextRole);
    if (!mounted) return;
    if (res.success && res.data != null) {
      setState(() => _members = res.data!);
      _loadAll();
    } else {
      setState(() => _error = res.message);
    }
  }

  Future<void> _removeMember(TripMember member) async {
    final res = await GroupTripApiService.removeMember(widget.tripId, member.userId);
    if (!mounted) return;
    if (res.success) {
      if (member.userId == widget.currentUserId) {
        Navigator.of(context).pop();
      } else if (res.data != null) {
        setState(() => _members = res.data!);
      }
    } else {
      setState(() => _error = res.message);
    }
  }

  @override
  void dispose() {
    _socketSub?.cancel();
    _socket.dispose();
    _tabController.dispose();
    _chatController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = _trip?.isAdmin ?? false;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_trip?.title ?? 'Group Trip'),
            if (_trip?.destinationName != null && _trip!.destinationName!.isNotEmpty)
              Text(
                _trip!.destinationName!,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.normal),
              ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _showInviteDialog,
            icon: const Icon(Icons.person_add_alt_1),
            tooltip: 'Invite Friends',
          ),
          IconButton(
            onPressed: _loadAll,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Group Chat'),
            Tab(text: 'Members & Admins'),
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
                      _buildChatTab(),
                      _buildMembersTab(isAdmin),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildChatTab() {
    return Column(
      children: [
        Expanded(
          child: _messages.isEmpty
              ? const Center(child: Text('No messages yet. Start the group conversation.'))
              : ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.all(12),
                  itemCount: _messages.length,
                  itemBuilder: (context, idx) {
                    final msg = _messages[idx];
                    if (msg.messageType == 'SYSTEM') {
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Center(
                          child: Text(
                            msg.body,
                            style: const TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                        ),
                      );
                    }

                    final isMe = msg.senderId == widget.currentUserId;
                    final senderLabel = isMe
                        ? 'You'
                        : (msg.senderUsername != null
                            ? '${msg.senderName} (@${msg.senderUsername})'
                            : msg.senderName);

                    return Align(
                      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        padding: const EdgeInsets.all(10),
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.of(context).size.width * 0.78,
                        ),
                        decoration: BoxDecoration(
                          color: isMe ? Colors.green.shade50 : Colors.grey.shade200,
                          border: Border.all(color: Colors.grey.shade400),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              senderLabel,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Colors.black54,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(msg.body),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _chatController,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _sendMessage(),
                    decoration: const InputDecoration(
                      hintText: 'Message group trip...',
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _isSending ? null : _sendMessage,
                  child: const Text('Send'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMembersTab(bool amIAdmin) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (amIAdmin)
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _showAddFriendDialog,
                    icon: const Icon(Icons.group_add),
                    label: const Text('Add Friend'),
                  ),
                ),
              if (amIAdmin) const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _showInviteDialog,
                  icon: const Icon(Icons.share),
                  label: const Text('Invite Non-App Friend'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ListView.separated(
              itemCount: _members.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, idx) {
                final m = _members[idx];
                final isCreator = m.userId == _trip?.creatorId;
                final isSelf = m.userId == widget.currentUserId;
                final roleLabel = isCreator
                    ? 'ORGANIZER / ADMIN'
                    : (m.isAdmin ? 'ADMIN' : 'MEMBER');

                return ListTile(
                  title: Text(isSelf ? '${m.fullName} (You)' : m.fullName),
                  subtitle: Text(
                    '${m.username != null ? '@${m.username}  ' : ''}$roleLabel',
                  ),
                  trailing: (amIAdmin && !isCreator)
                      ? PopupMenuButton<String>(
                          onSelected: (value) {
                            if (value == 'toggle_admin') {
                              _toggleAdmin(m);
                            } else if (value == 'remove') {
                              _removeMember(m);
                            }
                          },
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: 'toggle_admin',
                              child: Text(m.isAdmin ? 'Remove Admin' : 'Make Admin'),
                            ),
                            if (!isSelf)
                              const PopupMenuItem(
                                value: 'remove',
                                child: Text('Remove from Trip'),
                              ),
                          ],
                        )
                      : null,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

