import 'dart:convert';
import 'package:http/http.dart' as http;
import '../../../core/constants/app_config.dart';
import '../../auth/services/auth_api_service.dart';
import '../../convoy/services/group_trip_api_service.dart';

class NotificationItem {
  final String id;
  final String category;
  final String title;
  final String body;
  final Map<String, dynamic> data;
  final DateTime? readAt;
  final DateTime createdAt;

  const NotificationItem({
    required this.id,
    required this.category,
    required this.title,
    required this.body,
    required this.data,
    this.readAt,
    required this.createdAt,
  });

  bool get isUnread => readAt == null;

  factory NotificationItem.fromJson(Map<String, dynamic> json) {
    return NotificationItem(
      id: json['id'] as String,
      category: json['category'] as String? ?? 'SYSTEM',
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      data: (json['data'] as Map<String, dynamic>?) ?? const {},
      readAt: json['readAt'] != null ? DateTime.tryParse(json['readAt'].toString()) : null,
      createdAt: json['createdAt'] != null
          ? DateTime.parse(json['createdAt'].toString())
          : DateTime.now(),
    );
  }
}

class BackendPlaceCandidate {
  final String displayName;
  final String shortName;
  final double latitude;
  final double longitude;
  final String placeType;

  const BackendPlaceCandidate({
    required this.displayName,
    required this.shortName,
    required this.latitude,
    required this.longitude,
    required this.placeType,
  });

  factory BackendPlaceCandidate.fromJson(Map<String, dynamic> json) {
    return BackendPlaceCandidate(
      displayName: json['displayName'] as String? ?? '',
      shortName: json['shortName'] as String? ?? '',
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      placeType: json['placeType'] as String? ?? 'place',
    );
  }
}

class PlatformApiService {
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

  static Future<ApiResult<List<NotificationItem>>> listNotifications() async {
    try {
      final res = await _authorizedSend(
        (h) => http.get(Uri.parse('${AppConfig.apiBaseUrl}/api/v1/notifications'), headers: h),
      );
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200) {
        final items = (json['notifications'] as List<dynamic>)
            .map((e) => NotificationItem.fromJson(e as Map<String, dynamic>))
            .toList();
        return ApiResult(success: true, data: items);
      }
      return ApiResult(success: false, message: (json['error'] as String?) ?? 'Failed to load notifications');
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server.');
    }
  }

  static Future<bool> markNotificationRead(String id) async {
    try {
      final res = await _authorizedSend(
        (h) => http.patch(Uri.parse('${AppConfig.apiBaseUrl}/api/v1/notifications/$id/read'), headers: h),
      );
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<ApiResult<List<BackendPlaceCandidate>>> searchPlaces(
    String query, {
    double? lat,
    double? lng,
  }) async {
    try {
      final params = <String, String>{
        'q': query.trim(),
        if (lat != null) 'lat': lat.toString(),
        if (lng != null) 'lng': lng.toString(),
      };
      final uri = Uri.parse('${AppConfig.apiBaseUrl}/api/v1/places/search')
          .replace(queryParameters: params);
      final res = await _authorizedSend((h) => http.get(uri, headers: h));
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200) {
        final list = (json['results'] as List<dynamic>)
            .map((e) => BackendPlaceCandidate.fromJson(e as Map<String, dynamic>))
            .toList();
        return ApiResult(success: true, data: list);
      }
      return ApiResult(success: false, message: (json['error'] as String?) ?? 'Place search failed');
    } catch (_) {
      return const ApiResult(success: false, message: 'Place search unavailable');
    }
  }
}

