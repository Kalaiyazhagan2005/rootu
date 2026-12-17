import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../map/services/nominatim_search_service.dart';
import 'services/stranger_trip_api_service.dart';

class CreateStrangerTripScreen extends StatefulWidget {
  final LatLng initialCenter;
  final bool loadMapTiles;

  const CreateStrangerTripScreen({
    super.key,
    required this.initialCenter,
    this.loadMapTiles = true,
  });

  @override
  State<CreateStrangerTripScreen> createState() => _CreateStrangerTripScreenState();
}

class _CreateStrangerTripScreenState extends State<CreateStrangerTripScreen> {
  final _titleController = TextEditingController();
  final _meetController = TextEditingController();
  final _destController = TextEditingController();
  final _notesController = TextEditingController();
  final MapController _mapController = MapController();

  LatLng? _meetPoint;
  LatLng? _destPoint;
  bool _selectingMeetOnMap = true;

  DateTime _selectedDate = DateTime.now().add(const Duration(hours: 2));
  TimeOfDay _selectedTime = TimeOfDay.fromDateTime(
    DateTime.now().add(const Duration(hours: 2)),
  );
  String _vehicleType = 'BIKE';
  int _maxSeats = 3;

  List<NominatimResult> _searchResults = [];
  bool _searchingForMeet = true;
  bool _isSearching = false;
  bool _isSubmitting = false;
  String? _statusMessage;

  @override
  void dispose() {
    _titleController.dispose();
    _meetController.dispose();
    _destController.dispose();
    _notesController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  DateTime get _combinedDeparture => DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _selectedTime.hour,
        _selectedTime.minute,
      );

  Future<void> _searchPlace(String query, {required bool isMeet}) async {
    if (query.trim().length < 2) {
      setState(() => _statusMessage = 'Enter at least 2 characters to search a location.');
      return;
    }
    setState(() {
      _isSearching = true;
      _searchingForMeet = isMeet;
      _statusMessage = null;
    });
    final results = await NominatimSearchService.search(
      query,
      userLocation: widget.initialCenter,
    );
    if (!mounted) return;
    setState(() {
      _isSearching = false;
      _searchResults = results;
      if (results.isEmpty) {
        _statusMessage = 'No places found. You can also tap directly on the map below.';
      }
    });
  }

  void _selectSearchResult(NominatimResult result) {
    setState(() {
      if (_searchingForMeet) {
        _meetPoint = result.position;
        _meetController.text = result.shortName;
        _selectingMeetOnMap = false;
      } else {
        _destPoint = result.position;
        _destController.text = result.shortName;
      }
      _searchResults = [];
      _statusMessage = null;
    });
    _mapController.move(result.position, 13.0);
  }

  Future<void> _handleMapTap(TapPosition tapPosition, LatLng point) async {
    final targetMeet = _selectingMeetOnMap;
    setState(() {
      if (targetMeet) {
        _meetPoint = point;
        if (_meetController.text.trim().isEmpty) {
          _meetController.text =
              'Meet (${point.latitude.toStringAsFixed(4)}, ${point.longitude.toStringAsFixed(4)})';
        }
      } else {
        _destPoint = point;
        if (_destController.text.trim().isEmpty) {
          _destController.text =
              'Destination (${point.latitude.toStringAsFixed(4)}, ${point.longitude.toStringAsFixed(4)})';
        }
      }
      _statusMessage = null;
    });

    final label = await NominatimSearchService.reverseGeocode(point);
    if (!mounted || label == null || label.isEmpty) return;
    setState(() {
      if (targetMeet) {
        _meetController.text = label;
      } else {
        _destController.text = label;
      }
    });
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate.isBefore(now) ? now : _selectedDate,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 90)),
    );
    if (picked != null && mounted) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );
    if (picked != null && mounted) {
      setState(() => _selectedTime = picked);
    }
  }

  Future<void> _submit() async {
    final title = _titleController.text.trim();
    final meetName = _meetController.text.trim();
    final destName = _destController.text.trim();

    if (title.length < 2) {
      setState(() => _statusMessage = 'Please enter a trip title.');
      return;
    }
    if (_meetPoint == null || meetName.length < 2) {
      setState(() => _statusMessage = 'Please search or tap the map to set the Meet Point.');
      return;
    }
    if (_destPoint == null || destName.length < 2) {
      setState(() => _statusMessage = 'Please search or tap the map to set the Travel Destination.');
      return;
    }
    if (_combinedDeparture.isBefore(DateTime.now().subtract(const Duration(minutes: 5)))) {
      setState(() => _statusMessage = 'Start date and time must be in the future.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _statusMessage = null;
    });

    final res = await StrangerTripApiService.createTrip(
      title: title,
      meetName: meetName,
      meetLat: _meetPoint!.latitude,
      meetLng: _meetPoint!.longitude,
      destName: destName,
      destLat: _destPoint!.latitude,
      destLng: _destPoint!.longitude,
      departureAt: _combinedDeparture,
      maxSeats: _maxSeats,
      vehicleType: _vehicleType,
      notes: _notesController.text.trim(),
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (res.success) {
      Navigator.pop(context, true);
    } else {
      setState(() => _statusMessage = res.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dep = _combinedDeparture;
    final dateText =
        '${dep.year}-${dep.month.toString().padLeft(2, '0')}-${dep.day.toString().padLeft(2, '0')}';
    final timeText =
        '${dep.hour.toString().padLeft(2, '0')}:${dep.minute.toString().padLeft(2, '0')}';

    return Scaffold(
      appBar: AppBar(title: const Text('Post Stranger Trip')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          if (_statusMessage != null)
            Container(
              padding: const EdgeInsets.all(10),
              margin: const EdgeInsets.only(bottom: 10),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                border: Border.all(color: Colors.amber.shade700),
              ),
              child: Text(_statusMessage!),
            ),
          TextField(
            key: const Key('stranger_trip_title_input'),
            controller: _titleController,
            decoration: const InputDecoration(
              labelText: 'Trip Title',
              hintText: 'e.g. Morning Coastal Highway Ride',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),

          // 1st Location: Meet Point
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('stranger_trip_meet_input'),
                  controller: _meetController,
                  decoration: InputDecoration(
                    labelText: '1. Meet Point (Start Location)',
                    hintText: 'Search or tap map below',
                    border: const OutlineInputBorder(),
                    suffixIcon: _meetPoint != null
                        ? const Icon(Icons.check_circle, color: Colors.green)
                        : null,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: _isSearching
                    ? null
                    : () => _searchPlace(_meetController.text, isMeet: true),
                child: const Text('Find'),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // 2nd Location: Travel Destination
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('stranger_trip_dest_input'),
                  controller: _destController,
                  decoration: InputDecoration(
                    labelText: '2. Travel Point (Destination)',
                    hintText: 'Search or tap map below',
                    border: const OutlineInputBorder(),
                    suffixIcon: _destPoint != null
                        ? const Icon(Icons.check_circle, color: Colors.red)
                        : null,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                onPressed: _isSearching
                    ? null
                    : () => _searchPlace(_destController.text, isMeet: false),
                child: const Text('Find'),
              ),
            ],
          ),

          if (_searchResults.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade400)),
              child: Column(
                children: _searchResults
                    .map(
                      (item) => ListTile(
                        dense: true,
                        title: Text(item.shortName),
                        subtitle: Text(
                          item.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () => _selectSearchResult(item),
                      ),
                    )
                    .toList(),
              ),
            ),
          ],

          const SizedBox(height: 10),
          Row(
            children: [
              ChoiceChip(
                label: const Text('Tap Map: 1. Meet Point'),
                selected: _selectingMeetOnMap,
                onSelected: (_) => setState(() => _selectingMeetOnMap = true),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('Tap Map: 2. Travel Point'),
                selected: !_selectingMeetOnMap,
                onSelected: (_) => setState(() => _selectingMeetOnMap = false),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 210,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: widget.initialCenter,
                  initialZoom: 12.0,
                  onTap: _handleMapTap,
                ),
                children: [
                  if (widget.loadMapTiles)
                    TileLayer(
                      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      fallbackUrl: 'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png',
                      userAgentPackageName: 'app.rootu.mobility',
                    ),
                  if (_meetPoint != null && _destPoint != null)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: [_meetPoint!, _destPoint!],
                          strokeWidth: 4,
                          color: Colors.teal,
                        ),
                      ],
                    ),
                  MarkerLayer(
                    markers: [
                      if (_meetPoint != null)
                        Marker(
                          point: _meetPoint!,
                          width: 110,
                          height: 44,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                color: Colors.green.shade800,
                                child: const Text(
                                  'Meet Point',
                                  style: TextStyle(color: Colors.white, fontSize: 10),
                                ),
                              ),
                              const Icon(Icons.location_on, color: Colors.green, size: 22),
                            ],
                          ),
                        ),
                      if (_destPoint != null)
                        Marker(
                          point: _destPoint!,
                          width: 110,
                          height: 44,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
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
          const Text(
            'Meet Date & Start Time',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_today, size: 18),
                  label: Text('Date: $dateText'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _pickTime,
                  icon: const Icon(Icons.access_time, size: 18),
                  label: Text('Time: $timeText'),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _vehicleType,
                  decoration: const InputDecoration(
                    labelText: 'Vehicle',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'BIKE', child: Text('Bike')),
                    DropdownMenuItem(value: 'CAR', child: Text('Car')),
                    DropdownMenuItem(value: 'OTHER', child: Text('Other')),
                  ],
                  onChanged: (v) => setState(() => _vehicleType = v ?? 'BIKE'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButtonFormField<int>(
                  initialValue: _maxSeats,
                  decoration: const InputDecoration(
                    labelText: 'Open Seats',
                    border: OutlineInputBorder(),
                  ),
                  items: List.generate(
                    10,
                    (i) => DropdownMenuItem(value: i + 1, child: Text('${i + 1} riders')),
                  ),
                  onChanged: (v) => setState(() => _maxSeats = v ?? 3),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),
          TextField(
            controller: _notesController,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Notes (Optional)',
              hintText: 'Helmet required, luggage rules, pace...',
              border: OutlineInputBorder(),
            ),
          ),

          const SizedBox(height: 16),
          SizedBox(
            height: 46,
            child: ElevatedButton(
              key: const Key('submit_stranger_trip_btn'),
              onPressed: _isSubmitting ? null : _submit,
              child: _isSubmitting
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Publish Stranger Trip'),
            ),
          ),
        ],
        ),
      ),
    );
  }
}

