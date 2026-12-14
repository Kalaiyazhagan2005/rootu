import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../../../core/constants/app_config.dart';
import '../../auth/services/auth_api_service.dart';
import '../models/group_trip_models.dart';

class ApiResult<T> {
  final bool success;
  final T? data;
  final String message;

  const ApiResult({
    required this.success,
    this.data,
    this.message = '',
  });
}

class GroupTripApiService {
  static const Duration _timeout = Duration(seconds: 10);

  static Map<String, String> _headers() {
    final token = AuthApiService.accessToken ?? '';
    return {
      'Content-Type': 'application/json',
      if (token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  static String _extractError(Map<String, dynamic> json, String fallback) {
    if (json['details'] is List && (json['details'] as List).isNotEmpty) {
      return (json['details'] as List).join(', ');
    }
    return (json['error'] as String?) ?? fallback;
  }

  // --- Friends & Username ---

  static Future<ApiResult<PublicUser>> setUsername(String username) async {
    try {
      final res = await http
          .put(
            Uri.parse('${AppConfig.apiBaseUrl}/api/v1/friends/username'),
            headers: _headers(),
            body: jsonEncode({'username': username}),
          )
          .timeout(_timeout);
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200) {
        return ApiResult(
          success: true,
          data: PublicUser.fromJson(json['user'] as Map<String, dynamic>),
          message: 'Username updated',
        );
      }
      return ApiResult(success: false, message: _extractError(json, 'Failed to update username'));
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server. Ensure backend is running.');
    }
  }

  static Future<ApiResult<List<PublicUser>>> searchUsers(String query) async {
    try {
      final uri = Uri.parse('${AppConfig.apiBaseUrl}/api/v1/friends/search')
          .replace(queryParameters: {'q': query});
      final res = await http.get(uri, headers: _headers()).timeout(_timeout);
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200) {
        final list = (json['users'] as List<dynamic>)
            .map((e) => PublicUser.fromJson(e as Map<String, dynamic>))
            .toList();
        return ApiResult(success: true, data: list);
      }
      return ApiResult(success: false, message: _extractError(json, 'Search failed'));
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server. Ensure backend is running.');
    }
  }

  static Future<ApiResult<Map<String, List<FriendConnection>>>> listFriends() async {
    try {
      final res = await http
          .get(Uri.parse('${AppConfig.apiBaseUrl}/api/v1/friends'), headers: _headers())
          .timeout(_timeout);
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200) {
        List<FriendConnection> parseList(String key) {
          return ((json[key] as List<dynamic>?) ?? [])
              .map((e) => FriendConnection.fromJson(e as Map<String, dynamic>))
              .toList();
        }

        return ApiResult(
          success: true,
          data: {
            'friends': parseList('friends'),
            'incomingRequests': parseList('incomingRequests'),
            'outgoingRequests': parseList('outgoingRequests'),
          },
        );
      }
      return ApiResult(success: false, message: _extractError(json, 'Failed to load friends'));
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server. Ensure backend is running.');
    }
  }

  static Future<ApiResult<bool>> sendFriendRequest({String? targetUserId, String? username}) async {
    try {
      final res = await http
          .post(
            Uri.parse('${AppConfig.apiBaseUrl}/api/v1/friends/request'),
            headers: _headers(),
            body: jsonEncode({
              if (targetUserId != null) 'targetUserId': targetUserId,
              if (username != null) 'username': username,
            }),
          )
          .timeout(_timeout);
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 201 || res.statusCode == 200) {
        return const ApiResult(success: true, data: true, message: 'Friend request sent');
      }
      return ApiResult(success: false, message: _extractError(json, 'Failed to send request'));
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server. Ensure backend is running.');
    }
  }

  static Future<ApiResult<bool>> respondFriendRequest(String requesterId, String action) async {
    try {
      final res = await http
          .post(
            Uri.parse('${AppConfig.apiBaseUrl}/api/v1/friends/respond'),
            headers: _headers(),
            body: jsonEncode({'requesterId': requesterId, 'action': action}),
          )
          .timeout(_timeout);
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200) {
        return const ApiResult(success: true, data: true);
      }
      return ApiResult(success: false, message: _extractError(json, 'Action failed'));
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server. Ensure backend is running.');
    }
  }

  static Future<ApiResult<bool>> removeFriend(String peerId) async {
    try {
      final res = await http
          .delete(Uri.parse('${AppConfig.apiBaseUrl}/api/v1/friends/$peerId'), headers: _headers())
          .timeout(_timeout);
      if (res.statusCode == 200) {
        return const ApiResult(success: true, data: true);
      }
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      return ApiResult(success: false, message: _extractError(json, 'Failed to remove friend'));
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server. Ensure backend is running.');
    }
  }

  // --- Group Trips ---

  static Future<ApiResult<List<GroupTrip>>> listMyTrips() async {
    try {
      final res = await http
          .get(Uri.parse('${AppConfig.apiBaseUrl}/api/v1/trips'), headers: _headers())
          .timeout(_timeout);
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200) {
        final trips = (json['trips'] as List<dynamic>)
            .map((e) => GroupTrip.fromJson(e as Map<String, dynamic>))
            .toList();
        return ApiResult(success: true, data: trips);
      }
      return ApiResult(success: false, message: _extractError(json, 'Failed to load trips'));
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server. Ensure backend is running.');
    }
  }

  static Future<ApiResult<GroupTrip>> createTrip({
    required String title,
    String? destinationName,
    String? description,
    List<String>? friendIds,
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse('${AppConfig.apiBaseUrl}/api/v1/trips'),
            headers: _headers(),
            body: jsonEncode({
              'title': title,
              if (destinationName != null && destinationName.isNotEmpty) 'destinationName': destinationName,
              if (description != null && description.isNotEmpty) 'description': description,
              if (friendIds != null && friendIds.isNotEmpty) 'friendIds': friendIds,
            }),
          )
          .timeout(_timeout);
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 201) {
        final tripMap = Map<String, dynamic>.from(json['trip'] as Map<String, dynamic>);
        tripMap['myRole'] = 'ADMIN';
        tripMap['memberCount'] = ((json['members'] as List<dynamic>?) ?? []).length;
        return ApiResult(success: true, data: GroupTrip.fromJson(tripMap));
      }
      return ApiResult(success: false, message: _extractError(json, 'Failed to create group trip'));
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server. Ensure backend is running.');
    }
  }

  static Future<ApiResult<GroupTrip>> joinTripByCode(String code) async {
    try {
      final res = await http
          .post(
            Uri.parse('${AppConfig.apiBaseUrl}/api/v1/trips/join'),
            headers: _headers(),
            body: jsonEncode({'code': code}),
          )
          .timeout(_timeout);
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200) {
        final tripMap = Map<String, dynamic>.from(json['trip'] as Map<String, dynamic>);
        tripMap['myRole'] = 'RIDER';
        tripMap['memberCount'] = ((json['members'] as List<dynamic>?) ?? []).length;
        return ApiResult(success: true, data: GroupTrip.fromJson(tripMap));
      }
      return ApiResult(success: false, message: _extractError(json, 'Invalid or expired invite code'));
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server. Ensure backend is running.');
    }
  }

  static Future<ApiResult<Map<String, dynamic>>> getTripDetail(String tripId) async {
    try {
      final res = await http
          .get(Uri.parse('${AppConfig.apiBaseUrl}/api/v1/trips/$tripId'), headers: _headers())
          .timeout(_timeout);
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200) {
        final tripMap = Map<String, dynamic>.from(json['trip'] as Map<String, dynamic>);
        tripMap['myRole'] = json['myRole'];
        final members = (json['members'] as List<dynamic>)
            .map((e) => TripMember.fromJson(e as Map<String, dynamic>))
            .toList();
        tripMap['memberCount'] = members.length;
        final invite = TripInvite.fromJson(json['invite'] as Map<String, dynamic>);
        return ApiResult(
          success: true,
          data: {
            'trip': GroupTrip.fromJson(tripMap),
            'members': members,
            'invite': invite,
          },
        );
      }
      return ApiResult(success: false, message: _extractError(json, 'Failed to load trip details'));
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server. Ensure backend is running.');
    }
  }

  static Future<ApiResult<List<TripMember>>> addFriendToTrip(String tripId, String friendId) async {
    try {
      final res = await http
          .post(
            Uri.parse('${AppConfig.apiBaseUrl}/api/v1/trips/$tripId/members'),
            headers: _headers(),
            body: jsonEncode({'userId': friendId}),
          )
          .timeout(_timeout);
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 201 || res.statusCode == 200) {
        final members = (json['members'] as List<dynamic>)
            .map((e) => TripMember.fromJson(e as Map<String, dynamic>))
            .toList();
        return ApiResult(success: true, data: members);
      }
      return ApiResult(success: false, message: _extractError(json, 'Failed to add friend'));
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server. Ensure backend is running.');
    }
  }

  static Future<ApiResult<List<TripMember>>> updateMemberRole(
    String tripId,
    String userId,
    String role,
  ) async {
    try {
      final res = await http
          .patch(
            Uri.parse('${AppConfig.apiBaseUrl}/api/v1/trips/$tripId/members/$userId/role'),
            headers: _headers(),
            body: jsonEncode({'role': role}),
          )
          .timeout(_timeout);
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200) {
        final members = (json['members'] as List<dynamic>)
            .map((e) => TripMember.fromJson(e as Map<String, dynamic>))
            .toList();
        return ApiResult(success: true, data: members);
      }
      return ApiResult(success: false, message: _extractError(json, 'Failed to update role'));
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server. Ensure backend is running.');
    }
  }

  static Future<ApiResult<List<TripMember>>> removeMember(String tripId, String userId) async {
    try {
      final res = await http
          .delete(
            Uri.parse('${AppConfig.apiBaseUrl}/api/v1/trips/$tripId/members/$userId'),
            headers: _headers(),
          )
          .timeout(_timeout);
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200) {
        final members = ((json['members'] as List<dynamic>?) ?? [])
            .map((e) => TripMember.fromJson(e as Map<String, dynamic>))
            .toList();
        return ApiResult(success: true, data: members);
      }
      return ApiResult(success: false, message: _extractError(json, 'Failed to remove member'));
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server. Ensure backend is running.');
    }
  }

  static Future<ApiResult<TripInvite>> regenerateInvite(String tripId) async {
    try {
      final res = await http
          .post(
            Uri.parse('${AppConfig.apiBaseUrl}/api/v1/trips/$tripId/invite/regenerate'),
            headers: _headers(),
          )
          .timeout(_timeout);
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200) {
        return ApiResult(success: true, data: TripInvite.fromJson(json['invite'] as Map<String, dynamic>));
      }
      return ApiResult(success: false, message: _extractError(json, 'Failed to regenerate invite'));
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server. Ensure backend is running.');
    }
  }

  // --- Chat Messages ---

  static Future<ApiResult<List<ChatMessage>>> getTripMessages(String tripId) async {
    try {
      final res = await http
          .get(
            Uri.parse('${AppConfig.apiBaseUrl}/api/v1/chat/trips/$tripId/messages'),
            headers: _headers(),
          )
          .timeout(_timeout);
      final json = jsonDecode(res.body) as Map<String, dynamic>;
      if (res.statusCode == 200) {
        final list = (json['messages'] as List<dynamic>)
            .map((e) => ChatMessage.fromJson(e as Map<String, dynamic>))
            .toList();
        return ApiResult(success: true, data: list);
      }
      return ApiResult(success: false, message: _extractError(json, 'Failed to load chat'));
    } catch (_) {
      return const ApiResult(success: false, message: 'Cannot reach server. Ensure backend is running.');
    }
  }

  static Future<ApiResult<ChatMessage>> sendTripMessage(String tripId, String body) async {
    try {
      final res = await http
          .post(
            Uri.parse('${AppConfig.apiBaseUrl}/api/v1/chat/trips/$tripId/messages'),
            headers: _headers(),
            body: jsonEncode({'body': body}),
          )
          .timeout(_timeout);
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

  static Future<ApiResult<List<ChatMessage>>> getDmMessages(String friendId) async {
    try {
      final res = await http
          .get(
            Uri.parse('${AppConfig.apiBaseUrl}/api/v1/chat/dm/$friendId/messages'),
            headers: _headers(),
          )
          .timeout(_timeout);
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

  static Future<ApiResult<ChatMessage>> sendDmMessage(String friendId, String body) async {
    try {
      final res = await http
          .post(
            Uri.parse('${AppConfig.apiBaseUrl}/api/v1/chat/dm/$friendId/messages'),
            headers: _headers(),
            body: jsonEncode({'body': body}),
          )
          .timeout(_timeout);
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
}

/// Optional real-time WebSocket stream client for instant chat delivery via Realtime Gateway.
class RealtimeChatSocket {
  WebSocket? _socket;
  final _messageController = StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get events => _messageController.stream;

  Future<void> connect({String? tripId}) async {
    final token = AuthApiService.accessToken;
    if (token == null || token.isEmpty) return;

    try {
      final uri = Uri.parse(AppConfig.wsBaseUrl).replace(queryParameters: {'token': token});
      _socket = await WebSocket.connect(uri.toString()).timeout(const Duration(seconds: 4));

      _socket!.listen(
        (raw) {
          try {
            final parsed = jsonDecode(raw.toString()) as Map<String, dynamic>;
            if (!_messageController.isClosed) {
              _messageController.add(parsed);
            }
          } catch (_) {}
        },
        onError: (_) {},
        onDone: () {},
      );

      if (tripId != null && _socket != null) {
        _socket!.add(jsonEncode({'type': 'trip:join', 'tripId': tripId}));
      }
    } catch (_) {
      // Gateway may not be running in some environments; REST fallback keeps chat functional.
    }
  }

  void dispose() {
    try {
      _socket?.close();
    } catch (_) {}
    _socket = null;
    if (!_messageController.isClosed) {
      _messageController.close();
    }
  }
}

