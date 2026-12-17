import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../map/services/native_gps_service.dart';
import 'create_stranger_trip_screen.dart';
import 'models/stranger_trip_models.dart';
import 'services/stranger_trip_api_service.dart';
import 'stranger_trip_detail_screen.dart';

class StrangerTripsScreen extends StatefulWidget {
  final LatLng? initialLocation;
  final List<StrangerTrip>? initialTrips;
  final bool loadMapTiles;
  final bool skipInitialFetch;

  const StrangerTripsScreen({
    super.key,
    this.initialLocation,
    this.initialTrips,
    this.loadMapTiles = true,
    this.skipInitialFetch = false,
  });

  @override
  State<StrangerTripsScreen> createState() => _StrangerTripsScreenState();
}

class _StrangerTripsScreenState extends State<StrangerTripsScreen> {
  static const LatLng _defaultFallbackCenter = LatLng(13.0827, 80.2707);
  final MapController _mapController = MapController();

  late LatLng _userLocation;
  List<StrangerTrip> _trips = [];
  StrangerTrip? _selectedTrip;
  double _radiusKm = 50;
  DateTime? _dateFilter;
  bool _showMineOnly = false;
  bool _isLoading = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _userLocation = widget.initialLocation ?? _defaultFallbackCenter;
    if (widget.initialTrips != null) {
      _trips = List.of(widget.initialTrips!);
      if (_trips.isNotEmpty) {
        _selectedTrip = _trips.first;
      }
    }
    if (!widget.skipInitialFetch) {
      _initLocationAndLoad();
    }
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _initLocationAndLoad() async {
    if (widget.initialLocation == null) {
      try {
        final fix = await NativeGpsService.getImmediateHardwareFix();
        if (fix != null && mounted) {
          _userLocation = fix.position;
        }
      } catch (_) {
        // Keep fallback center if native GPS channel is unavailable
      }
    }
    await _loadTrips();
  }

  String? get _formattedDateFilter {
    if (_dateFilter == null) return null;
    final utc = _dateFilter!;
    return '${utc.year}-${utc.month.toString().padLeft(2, '0')}-${utc.day.toString().padLeft(2, '0')}';
  }

  Future<void> _loadTrips() async {
    setState(() {
      _isLoading = true;
      _statusMessage = null;
    });

    final res = _showMineOnly
        ? await StrangerTripApiService.listMyTrips()
        : await StrangerTripApiService.listNearbyTrips(
            lat: _userLocation.latitude,
            lng: _userLocation.longitude,
            radiusKm: _radiusKm,
            date: _formattedDateFilter,
          );

    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (res.success && res.data != null) {
        _trips = res.data!;
        if (_trips.isNotEmpty &&
            (_selectedTrip == null || !_trips.any((t) => t.id == _selectedTrip!.id))) {
          _selectedTrip = _trips.first;
        } else if (_trips.isEmpty) {
          _selectedTrip = null;
        }
      } else {
        _statusMessage = res.message;
      }
    });
  }

  Future<void> _pickDateFilter() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dateFilter ?? now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 90)),
    );
    if (picked != null && mounted) {
      setState(() => _dateFilter = picked);
      await _loadTrips();
    }
  }

  Future<void> _openCreateTrip() async {
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CreateStrangerTripScreen(
          initialCenter: _userLocation,
          loadMapTiles: widget.loadMapTiles,
        ),
      ),
    );
    if (created == true && mounted) {
      await _loadTrips();
    }
  }

  Future<void> _openTripDetails(StrangerTrip trip) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StrangerTripDetailScreen(
          tripId: trip.id,
          initialTrip: trip,
          loadMapTiles: widget.loadMapTiles,
        ),
      ),
    );
    if (!widget.skipInitialFetch && mounted) {
      await _loadTrips();
    }
  }

  List<Marker> _buildMarkers() {
    final markers = <Marker>[
      Marker(
        point: _userLocation,
        width: 34,
        height: 34,
        child: const Icon(Icons.my_location, color: Colors.blue, size: 26),
      ),
    ];

    for (final trip in _trips) {
      final isSelected = _selectedTrip?.id == trip.id;

      // 1st Pin: Meet Point with Host Name + Start Date & Time badge
      markers.add(
        Marker(
          point: LatLng(trip.meetLat, trip.meetLng),
          width: 155,
          height: 54,
          child: GestureDetector(
            onTap: () => setState(() => _selectedTrip = trip),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: isSelected ? Colors.green.shade900 : Colors.green.shade700,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: Colors.white, width: 1),
                  ),
                  child: Text(
                    '${trip.shortTimeBadge} | ${trip.hostName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 10),
                  ),
                ),
                Icon(
                  Icons.location_on,
                  color: isSelected ? Colors.green.shade900 : Colors.green,
                  size: isSelected ? 26 : 22,
                ),
              ],
            ),
          ),
        ),
      );

      // 2nd Pin: Travel Point / Destination (always visible for selected trip, subtle for others)
      markers.add(
        Marker(
          point: LatLng(trip.destLat, trip.destLng),
          width: 130,
          height: 44,
          child: GestureDetector(
            onTap: () => setState(() => _selectedTrip = trip),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (isSelected)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.red.shade800,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      'To: ${trip.destName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: 10),
                    ),
                  ),
                Icon(
                  Icons.flag,
                  color: isSelected ? Colors.red.shade800 : Colors.red.shade400,
                  size: isSelected ? 24 : 18,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return markers;
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedTrip;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Stranger Trip Discovery'),
        actions: [
          TextButton(
            onPressed: _openCreateTrip,
            child: const Text('+ Post Trip'),
          ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _loadTrips,
          ),
        ],
      ),
      body: Column(
        children: [
          // Filter bar: Nearby vs My Trips, Radius, Date
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('Nearby'),
                  selected: !_showMineOnly,
                  onSelected: (_) {
                    if (_showMineOnly) {
                      setState(() => _showMineOnly = false);
                      _loadTrips();
                    }
                  },
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('My Trips'),
                  selected: _showMineOnly,
                  onSelected: (_) {
                    if (!_showMineOnly) {
                      setState(() => _showMineOnly = true);
                      _loadTrips();
                    }
                  },
                ),
                if (!_showMineOnly) ...[
                  const SizedBox(width: 10),
                  DropdownButton<double>(
                    value: _radiusKm,
                    items: const [
                      DropdownMenuItem(value: 10, child: Text('Within 10 km')),
                      DropdownMenuItem(value: 25, child: Text('Within 25 km')),
                      DropdownMenuItem(value: 50, child: Text('Within 50 km')),
                      DropdownMenuItem(value: 100, child: Text('Within 100 km')),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        setState(() => _radiusKm = v);
                        _loadTrips();
                      }
                    },
                  ),
                  const SizedBox(width: 8),
                  ActionChip(
                    label: Text(
                      _formattedDateFilter != null
                          ? 'Date: $_formattedDateFilter'
                          : 'Any Date',
                    ),
                    onPressed: _pickDateFilter,
                  ),
                  if (_dateFilter != null)
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      tooltip: 'Clear date filter',
                      onPressed: () {
                        setState(() => _dateFilter = null);
                        _loadTrips();
                      },
                    ),
                ],
              ],
            ),
          ),

          if (_statusMessage != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              color: Colors.amber.shade50,
              child: Text(_statusMessage!),
            ),

          // Top Half: Visual Map showing Meet Points (+ start time) and Travel Destinations
          Expanded(
            flex: 5,
            child: FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: _userLocation,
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
                if (selected != null)
                  PolylineLayer(
                    polylines: [
                      Polyline(
                        points: [
                          LatLng(selected.meetLat, selected.meetLng),
                          LatLng(selected.destLat, selected.destLng),
                        ],
                        strokeWidth: 4,
                        color: Colors.teal.shade700,
                      ),
                    ],
                  ),
                MarkerLayer(markers: _buildMarkers()),
              ],
            ),
          ),

          // Bottom Half: Around-user Stranger Trips list below map
          Expanded(
            flex: 5,
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _trips.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text('No Stranger Trips found nearby.'),
                            const SizedBox(height: 8),
                            ElevatedButton(
                              onPressed: _openCreateTrip,
                              child: const Text('Post a Stranger Trip'),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(8),
                        itemCount: _trips.length,
                        itemBuilder: (context, index) {
                          final trip = _trips[index];
                          final isSelected = _selectedTrip?.id == trip.id;
                          final distanceLabel = trip.distanceKm != null
                              ? '${trip.distanceKm!.toStringAsFixed(1)} km away'
                              : '';

                          return Card(
                            elevation: isSelected ? 3 : 1,
                            color: isSelected ? Colors.teal.shade50 : null,
                            child: ListTile(
                              onTap: () {
                                setState(() => _selectedTrip = trip);
                                _mapController.move(
                                  LatLng(trip.meetLat, trip.meetLng),
                                  12.0,
                                );
                              },
                              title: Text(
                                '${trip.hostName}${trip.hostUsername != null ? ' (@${trip.hostUsername})' : ''} - ${trip.title}',
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Meet: ${trip.meetName} (${trip.formattedDeparture})',
                                  ),
                                  Text('Travel To: ${trip.destName}'),
                                  Text(
                                    '${trip.vehicleType} | ${trip.acceptedCount}/${trip.maxSeats} joined${distanceLabel.isNotEmpty ? ' | $distanceLabel' : ''}',
                                  ),
                                ],
                              ),
                              isThreeLine: true,
                              trailing: ElevatedButton(
                                onPressed: () => _openTripDetails(trip),
                                child: Text(
                                  trip.canAccessChat
                                      ? 'Open'
                                      : (trip.myRequestStatus == 'PENDING'
                                          ? 'Pending'
                                          : 'View'),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}

