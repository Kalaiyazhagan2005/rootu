class PublicUser {
  final String id;
  final String fullName;
  final String? username;
  final String relationshipStatus;

  const PublicUser({
    required this.id,
    required this.fullName,
    this.username,
    this.relationshipStatus = 'NONE',
  });

  factory PublicUser.fromJson(Map<String, dynamic> json) {
    return PublicUser(
      id: json['id'] as String,
      fullName: json['fullName'] as String? ?? 'Unknown',
      username: json['username'] as String?,
      relationshipStatus: json['relationshipStatus'] as String? ?? 'NONE',
    );
  }
}

class FriendConnection {
  final String friendshipId;
  final String status;
  final String direction;
  final PublicUser user;

  const FriendConnection({
    required this.friendshipId,
    required this.status,
    required this.direction,
    required this.user,
  });

  factory FriendConnection.fromJson(Map<String, dynamic> json) {
    return FriendConnection(
      friendshipId: json['friendshipId'] as String,
      status: json['status'] as String,
      direction: json['direction'] as String,
      user: PublicUser.fromJson(json['user'] as Map<String, dynamic>),
    );
  }
}

class GroupTrip {
  final String id;
  final String title;
  final String joinCode;
  final String creatorId;
  final String? destinationName;
  final String? description;
  final DateTime? inviteExpiresAt;
  final String myRole;
  final int memberCount;

  const GroupTrip({
    required this.id,
    required this.title,
    required this.joinCode,
    required this.creatorId,
    this.destinationName,
    this.description,
    this.inviteExpiresAt,
    required this.myRole,
    required this.memberCount,
  });

  bool get isAdmin => myRole == 'ADMIN' || myRole == 'CREATOR';

  factory GroupTrip.fromJson(Map<String, dynamic> json) {
    return GroupTrip(
      id: json['id'] as String,
      title: json['title'] as String,
      joinCode: json['joinCode'] as String,
      creatorId: json['creatorId'] as String,
      destinationName: json['destinationName'] as String?,
      description: json['description'] as String?,
      inviteExpiresAt: json['inviteExpiresAt'] != null
          ? DateTime.tryParse(json['inviteExpiresAt'].toString())
          : null,
      myRole: json['myRole'] as String? ?? 'RIDER',
      memberCount: (json['memberCount'] as num?)?.toInt() ?? 1,
    );
  }
}

class TripMember {
  final String id;
  final String userId;
  final String fullName;
  final String? username;
  final String role;
  final DateTime? joinedAt;

  const TripMember({
    required this.id,
    required this.userId,
    required this.fullName,
    this.username,
    required this.role,
    this.joinedAt,
  });

  bool get isAdmin => role == 'ADMIN' || role == 'CREATOR';

  factory TripMember.fromJson(Map<String, dynamic> json) {
    return TripMember(
      id: json['id'] as String,
      userId: json['userId'] as String,
      fullName: json['fullName'] as String? ?? 'Unknown',
      username: json['username'] as String?,
      role: json['role'] as String? ?? 'RIDER',
      joinedAt: json['joinedAt'] != null
          ? DateTime.tryParse(json['joinedAt'].toString())
          : null,
    );
  }
}

class TripInvite {
  final String tripId;
  final String title;
  final String joinCode;
  final String deepLink;
  final String shareUrl;
  final String shareMessage;
  final DateTime? expiresAt;

  const TripInvite({
    required this.tripId,
    required this.title,
    required this.joinCode,
    required this.deepLink,
    required this.shareUrl,
    required this.shareMessage,
    this.expiresAt,
  });

  factory TripInvite.fromJson(Map<String, dynamic> json) {
    return TripInvite(
      tripId: json['tripId'] as String,
      title: json['title'] as String,
      joinCode: json['joinCode'] as String,
      deepLink: json['deepLink'] as String,
      shareUrl: json['shareUrl'] as String,
      shareMessage: json['shareMessage'] as String,
      expiresAt: json['expiresAt'] != null
          ? DateTime.tryParse(json['expiresAt'].toString())
          : null,
    );
  }
}

class ChatMessage {
  final String id;
  final String roomType;
  final String? tripId;
  final String senderId;
  final String senderName;
  final String? senderUsername;
  final String messageType;
  final String body;
  final DateTime createdAt;

  const ChatMessage({
    required this.id,
    required this.roomType,
    this.tripId,
    required this.senderId,
    required this.senderName,
    this.senderUsername,
    required this.messageType,
    required this.body,
    required this.createdAt,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      id: json['id'] as String,
      roomType: json['roomType'] as String? ?? 'TRIP',
      tripId: json['tripId'] as String?,
      senderId: json['senderId'] as String,
      senderName: json['senderName'] as String? ?? 'Rider',
      senderUsername: json['senderUsername'] as String?,
      messageType: json['messageType'] as String? ?? 'TEXT',
      body: json['body'] as String? ?? '',
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ?? DateTime.now(),
    );
  }
}

