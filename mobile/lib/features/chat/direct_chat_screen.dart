import 'dart:async';
import 'package:flutter/material.dart';
import '../convoy/models/group_trip_models.dart';
import '../convoy/services/group_trip_api_service.dart';

class DirectChatScreen extends StatefulWidget {
  final PublicUser friend;
  final String currentUserId;

  const DirectChatScreen({
    super.key,
    required this.friend,
    required this.currentUserId,
  });

  @override
  State<DirectChatScreen> createState() => _DirectChatScreenState();
}

class _DirectChatScreenState extends State<DirectChatScreen> {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final _socket = RealtimeChatSocket();
  StreamSubscription<Map<String, dynamic>>? _socketSub;

  List<ChatMessage> _messages = [];
  bool _isLoading = true;
  bool _isSending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadMessages();
    _initRealtime();
  }

  Future<void> _initRealtime() async {
    await _socket.connect();
    _socketSub = _socket.events.listen((event) {
      if (event['type'] == 'ws:reconnected') {
        _loadMessages(silent: true);
        return;
      }
      if (event['type'] == 'chat:dm_message' && event['message'] is Map<String, dynamic>) {
        final msg = ChatMessage.fromJson(event['message'] as Map<String, dynamic>);
        final recipientId = event['recipientId'] as String?;
        final senderIsFriend = msg.senderId == widget.friend.id &&
            (recipientId == null || recipientId == widget.currentUserId);
        final isMyEchoForThisFriend = msg.senderId == widget.currentUserId &&
            recipientId == widget.friend.id;
        if ((senderIsFriend || isMyEchoForThisFriend) && !_messages.any((m) => m.id == msg.id)) {
          if (!mounted) return;
          setState(() => _messages.add(msg));
          _scrollToBottom();
        }
      }
    });
  }

  Future<void> _loadMessages({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }

    final res = await GroupTripApiService.getDmMessages(widget.friend.id);
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (res.success && res.data != null) {
        _messages = res.data!;
      } else if (!silent) {
        _error = res.message;
      }
    });
    _scrollToBottom();
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty || _isSending) return;

    setState(() {
      _isSending = true;
      _error = null;
    });

    final res = await GroupTripApiService.sendDmMessage(widget.friend.id, text);
    if (!mounted) return;
    setState(() => _isSending = false);

    if (res.success && res.data != null) {
      _messageController.clear();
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

  @override
  void dispose() {
    _socketSub?.cancel();
    _socket.dispose();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.friend.username != null
        ? '${widget.friend.fullName} (@${widget.friend.username})'
        : widget.friend.fullName;

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          IconButton(
            onPressed: _loadMessages,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
          ),
        ],
      ),
      body: Column(
        children: [
          if (_error != null)
            Container(
              width: double.infinity,
              color: Colors.red.shade50,
              padding: const EdgeInsets.all(8),
              child: Text(_error!, style: const TextStyle(color: Colors.red)),
            ),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                    ? const Center(child: Text('No messages yet. Say hello.'))
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.all(12),
                        itemCount: _messages.length,
                        itemBuilder: (context, index) {
                          final msg = _messages[index];
                          final isMe = msg.senderId == widget.currentUserId;
                          return Align(
                            alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              padding: const EdgeInsets.all(10),
                              constraints: BoxConstraints(
                                maxWidth: MediaQuery.of(context).size.width * 0.75,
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
                                    isMe ? 'You' : msg.senderName,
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
                      controller: _messageController,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _sendMessage(),
                      decoration: const InputDecoration(
                        hintText: 'Write a message...',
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
      ),
    );
  }
}

