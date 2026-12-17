import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/constants/app_config.dart';
import '../../auth/services/auth_api_service.dart';
import '../../convoy/models/group_trip_models.dart';
import '../../convoy/services/group_trip_api_service.dart';
import '../models/stranger_trip_models.dart';

class StrangerTripApiService {
  static const Duration _timeout = Duration(seconds: 10);

  static Map<String, String> _headers() {
    final token = AuthApiService.accessToken ?? '';
    return {
      'Content-Type': 'application/json',
      if (token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  static Future<http.Response> _authorizedSend(
    Future<http.Response> Function(Map<String, String> headers) requestFn,
  ) async {
    var res = await requestFn(_headers()).timeout(_timeout);
    if (res.statusCode == 401 && AuthApiService.refreshToken != null) {
      final refreshed = await AuthApiService.refreshTokens();
      if (refreshed.success) {
        res = await requestFn(_headers()).timeout(_timeout);
      }
    }
    return res;
  }

  static String _extractError(Map<String, dynamic> json, String fallback) {
    if (json['details'] is Map && (json['details'] as Map).isNotEmpty) {
      final firstVal = (json['details'] as Map).values.first;
      if (firstVal is List && firstVal.isNotEmpty) {
        return firstVal.first.toString();
      }
    }
    return (json['error'] as String?) ?? fallback;
  }

  static Future<ApiResult<List<StrangerTrip>>> listNearbyTrips({
    required double lat,
    required double lng,
    double radiusKm = 50,
    String? date,
  }) async {
    try {
      final params = <String, String>{
        'lat': lat.toString(),
        'lng': lng.toString(),
        'radiusKm': radiusKm.toString(),
        if (date != null && date.isNotEmpty) 'date': date,
      };
      final uri = Uri.parse('${AppConfig.apiBaseUrl}/api/v1/stranger-trips/nearby')
          .replace(queryParameters: params);
      final res = await _authorizedSend((h) => http.get(uri, headers: h));
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200) {
        final list = (json['trips'] as List<dynamic>)
            .map((e) => StrangerTrip.fromJson(e as Map<String, dynamic>))
            .toList();
        return ApiResult(success: true, data: list);
      }
      return ApiResult(success: false, message: _extractError(json, 'Failed to load nearby trips'));
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server. Ensure backend is running.');
    }
  }

  static Future<ApiResult<List<StrangerTrip>>> listMyTrips() async {
    try {
      final res = await _authorizedSend(
        (h) => http.get(
          Uri.parse('${AppConfig.apiBaseUrl}/api/v1/stranger-trips/mine'),
          headers: h,
        ),
      );
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200) {
        final list = (json['trips'] as List<dynamic>)
            .map((e) => StrangerTrip.fromJson(e as Map<String, dynamic>))
            .toList();
        return ApiResult(success: true, data: list);
      }
      return ApiResult(success: false, message: _extractError(json, 'Failed to load your trips'));
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server. Ensure backend is running.');
    }
  }

  static Future<ApiResult<StrangerTrip>> createTrip({
    required String title,
    required String meetName,
    required double meetLat,
    required double meetLng,
    required String destName,
    required double destLat,
    required double destLng,
    required DateTime departureAt,
    required int maxSeats,
    required String vehicleType,
    String? notes,
  }) async {
    try {
      final res = await _authorizedSend(
        (h) => http.post(
          Uri.parse('${AppConfig.apiBaseUrl}/api/v1/stranger-trips'),
          headers: h,
          body: jsonEncode({
            'title': title.trim(),
            'meetName': meetName.trim(),
            'meetLat': meetLat,
            'meetLng': meetLng,
            'destName': destName.trim(),
            'destLat': destLat,
            'destLng': destLng,
            'departureAt': departureAt.toUtc().toIso8601String(),
            'maxSeats': maxSeats,
            'vehicleType': vehicleType,
            if (notes != null && notes.trim().isNotEmpty) 'notes': notes.trim(),
          }),
        ),
      );
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 201) {
        return ApiResult(
          success: true,
          data: StrangerTrip.fromJson(json['trip'] as Map<String, dynamic>),
          message: 'Stranger trip posted',
        );
      }
      return ApiResult(success: false, message: _extractError(json, 'Failed to post trip'));
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server. Ensure backend is running.');
    }
  }

  static Future<ApiResult<StrangerTripDetailData>> getTripDetails(String tripId) async {
    try {
      final res = await _authorizedSend(
        (h) => http.get(
          Uri.parse('${AppConfig.apiBaseUrl}/api/v1/stranger-trips/$tripId'),
          headers: h,
        ),
      );
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200) {
        final trip = StrangerTrip.fromJson(json['trip'] as Map<String, dynamic>);
        final requests = ((json['requests'] as List<dynamic>?) ?? [])
            .map((e) => StrangerTripRequestItem.fromJson(e as Map<String, dynamic>))
            .toList();
        return ApiResult(
          success: true,
          data: StrangerTripDetailData(trip: trip, requests: requests),
        );
      }
      return ApiResult(success: false, message: _extractError(json, 'Failed to load trip details'));
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server. Ensure backend is running.');
    }
  }

  static Future<ApiResult<StrangerTrip>> updateTripStatus(String tripId, String status) async {
    try {
      final res = await _authorizedSend(
        (h) => http.patch(
          Uri.parse('${AppConfig.apiBaseUrl}/api/v1/stranger-trips/$tripId/status'),
          headers: h,
          body: jsonEncode({'status': status}),
        ),
      );
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200) {
        return ApiResult(
          success: true,
          data: StrangerTrip.fromJson(json['trip'] as Map<String, dynamic>),
        );
      }
      return ApiResult(success: false, message: _extractError(json, 'Failed to update status'));
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server. Ensure backend is running.');
    }
  }

  static Future<ApiResult<String>> requestToJoin(String tripId, {String? note}) async {
    try {
      final res = await _authorizedSend(
        (h) => http.post(
          Uri.parse('${AppConfig.apiBaseUrl}/api/v1/stranger-trips/$tripId/request'),
          headers: h,
          body: jsonEncode({
            if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
          }),
        ),
      );
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200) {
        final req = json['request'] as Map<String, dynamic>?;
        final status = (req?['status'] as String?) ?? 'PENDING';
        return ApiResult(success: true, data: status, message: 'Request submitted ($status)');
      }
      return ApiResult(success: false, message: _extractError(json, 'Failed to request join'));
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server. Ensure backend is running.');
    }
  }

  static Future<ApiResult<bool>> respondToRequest(
    String tripId,
    String requesterId,
    String action,
  ) async {
    try {
      final res = await _authorizedSend(
        (h) => http.patch(
          Uri.parse('${AppConfig.apiBaseUrl}/api/v1/stranger-trips/$tripId/requests/$requesterId'),
          headers: h,
          body: jsonEncode({'action': action}),
        ),
      );
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200) {
        return ApiResult(success: true, data: true, message: 'Request updated ($action)');
      }
      return ApiResult(success: false, message: _extractError(json, 'Failed to update request'));
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server. Ensure backend is running.');
    }
  }

  static Future<ApiResult<List<ChatMessage>>> getMessages(String tripId) async {
    try {
      final res = await _authorizedSend(
        (h) => http.get(
          Uri.parse('${AppConfig.apiBaseUrl}/api/v1/stranger-trips/$tripId/messages'),
          headers: h,
        ),
      );
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200) {
        final list = (json['messages'] as List<dynamic>)
            .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
            .toList();
        return ApiResult(success: true, data: list);
      }
      return ApiResult(success: false, message: _extractError(json, 'Failed to load messages'));
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server. Ensure backend is running.');
    }
  }

  static Future<ApiResult<ChatMessage>> sendMessage(String tripId, String body) async {
    try {
      final res = await _authorizedSend(
        (h) => http.post(
          Uri.parse('${AppConfig.apiBaseUrl}/api/v1/stranger-trips/$tripId/messages'),
          headers: h,
          body: jsonEncode({'body': body.trim()}),
        ),
      );
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 201) {
        return ApiResult(
          success: true,
          data: ChatMessage.fromJson(json['message'] as Map<String, dynamic>),
        );
      }
      return ApiResult(success: false, message: _extractError(json, 'Failed to send message'));
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server. Ensure backend is running.');
    }
  }

  static Future<ApiResult<bool>> reportTrip(String tripId, String reason) async {
    try {
      final res = await _authorizedSend(
        (h) => http.post(
          Uri.parse('${AppConfig.apiBaseUrl}/api/v1/stranger-trips/$tripId/report'),
          headers: h,
          body: jsonEncode({'reason': reason.trim()}),
        ),
      );
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 201) {
        return const ApiResult(success: true, data: true, message: 'Report submitted');
      }
      return ApiResult(success: false, message: _extractError(json, 'Failed to submit report'));
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server. Ensure backend is running.');
    }
  }
}

