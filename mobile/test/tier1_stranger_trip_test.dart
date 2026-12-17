import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:rootu_mobile/features/home/home_screen.dart';
import 'package:rootu_mobile/features/stranger_trip/create_stranger_trip_screen.dart';
import 'package:rootu_mobile/features/stranger_trip/models/stranger_trip_models.dart';
import 'package:rootu_mobile/features/stranger_trip/stranger_trip_detail_screen.dart';
import 'package:rootu_mobile/features/stranger_trip/stranger_trips_screen.dart';

void main() {
  group('Stranger Trip Discovery Models & Widget UI Tests', () {
    final sampleTrip = StrangerTrip.fromJson({
      'id': 'st-100',
      'hostId': 'u-host',
      'hostName': 'Karthik',
      'hostUsername': 'karthik_rides',
      'title': 'ECR Sunrise Ride',
      'meetName': 'Thiruvanmiyur Signal',
      'meetLat': 12.9830,
      'meetLng': 80.2594,
      'destName': 'Mahabalipuram',
      'destLat': 12.6208,
      'destLng': 80.1945,
      'departureAt': '2026-12-20T06:30:00.000Z',
      'maxSeats': 3,
      'acceptedCount': 1,
      'vehicleType': 'BIKE',
      'notes': 'Full gear required',
      'status': 'OPEN',
      'myRequestStatus': null,
      'isHost': false,
      'distanceKm': 3.4,
      'createdAt': '2026-12-17T10:00:00.000Z',
    });

    test('Parses StrangerTrip and StrangerTripRequestItem JSON accurately', () {
      expect(sampleTrip.title, 'ECR Sunrise Ride');
      expect(sampleTrip.meetName, 'Thiruvanmiyur Signal');
      expect(sampleTrip.destName, 'Mahabalipuram');
      expect(sampleTrip.hostUsername, 'karthik_rides');
      expect(sampleTrip.distanceKm, 3.4);
      expect(sampleTrip.canAccessChat, false);

      final reqItem = StrangerTripRequestItem.fromJson({
        'id': 'req-1',
        'strangerTripId': 'st-100',
        'requesterId': 'u-2',
        'requesterName': 'Ananya',
        'requesterUsername': 'ananya_r',
        'note': 'Joining with Himalayan 450',
        'status': 'ACCEPTED',
        'createdAt': '2026-12-17T11:00:00.000Z',
      });
      expect(reqItem.status, 'ACCEPTED');
      expect(reqItem.requesterUsername, 'ananya_r');
    });

    testWidgets('StrangerTripsScreen renders Map + Meet Point Time Pin + Nearby Trip Card below map',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: StrangerTripsScreen(
            initialLocation: const LatLng(13.0012, 80.2565),
            initialTrips: [sampleTrip],
            loadMapTiles: false,
            skipInitialFetch: true,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Stranger Trip Discovery'), findsOneWidget);
      expect(find.text('+ Post Trip'), findsOneWidget);
      expect(find.textContaining('Thiruvanmiyur Signal'), findsWidgets);
      expect(find.text('Travel To: Mahabalipuram'), findsOneWidget);
      expect(find.textContaining('Karthik (@karthik_rides)'), findsOneWidget);
      expect(find.textContaining('3.4 km away'), findsOneWidget);
    });

    testWidgets('CreateStrangerTripScreen validates Meet Point and Travel Point before submit',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: CreateStrangerTripScreen(
            initialCenter: LatLng(13.0827, 80.2707),
            loadMapTiles: false,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('Post Stranger Trip'), findsOneWidget);
      expect(find.text('1. Meet Point (Start Location)'), findsOneWidget);
      expect(find.text('2. Travel Point (Destination)'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('stranger_trip_title_input')),
        'Pondy Morning Ride',
      );
      final submitBtn = find.byKey(const Key('submit_stranger_trip_btn'));
      await tester.ensureVisible(submitBtn);
      await tester.tap(submitBtn);
      await tester.pump();

      expect(
        find.text('Please search or tap the map to set the Meet Point.'),
        findsOneWidget,
      );
    });

    testWidgets('StrangerTripDetailScreen shows Double Opt-In request when unaccepted and hides chat',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: StrangerTripDetailScreen(
            tripId: sampleTrip.id,
            initialTrip: sampleTrip,
            loadMapTiles: false,
            enableLiveSocket: false,
          ),
        ),
      );
      await tester.pump();

      expect(find.text('1. Meet Point: Thiruvanmiyur Signal'), findsOneWidget);
      expect(find.text('2. Travel Point: Mahabalipuram'), findsOneWidget);
      expect(find.byKey(const Key('request_join_stranger_trip_btn')), findsOneWidget);
      expect(find.byKey(const Key('stranger_chat_input')), findsNothing);
    });

    testWidgets('HomeScreen navigates to Stranger Trip Discovery card', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
      expect(find.text('Stranger Trip Discovery'), findsOneWidget);
      expect(find.text('Double Opt-In'), findsOneWidget);
    });
  });
}

