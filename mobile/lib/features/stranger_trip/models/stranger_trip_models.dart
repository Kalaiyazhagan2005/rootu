class StrangerTrip {
  final String id;
  final String hostId;
  final String hostName;
  final String? hostUsername;
  final String title;
  final String meetName;
  final double meetLat;
  final double meetLng;
  final String destName;
  final double destLat;
  final double destLng;
  final DateTime departureAt;
  final int maxSeats;
  final int acceptedCount;
  final String vehicleType;
  final String? notes;
  final String status;
  final String? myRequestStatus;
  final bool isHost;
  final double? distanceKm;
  final DateTime createdAt;

  const StrangerTrip({
    required this.id,
    required this.hostId,
    required this.hostName,
    this.hostUsername,
    required this.title,
    required this.meetName,
    required this.meetLat,
    required this.meetLng,
    required this.destName,
    required this.destLat,
    required this.destLng,
    required this.departureAt,
    required this.maxSeats,
    required this.acceptedCount,
    required this.vehicleType,
    this.notes,
    required this.status,
    this.myRequestStatus,
    required this.isHost,
    this.distanceKm,
    required this.createdAt,
  });

  bool get canAccessChat => isHost || myRequestStatus == 'ACCEPTED';

  String get formattedDeparture {
    final local = departureAt.toLocal();
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final month = months[local.month - 1];
    final day = local.day.toString().padLeft(2, '0');
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$day $month, $hh:$mm';
  }

  String get shortTimeBadge {
    final local = departureAt.toLocal();
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final month = months[local.month - 1];
    final day = local.day.toString();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return '$day $month $hh:$mm';
  }

  factory StrangerTrip.fromJson(Map<String, dynamic> json) {
    return StrangerTrip(
      id: json['id'] as String,
      hostId: json['hostId'] as String,
      hostName: json['hostName'] as String? ?? 'Unknown Rider',
      hostUsername: json['hostUsername'] as String?,
      title: json['title'] as String,
      meetName: json['meetName'] as String,
      meetLat: (json['meetLat'] as num).toDouble(),
      meetLng: (json['meetLng'] as num).toDouble(),
      destName: json['destName'] as String,
      destLat: (json['destLat'] as num).toDouble(),
      destLng: (json['destLng'] as num).toDouble(),
      departureAt: DateTime.parse(json['departureAt'].toString()),
      maxSeats: (json['maxSeats'] as num?)?.toInt() ?? 3,
      acceptedCount: (json['acceptedCount'] as num?)?.toInt() ?? 0,
      vehicleType: json['vehicleType'] as String? ?? 'BIKE',
      notes: json['notes'] as String?,
      status: json['status'] as String? ?? 'OPEN',
      myRequestStatus: json['myRequestStatus'] as String?,
      isHost: json['isHost'] as bool? ?? false,
      distanceKm: (json['distanceKm'] as num?)?.toDouble(),
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'].toString())
          : DateTime.now(),
    );
  }
}

class StrangerTripRequestItem {
  final String id;
  final String strangerTripId;
  final String requesterId;
  final String requesterName;
  final String? requesterUsername;
  final String? note;
  final String status;
  final DateTime createdAt;

  const StrangerTripRequestItem({
    required this.id,
    required this.strangerTripId,
    required this.requesterId,
    required this.requesterName,
    this.requesterUsername,
    this.note,
    required this.status,
    required this.createdAt,
  });

  factory StrangerTripRequestItem.fromJson(Map<String, dynamic> json) {
    return StrangerTripRequestItem(
      id: json['id'] as String,
      strangerTripId: json['strangerTripId'] as String,
      requesterId: json['requesterId'] as String,
      requesterName: json['requesterName'] as String? ?? 'Rider',
      requesterUsername: json['requesterUsername'] as String?,
      note: json['note'] as String?,
      status: json['status'] as String? ?? 'PENDING',
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'].toString())
          : DateTime.now(),
    );
  }
}

class StrangerTripDetailData {
  final StrangerTrip trip;
  final List<StrangerTripRequestItem> requests;

  const StrangerTripDetailData({
    required this.trip,
    required this.requests,
  });
}

