import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../convoy/models/group_trip_models.dart';
import '../convoy/services/group_trip_api_service.dart';
import '../map/services/routing_service.dart';
import 'models/stranger_trip_models.dart';
import 'services/stranger_trip_api_service.dart';

class StrangerTripDetailScreen extends StatefulWidget {
  final String tripId;
  final StrangerTrip? initialTrip;
  final bool loadMapTiles;
  final bool enableLiveSocket;

  const StrangerTripDetailScreen({
    super.key,
    required this.tripId,
    this.initialTrip,
    this.loadMapTiles = true,
    this.enableLiveSocket = true,
  });

  @override
  State<StrangerTripDetailScreen> createState() => _StrangerTripDetailScreenState();
}

class _StrangerTripDetailScreenState extends State<StrangerTripDetailScreen> {
  final _noteController = TextEditingController();
  final _messageController = TextEditingController();
  final RealtimeChatSocket _chatSocket = RealtimeChatSocket();
  StreamSubscription<Map<String, dynamic>>? _socketSub;

  StrangerTrip? _trip;
  List<StrangerTripRequestItem> _requests = [];
  List<ChatMessage> _messages = [];
  List<LatLng> _routePolyline = [];
  bool _isLoading = true;
  bool _isSendingChat = false;
  bool _socketStarted = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _trip = widget.initialTrip;
    if (_trip != null) {
      _routePolyline = [
        LatLng(_trip!.meetLat, _trip!.meetLng),
        LatLng(_trip!.destLat, _trip!.destLng),
      ];
    }
    _loadAll();
  }

  @override
  void dispose() {
    _socketSub?.cancel();
    _chatSocket.dispose();
    _noteController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() => _isLoading = true);
    final res = await StrangerTripApiService.getTripDetails(widget.tripId);
    if (!mounted) return;

    if (!res.success || res.data == null) {
      setState(() {
        _isLoading = false;
        _statusMessage = res.message;
      });
      return;
    }

    final data = res.data!;
    setState(() {
      _trip = data.trip;
      _requests = data.requests;
      _routePolyline = [
        LatLng(data.trip.meetLat, data.trip.meetLng),
        LatLng(data.trip.destLat, data.trip.destLng),
      ];
      _isLoading = false;
    });

    // Fetch real road route asynchronously when tiles are enabled
    if (widget.loadMapTiles) {
      RoutingService.calculateRoute(
        start: LatLng(data.trip.meetLat, data.trip.meetLng),
        destination: LatLng(data.trip.destLat, data.trip.destLng),
        destinationName: data.trip.destName,
      ).then((route) {
        if (!mounted || route == null || route.polylinePoints.isEmpty) return;
        setState(() => _routePolyline = route.polylinePoints);
      });
    }

    if (data.trip.canAccessChat) {
      await _loadChatHistory();
      _ensureSocketConnected();
    }
  }

  Future<void> _loadChatHistory() async {
    final msgRes = await StrangerTripApiService.getMessages(widget.tripId);
    if (!mounted) return;
    if (msgRes.success && msgRes.data != null) {
      setState(() => _messages = msgRes.data!);
    }
  }

  void _ensureSocketConnected() {
    if (!widget.enableLiveSocket || _socketStarted) return;
    _socketStarted = true;
    _chatSocket.connect(strangerTripId: widget.tripId);
    _socketSub = _chatSocket.events.listen((event) {
      final type = event['type'];
      if (type == 'chat:stranger_message' && event['strangerTripId'] == widget.tripId) {
        final msgJson = event['message'] as Map<String, dynamic>?;
        if (msgJson != null && mounted) {
          final incoming = ChatMessage.fromJson(msgJson);
          if (!_messages.any((m) => m.id == incoming.id)) {
            setState(() => _messages.add(incoming));
          }
        }
      } else if (type == 'stranger_trip:removed' && event['strangerTripId'] == widget.tripId) {
        if (mounted) {
          setState(() {
            _statusMessage = 'Host updated your access to this trip.';
          });
          _loadAll();
        }
      } else if (type == 'ws:reconnected') {
        _loadChatHistory();
      }
    });
  }

  Future<void> _requestToJoin() async {
    final res = await StrangerTripApiService.requestToJoin(
      widget.tripId,
      note: _noteController.text,
    );
    if (!mounted) return;
    setState(() => _statusMessage = res.message);
    if (res.success) {
      _noteController.clear();
      await _loadAll();
    }
  }

  Future<void> _respond(String requesterId, String action) async {
    final res = await StrangerTripApiService.respondToRequest(
      widget.tripId,
      requesterId,
      action,
    );
    if (!mounted) return;
    setState(() => _statusMessage = res.message);
    if (res.success) {
      await _loadAll();
    }
  }

  Future<void> _changeTripStatus(String status) async {
    final res = await StrangerTripApiService.updateTripStatus(widget.tripId, status);
    if (!mounted) return;
    if (res.success && res.data != null) {
      setState(() {
        _trip = res.data;
        _statusMessage = 'Trip marked as $status';
      });
    } else {
      setState(() => _statusMessage = res.message);
    }
  }

  Future<void> _sendChat() async {
    final body = _messageController.text.trim();
    if (body.isEmpty || _isSendingChat) return;
    setState(() => _isSendingChat = true);

    final res = await StrangerTripApiService.sendMessage(widget.tripId, body);
    if (!mounted) return;
    setState(() => _isSendingChat = false);

    if (res.success && res.data != null) {
      _messageController.clear();
      if (!_messages.any((m) => m.id == res.data!.id)) {
        setState(() => _messages.add(res.data!));
      }
    } else {
      setState(() => _statusMessage = res.message);
    }
  }

  Future<void> _openReportDialog() async {
    final reasonController = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Report Stranger Trip'),
        content: TextField(
          controller: reasonController,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Reason',
            hintText: 'Describe the safety issue',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Submit')),
        ],
      ),
    );
    final reason = reasonController.text.trim();
    reasonController.dispose();
    if (submitted != true || reason.length < 4) return;

    final res = await StrangerTripApiService.reportTrip(widget.tripId, reason);
    if (!mounted) return;
    setState(() => _statusMessage = res.message);
  }

  @override
  Widget build(BuildContext context) {
    final trip = _trip;

    return Scaffold(
      appBar: AppBar(
        title: Text(trip?.title ?? 'Stranger Trip Details'),
        actions: [
          IconButton(
            tooltip: 'Report Trip',
            icon: const Icon(Icons.flag_outlined),
            onPressed: trip == null ? null : _openReportDialog,
          ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _loadAll,
          ),
        ],
      ),
      body: _isLoading && trip == null
          ? const Center(child: CircularProgressIndicator())
          : trip == null
              ? Center(child: Text(_statusMessage ?? 'Trip unavailable'))
              : Column(
                  children: [
                    if (_statusMessage != null)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(8),
                        color: Colors.teal.shade50,
                        child: Text(_statusMessage!),
                      ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.all(12),
                        children: [
                          // Map preview: Meet Point + Travel Point
                          SizedBox(
                            height: 190,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: FlutterMap(
                                options: MapOptions(
                                  initialCenter: LatLng(
                                    (trip.meetLat + trip.destLat) / 2,
                                    (trip.meetLng + trip.destLng) / 2,
                                  ),
                                  initialZoom: 11.5,
                                ),
                                children: [
                                  if (widget.loadMapTiles)
                                    TileLayer(
                                      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                      fallbackUrl:
                                          'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png',
                                      userAgentPackageName: 'app.rootu.mobility',
                                    ),
                                  if (_routePolyline.length >= 2)
                                    PolylineLayer(
                                      polylines: [
                                        Polyline(
                                          points: _routePolyline,
                                          strokeWidth: 4,
                                          color: Colors.teal.shade700,
                                        ),
                                      ],
                                    ),
                                  MarkerLayer(
                                    markers: [
                                      Marker(
                                        point: LatLng(trip.meetLat, trip.meetLng),
                                        width: 140,
                                        height: 52,
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 2,
                                              ),
                                              color: Colors.green.shade800,
                                              child: Text(
                                                'Meet: ${trip.shortTimeBadge}',
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 10,
                                                ),
                                              ),
                                            ),
                                            const Icon(Icons.location_on, color: Colors.green, size: 22),
                                          ],
                                        ),
                                      ),
                                      Marker(
                                        point: LatLng(trip.destLat, trip.destLng),
                                        width: 120,
                                        height: 46,
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 2,
                                              ),
                                              color: Colors.red.shade800,
                                              child: const Text(
                                                'Travel Point',
                                                style: TextStyle(color: Colors.white, fontSize: 10),
                                              ),
                                            ),
                                            const Icon(Icons.flag, color: Colors.red, size: 22),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Route & Host Summary Card
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'Host: ${trip.hostName}${trip.hostUsername != null ? ' (@${trip.hostUsername})' : ''}',
                                          style: const TextStyle(fontWeight: FontWeight.bold),
                                        ),
                                      ),
                                      Chip(label: Text(trip.status)),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text('1. Meet Point: ${trip.meetName}'),
                                  Text(
                                    'Start Time: ${trip.formattedDeparture}',
                                    style: const TextStyle(fontWeight: FontWeight.w600),
                                  ),
                                  const SizedBox(height: 4),
                                  Text('2. Travel Point: ${trip.destName}'),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Vehicle: ${trip.vehicleType} | Riders: ${trip.acceptedCount}/${trip.maxSeats}',
                                  ),
                                  if (trip.notes != null && trip.notes!.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Text('Notes: ${trip.notes}'),
                                  ],
                                ],
                              ),
                            ),
                          ),

                          // Host controls & Incoming Requests
                          if (trip.isHost) ...[
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                const Text('Trip Status: '),
                                const SizedBox(width: 8),
                                DropdownButton<String>(
                                  value: trip.status,
                                  items: const [
                                    DropdownMenuItem(value: 'OPEN', child: Text('OPEN')),
                                    DropdownMenuItem(value: 'FULL', child: Text('FULL')),
                                    DropdownMenuItem(value: 'STARTED', child: Text('STARTED')),
                                    DropdownMenuItem(value: 'COMPLETED', child: Text('COMPLETED')),
                                    DropdownMenuItem(value: 'CANCELLED', child: Text('CANCELLED')),
                                  ],
                                  onChanged: (v) {
                                    if (v != null) _changeTripStatus(v);
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Join Requests (${_requests.length})',
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            const SizedBox(height: 4),
                            if (_requests.isEmpty)
                              const Text('No riders have requested to join yet.'),
                            ..._requests.map(
                              (req) => Card(
                                child: ListTile(
                                  title: Text(
                                    '${req.requesterName}${req.requesterUsername != null ? ' (@${req.requesterUsername})' : ''}',
                                  ),
                                  subtitle: Text(
                                    'Status: ${req.status}${req.note != null ? '\nNote: ${req.note}' : ''}',
                                  ),
                                  isThreeLine: req.note != null,
                                  trailing: req.status == 'PENDING'
                                      ? Wrap(
                                          spacing: 4,
                                          children: [
                                            TextButton(
                                              onPressed: () =>
                                                  _respond(req.requesterId, 'ACCEPT'),
                                              child: const Text('Accept'),
                                            ),
                                            TextButton(
                                              onPressed: () =>
                                                  _respond(req.requesterId, 'DECLINE'),
                                              child: const Text('Decline'),
                                            ),
                                          ],
                                        )
                                      : TextButton(
                                          onPressed: () => _respond(req.requesterId, 'BLOCK'),
                                          child: const Text('Block'),
                                        ),
                                ),
                              ),
                            ),
                          ] else ...[
                            const SizedBox(height: 10),
                            if (trip.myRequestStatus == 'PENDING')
                              const Card(
                                child: ListTile(
                                  leading: Icon(Icons.hourglass_top),
                                  title: Text('Join request pending'),
                                  subtitle: Text(
                                    'Encrypted trip chat unlocks once the host accepts your request.',
                                  ),
                                ),
                              )
                            else if (trip.myRequestStatus == 'BLOCKED')
                              const Card(
                                child: ListTile(
                                  leading: Icon(Icons.block, color: Colors.red),
                                  title: Text('Access restricted by host'),
                                ),
                              )
                            else if (trip.myRequestStatus != 'ACCEPTED')
                              Card(
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    children: [
                                      const Text(
                                        'Request Double Opt-In to Join Trip',
                                        style: TextStyle(fontWeight: FontWeight.bold),
                                      ),
                                      const SizedBox(height: 8),
                                      TextField(
                                        controller: _noteController,
                                        decoration: const InputDecoration(
                                          labelText: 'Intro note to host (optional)',
                                          border: OutlineInputBorder(),
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      ElevatedButton(
                                        key: const Key('request_join_stranger_trip_btn'),
                                        onPressed: trip.status == 'OPEN' ? _requestToJoin : null,
                                        child: Text(
                                          trip.status == 'OPEN'
                                              ? 'Request to Join'
                                              : 'Trip ${trip.status}',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],

                          // Encrypted Stranger Trip Chat (unlocked ONLY after Double Opt-In acceptance)
                          if (trip.canAccessChat) ...[
                            const Divider(height: 24),
                            const Text(
                              'Encrypted Stranger Trip Chat (AES-256-GCM)',
                              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            const SizedBox(height: 8),
                            if (_messages.isEmpty)
                              const Text('No messages yet. Coordinate your meet point timing.'),
                            ..._messages.map(
                              (msg) => Container(
                                margin: const EdgeInsets.symmetric(vertical: 3),
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: Colors.grey.shade100,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${msg.senderName}${msg.senderUsername != null ? ' (@${msg.senderUsername})' : ''}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(msg.body),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (trip.canAccessChat)
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          border: Border(top: BorderSide(color: Colors.grey.shade300)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                key: const Key('stranger_chat_input'),
                                controller: _messageController,
                                decoration: const InputDecoration(
                                  hintText: 'Message accepted riders...',
                                  border: OutlineInputBorder(),
                                  isDense: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton(
                              key: const Key('stranger_chat_send_btn'),
                              onPressed: _isSendingChat ? null : _sendChat,
                              child: const Text('Send'),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
    );
  }
}

