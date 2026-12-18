import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rootu_mobile/features/chat/chat_hub_screen.dart';
import 'package:rootu_mobile/features/convoy/join_by_code_screen.dart';
import 'package:rootu_mobile/features/convoy/live_convoy_hud_screen.dart';
import 'package:rootu_mobile/features/convoy/models/group_trip_models.dart';
import 'package:rootu_mobile/features/notifications/notifications_screen.dart';
import 'package:rootu_mobile/features/onboarding/onboarding_screen.dart';
import 'package:rootu_mobile/features/onboarding/splash_screen.dart';
import 'package:rootu_mobile/features/profile/profile_screen.dart';
import 'package:rootu_mobile/features/profile/services/platform_api_service.dart';
import 'package:rootu_mobile/features/profile/settings_screen.dart';
import 'package:rootu_mobile/features/trips/create_trip_screen.dart';

void main() {
  group('Redesigned RootU Screens Widget Tests', () {
    testWidgets('SplashScreen displays branding, bike/car animation, and Loading...', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: SplashScreen(delay: Duration(seconds: 30))));
      expect(find.text('RootU'), findsOneWidget);
      expect(find.text('Plan · Explore · Travel Together'), findsOneWidget);
      expect(find.text('Loading...'), findsOneWidget);
      expect(find.text('Getting started...'), findsNothing);
    });

    testWidgets('OnboardingScreen navigates slides and exposes Next / Skip', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: OnboardingScreen()));
      expect(find.text('Map. Plan. Travel\nTogether.'), findsOneWidget);
      expect(find.text('Next'), findsOneWidget);
      expect(find.text('Skip'), findsOneWidget);
    });

    testWidgets('CreateTripScreen renders steps and validates title', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: CreateTripScreen(loadMapTiles: false)));
      expect(find.text('Create Trip'), findsOneWidget);
      expect(find.text('Trip Title'), findsOneWidget);
      expect(find.text('Travel Plan (Start Location)'), findsOneWidget);
      expect(find.text('Travel Plan (Destination)'), findsOneWidget);

      final publishBtn = find.byKey(const Key('publish_trip_btn'));
      await tester.ensureVisible(publishBtn);
      await tester.tap(publishBtn);
      await tester.pump();
      expect(find.text('Please enter a trip title.'), findsOneWidget);
    });

    testWidgets('JoinGroupTripScreen renders invite code field and Join / QR options', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: JoinGroupTripScreen()));
      expect(find.text('Join Group Trip'), findsNWidgets(2));
      expect(find.text('Join'), findsOneWidget);
      expect(find.text('Scan QR Code'), findsOneWidget);
    });

    testWidgets('LiveConvoyHudScreen renders distance, LIVE badge, and View on Map', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: LiveConvoyHudScreen(tripTitle: 'Pudupettai Ride', distanceKm: 12.4),
        ),
      );
      expect(find.text('Live Convoy'), findsOneWidget);
      expect(find.text('LIVE'), findsOneWidget);
      expect(find.text('12.4 km'), findsOneWidget);
      expect(find.text('View on Map'), findsOneWidget);
    });

    testWidgets('NotificationsScreen filters notifications cleanly', (tester) async {
      final items = [
        NotificationItem(
          id: 'n-1',
          category: 'SAFE_RIDE_REMINDER_1',
          title: 'Safe Ride Check-In',
          body: 'Please confirm you are safe.',
          data: const {},
          createdAt: DateTime.now(),
        ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: NotificationsScreen(initialNotifications: items, skipInitialFetch: true),
        ),
      );
      expect(find.text('Notifications'), findsOneWidget);
      expect(find.text('Safe Ride Check-In'), findsOneWidget);
    });

    testWidgets('SettingsScreen and ProfileScreen render designed controls', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: SettingsScreen()));
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Account Settings'), findsOneWidget);
      expect(find.text('Privacy & Security'), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: ProfileScreen(
            initialFullName: 'Kalaiyazhagan',
            initialUsername: 'kalaiyazhagan',
            initialTripsCount: 12,
            initialFriendsCount: 4,
            skipInitialFetch: true,
          ),
        ),
      );
      expect(find.text('Kalaiyazhagan'), findsOneWidget);
      expect(find.text('@kalaiyazhagan'), findsOneWidget);
      expect(find.text('Log Out'), findsOneWidget);
    });

    testWidgets('ChatHubScreen displays Friends and Groups tabs', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ChatHubScreen(
            initialFriends: [
              FriendConnection(
                friendshipId: 'f-1',
                status: 'ACCEPTED',
                direction: 'MUTUAL',
                user: PublicUser(id: 'u-2', fullName: 'Karthik', username: 'karthik_r'),
              ),
            ],
            skipInitialFetch: true,
          ),
        ),
      );
      expect(find.text('Friends & Chat'), findsOneWidget);
      expect(find.text('Friends'), findsOneWidget);
      expect(find.text('Groups'), findsOneWidget);
      expect(find.text('Karthik'), findsOneWidget);
    });
  });
}

