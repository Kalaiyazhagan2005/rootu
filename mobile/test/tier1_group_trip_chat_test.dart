import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rootu_mobile/features/chat/direct_chat_screen.dart';
import 'package:rootu_mobile/features/convoy/group_trip_detail_screen.dart';
import 'package:rootu_mobile/features/convoy/group_trips_hub_screen.dart';
import 'package:rootu_mobile/features/convoy/models/group_trip_models.dart';
import 'package:rootu_mobile/features/home/home_screen.dart';

void main() {
  group('Group Trip, Friends & Chat Models + Wireframe UI Tests', () {
    test('Parses GroupTrip, TripMember, PublicUser, and ChatMessage JSON cleanly', () {
      final user = PublicUser.fromJson({
        'id': 'u-1',
        'fullName': 'Arjun Menon',
        'username': 'arjun_rides',
        'relationshipStatus': 'FRIENDS',
      });
      expect(user.username, 'arjun_rides');
      expect(user.relationshipStatus, 'FRIENDS');

      final trip = GroupTrip.fromJson({
        'id': 't-1',
        'title': 'Coorg Ride',
        'joinCode': 'COORG99',
        'creatorId': 'u-1',
        'destinationName': 'Madikeri',
        'myRole': 'ADMIN',
        'memberCount': 3,
      });
      expect(trip.isAdmin, true);
      expect(trip.memberCount, 3);

      final member = TripMember.fromJson({
        'id': 'm-1',
        'userId': 'u-2',
        'fullName': 'Priya',
        'username': 'priya_t',
        'role': 'RIDER',
      });
      expect(member.isAdmin, false);

      final msg = ChatMessage.fromJson({
        'id': 'msg-1',
        'roomType': 'TRIP',
        'tripId': 't-1',
        'senderId': 'u-1',
        'senderName': 'Arjun Menon',
        'senderUsername': 'arjun_rides',
        'messageType': 'TEXT',
        'body': 'Ready to roll',
        'createdAt': '2026-12-14T10:00:00.000Z',
      });
      expect(msg.body, 'Ready to roll');
      expect(msg.senderUsername, 'arjun_rides');
    });

    testWidgets('HomeScreen exposes Group Trips & Convoy navigation card', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      expect(find.text('Group Trips & Convoy'), findsOneWidget);
      expect(find.text('Stranger Trip Discovery'), findsOneWidget);
    });

    testWidgets('GroupTripsHubScreen renders Group Trips and Friends & Chat tabs', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: GroupTripsHubScreen()));
      expect(find.text('Group Trips & Friends'), findsOneWidget);
      expect(find.text('Group Trips'), findsOneWidget);
      expect(find.text('Friends & Chat'), findsOneWidget);
    });

    testWidgets('DirectChatScreen renders message input and Send action', (tester) async {
      const friend = PublicUser(id: 'u-2', fullName: 'Priya', username: 'priya_t');
      await tester.pumpWidget(
        const MaterialApp(
          home: DirectChatScreen(friend: friend, currentUserId: 'u-1'),
        ),
      );
      expect(find.text('Priya (@priya_t)'), findsOneWidget);
      expect(find.text('Send'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('GroupTripDetailScreen renders chat and Members & Admins tabs', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: GroupTripDetailScreen(tripId: 't-1', currentUserId: 'u-1'),
        ),
      );
      expect(find.text('Group Chat'), findsOneWidget);
      expect(find.text('Members & Admins'), findsOneWidget);
    });
  });
}

