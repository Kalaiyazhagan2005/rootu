import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/rootu_branding.dart';
import '../convoy/services/group_trip_api_service.dart';
import '../map/services/nominatim_search_service.dart';
import '../profile/services/platform_api_service.dart';
import '../stranger_trip/services/stranger_trip_api_service.dart';

class CreateTripScreen extends StatefulWidget {
  final String initialTripType; // 'Group Trip' or 'Stranger Trip'
  final LatLng initialCenter;
  final bool loadMapTiles;

  const CreateTripScreen({
    super.key,
    this.initialTripType = 'Group Trip',
    this.initialCenter = const LatLng(13.0827, 80.2707),
    this.loadMapTiles = true,
  });

  @override
  State<CreateTripScreen> createState() => _CreateTripScreenState();
}

class _CreateTripScreenState extends State<CreateTripScreen> {
  final _titleController = TextEditingController();
  final _startController = TextEditingController();
  final _destController = TextEditingController();
  final _detailsController = TextEditingController();
  final MapController _mapController = MapController();

  LatLng? _startPoint;
  LatLng? _destPoint;
  bool _tappingStart = true;

  late String _tripType;
  int _maxMembers = 4;
  int _openDays = 3;
  DateTime _travelDate = DateTime.now().add(const Duration(hours: 3));
  TimeOfDay _travelTime = TimeOfDay.fromDateTime(DateTime.now().add(const Duration(hours: 3)));

  List<BackendPlaceCandidate> _searchResults = [];
  bool _searchingStart = true;
  bool _isSearching = false;
  bool _isPublishing = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _tripType = widget.initialTripType;
  }

  @override
  void dispose() {
    _titleController.dispose();
    _startController.dispose();
    _destController.dispose();
    _detailsController.dispose();
    _mapController.dispose();
    super.dispose();
  }

  DateTime get _combinedDateTime => DateTime(
        _travelDate.year,
        _travelDate.month,
        _travelDate.day,
        _travelTime.hour,
        _travelTime.minute,
      );

  Future<void> _findLocation(String query, {required bool isStart}) async {
    if (query.trim().length < 2) {
      setState(() => _statusMessage = 'Type at least 2 characters to search.');
      return;
    }

    setState(() {
      _isSearching = true;
      _searchingStart = isStart;
      _statusMessage = null;
    });

    final backendRes = await PlatformApiService.searchPlaces(
      query,
      lat: widget.initialCenter.latitude,
      lng: widget.initialCenter.longitude,
    );

    List<BackendPlaceCandidate> results = backendRes.data ?? [];
    if (results.isEmpty) {
      final osm = await NominatimSearchService.search(query, userLocation: widget.initialCenter);
      results = osm
          .map(
            (r) => BackendPlaceCandidate(
              displayName: r.displayName,
              shortName: r.shortName,
              latitude: r.position.latitude,
              longitude: r.position.longitude,
              placeType: r.placeType,
            ),
          )
          .toList();
    }

    if (!mounted) return;
    setState(() {
      _isSearching = false;
      _searchResults = results;
      if (results.isEmpty) {
        _statusMessage = 'No places found. Tap on the map to set the pin.';
      }
    });
  }

  void _pickSearchResult(BackendPlaceCandidate candidate) {
    final pos = LatLng(candidate.latitude, candidate.longitude);
    setState(() {
      if (_searchingStart) {
        _startPoint = pos;
        _startController.text = candidate.shortName;
        _tappingStart = false;
      } else {
        _destPoint = pos;
        _destController.text = candidate.shortName;
      }
      _searchResults = [];
      _statusMessage = null;
    });
    _mapController.move(pos, 12.5);
  }

  Future<void> _handleMapTap(TapPosition tapPos, LatLng pos) async {
    final isStart = _tappingStart;
    setState(() {
      if (isStart) {
        _startPoint = pos;
        if (_startController.text.trim().isEmpty) {
          _startController.text = 'Meet (${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)})';
        }
        _tappingStart = false;
      } else {
        _destPoint = pos;
        if (_destController.text.trim().isEmpty) {
          _destController.text = 'Dest (${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)})';
        }
      }
    });

    final label = await NominatimSearchService.reverseGeocode(pos);
    if (!mounted || label == null || label.isEmpty) return;
    setState(() {
      if (isStart) {
        _startController.text = label;
      } else {
        _destController.text = label;
      }
    });
  }

  Future<void> _pickDateAndTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _travelDate.isBefore(now) ? now : _travelDate,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 180)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: _travelTime);
    if (!mounted) return;
    setState(() {
      _travelDate = date;
      if (time != null) _travelTime = time;
    });
  }

  Future<void> _publishTrip() async {
    final title = _titleController.text.trim();
    final startName = _startController.text.trim();
    final destName = _destController.text.trim();
    final details = _detailsController.text.trim();

    if (title.length < 2) {
      setState(() => _statusMessage = 'Please enter a trip title.');
      return;
    }

    setState(() {
      _isPublishing = true;
      _statusMessage = null;
    });

    if (_tripType == 'Stranger Trip') {
      if (_startPoint == null || startName.length < 2) {
        setState(() {
          _isPublishing = false;
          _statusMessage = 'Please select a Start / Meet Location.';
        });
        return;
      }
      if (_destPoint == null || destName.length < 2) {
        setState(() {
          _isPublishing = false;
          _statusMessage = 'Please select a Travel Destination.';
        });
        return;
      }

      final res = await StrangerTripApiService.createTrip(
        title: title,
        meetName: startName,
        meetLat: _startPoint!.latitude,
        meetLng: _startPoint!.longitude,
        destName: destName,
        destLat: _destPoint!.latitude,
        destLng: _destPoint!.longitude,
        departureAt: _combinedDateTime,
        maxSeats: _maxMembers,
        vehicleType: 'BIKE',
        notes: details,
      );
      if (!mounted) return;
      setState(() => _isPublishing = false);
      if (res.success) {
        Navigator.of(context).pop(true);
      } else {
        setState(() => _statusMessage = res.message);
      }
      return;
    }

    // Group Trip path
    final res = await GroupTripApiService.createTrip(
      title: title,
      destinationName: destName.isNotEmpty ? destName : (startName.isNotEmpty ? startName : null),
      description: details.isNotEmpty ? details : null,
    );
    if (!mounted) return;
    setState(() => _isPublishing = false);
    if (res.success) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _statusMessage = res.message);
    }
  }

  Widget _stepHeading(String numText, String title) {
    return Row(
      children: [
        CircleAvatar(
          radius: 11,
          backgroundColor: AppTheme.primaryDark,
          child: Text(
            numText,
            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.textPrimary),
        ),
      ],
    );
  }

  InputDecoration _cardInput(String hint, IconData icon) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: AppTheme.textHint, fontSize: 14),
      prefixIcon: Icon(icon, color: AppTheme.primaryDark, size: 20),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: AppTheme.inputBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: AppTheme.primaryDark, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dt = _combinedDateTime;
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final formattedDate = '${months[dt.month - 1]} ${dt.day}, ${dt.year} · ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

    return Scaffold(
      backgroundColor: AppTheme.backgroundCream,
      body: Column(
        children: [
          const RootuMountainHeader(title: 'Create Trip'),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(width: 10, height: 10, decoration: const BoxDecoration(color: AppTheme.primaryDark, shape: BoxShape.circle)),
                Container(width: 24, height: 2, color: AppTheme.mintSurface),
                Container(width: 10, height: 10, decoration: const BoxDecoration(color: AppTheme.mintSurface, shape: BoxShape.circle)),
                Container(width: 24, height: 2, color: AppTheme.mintSurface),
                Container(width: 10, height: 10, decoration: const BoxDecoration(color: AppTheme.mintSurface, shape: BoxShape.circle)),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_statusMessage != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.amber.shade700),
                      ),
                      child: Text(_statusMessage!, style: const TextStyle(fontSize: 13)),
                    ),
                  _stepHeading('1', 'Trip Title'),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('create_trip_title_input'),
                    controller: _titleController,
                    decoration: _cardInput('e.g. Ooty Adventure', Icons.terrain_rounded),
                  ),
                  const SizedBox(height: 14),
                  _stepHeading('2', 'Travel Plan (Start Location)'),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _startController,
                          decoration: _cardInput('Select Location', Icons.location_on_rounded),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: _isSearching ? null : () => _findLocation(_startController.text, isStart: true),
                        child: const Text('Find'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 165,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: FlutterMap(
                        mapController: _mapController,
                        options: MapOptions(
                          initialCenter: widget.initialCenter,
                          initialZoom: 11.5,
                          onTap: _handleMapTap,
                        ),
                        children: [
                          if (widget.loadMapTiles)
                            TileLayer(
                              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              fallbackUrl: 'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png',
                              userAgentPackageName: 'app.rootu.mobility',
                            ),
                          if (_startPoint != null && _destPoint != null)
                            PolylineLayer(
                              polylines: [
                                Polyline(
                                  points: [_startPoint!, _destPoint!],
                                  strokeWidth: 4,
                                  color: AppTheme.primaryDark,
                                ),
                              ],
                            ),
                          MarkerLayer(
                            markers: [
                              if (_startPoint != null)
                                Marker(
                                  point: _startPoint!,
                                  width: 34,
                                  height: 34,
                                  child: const Icon(Icons.location_on, color: AppTheme.primaryDark, size: 30),
                                ),
                              if (_destPoint != null)
                                Marker(
                                  point: _destPoint!,
                                  width: 34,
                                  height: 34,
                                  child: const Icon(Icons.location_on, color: Colors.red, size: 30),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_searchResults.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Card(
                      child: Column(
                        children: _searchResults
                            .map(
                              (c) => ListTile(
                                dense: true,
                                title: Text(c.shortName),
                                subtitle: Text(c.displayName, maxLines: 1, overflow: TextOverflow.ellipsis),
                                onTap: () => _pickSearchResult(c),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  _stepHeading('3', 'Travel Plan (Destination)'),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _destController,
                          decoration: _cardInput('Select Destination', Icons.flag_rounded),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: _isSearching ? null : () => _findLocation(_destController.text, isStart: false),
                        child: const Text('Find'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _stepHeading('4', 'Travel Date'),
                            const SizedBox(height: 6),
                            OutlinedButton.icon(
                              onPressed: _pickDateAndTime,
                              icon: const Icon(Icons.calendar_today_outlined, size: 16),
                              label: Text(formattedDate, overflow: TextOverflow.ellipsis),
                              style: OutlinedButton.styleFrom(
                                backgroundColor: Colors.white,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _stepHeading('5', 'Trip Type'),
                            const SizedBox(height: 6),
                            DropdownButtonFormField<String>(
                              initialValue: _tripType,
                              decoration: _cardInput('Type', Icons.groups_outlined),
                              items: const [
                                DropdownMenuItem(value: 'Group Trip', child: Text('Group Trip')),
                                DropdownMenuItem(value: 'Stranger Trip', child: Text('Stranger Trip')),
                              ],
                              onChanged: (v) => setState(() => _tripType = v ?? 'Group Trip'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _stepHeading('6', 'Max Members'),
                            const SizedBox(height: 6),
                            DropdownButtonFormField<int>(
                              initialValue: _maxMembers,
                              decoration: _cardInput('Seats', Icons.people_outline),
                              items: [2, 4, 6, 8, 12]
                                  .map((n) => DropdownMenuItem(value: n, child: Text('$n Members')))
                                  .toList(),
                              onChanged: (v) => setState(() => _maxMembers = v ?? 4),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _stepHeading('7', 'Open Until'),
                            const SizedBox(height: 6),
                            DropdownButtonFormField<int>(
                              initialValue: _openDays,
                              decoration: _cardInput('Window', Icons.access_time_outlined),
                              items: [1, 3, 7, 14]
                                  .map((d) => DropdownMenuItem(value: d, child: Text('$d Days')))
                                  .toList(),
                              onChanged: (v) => setState(() => _openDays = v ?? 3),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _stepHeading('8', 'Additional Details (Optional)'),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _detailsController,
                    maxLines: 2,
                    decoration: _cardInput('Add any extra details...', Icons.notes_rounded),
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 52,
                    child: ElevatedButton.icon(
                      key: const Key('publish_trip_btn'),
                      onPressed: _isPublishing ? null : _publishTrip,
                      icon: const Icon(Icons.send_rounded, size: 18),
                      label: _isPublishing
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('Publish Trip'),
                    ),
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

