import {
  ChatMessageRecord,
  db,
  StrangerTripReportRecord,
  StrangerTripRequestRecord,
  StrangerTripRequestWithUserRecord,
  StrangerTripStatus,
  StrangerTripVehicleType,
  StrangerTripWithHostRecord,
} from '../database/db';
import { realtimeBridge } from './realtime_bridge';

export class StrangerTripError extends Error {
  public readonly statusCode: number;

  constructor(message: string, statusCode: number = 400) {
    super(message);
    this.statusCode = statusCode;
    this.name = 'StrangerTripError';
  }
}

export interface CreateStrangerTripInput {
  title: string;
  meetName: string;
  meetLat: number;
  meetLng: number;
  destName: string;
  destLat: number;
  destLng: number;
  departureAt: string;
  maxSeats: number;
  vehicleType: StrangerTripVehicleType;
  notes?: string;
}

export class StrangerTripsService {
  private serializeTrip(trip: StrangerTripWithHostRecord, viewerId: string) {
    return {
      id: trip.id,
      hostId: trip.hostId,
      hostName: trip.hostName,
      hostUsername: trip.hostUsername,
      title: trip.title,
      meetName: trip.meetName,
      meetLat: trip.meetLat,
      meetLng: trip.meetLng,
      destName: trip.destName,
      destLat: trip.destLat,
      destLng: trip.destLng,
      departureAt: trip.departureAt.toISOString(),
      maxSeats: trip.maxSeats,
      acceptedCount: trip.acceptedCount,
      vehicleType: trip.vehicleType,
      notes: trip.notes,
      status: trip.status,
      myRequestStatus: trip.myRequestStatus,
      isHost: trip.hostId === viewerId,
      distanceKm: trip.distanceKm,
      createdAt: trip.createdAt.toISOString(),
    };
  }

  public async createTrip(hostId: string, input: CreateStrangerTripInput) {
    const departureDate = new Date(input.departureAt);
    if (Number.isNaN(departureDate.getTime())) {
      throw new StrangerTripError('Invalid departure date and time', 400);
    }

    // Allow a small 15-minute grace window for clock skew
    if (departureDate.getTime() < Date.now() - 15 * 60 * 1000) {
      throw new StrangerTripError('Departure date and time must be in the future', 400);
    }

    const trip = await db.createStrangerTrip({
      hostId,
      title: input.title,
      meetName: input.meetName,
      meetLat: input.meetLat,
      meetLng: input.meetLng,
      destName: input.destName,
      destLat: input.destLat,
      destLng: input.destLng,
      departureAt: departureDate,
      maxSeats: input.maxSeats,
      vehicleType: input.vehicleType,
      notes: input.notes ?? null,
    });

    return this.serializeTrip(trip, hostId);
  }

  public async listNearby(
    viewerId: string,
    lat: number,
    lng: number,
    radiusKm: number = 50,
    datePrefix?: string
  ) {
    const trips = await db.listNearbyStrangerTrips(viewerId, lat, lng, radiusKm, datePrefix);
    return trips.map((t) => this.serializeTrip(t, viewerId));
  }

  public async listMine(userId: string) {
    const trips = await db.listMyStrangerTrips(userId);
    return trips.map((t) => this.serializeTrip(t, userId));
  }

  public async getTripDetails(strangerTripId: string, viewerId: string) {
    const trip = await db.findStrangerTripById(strangerTripId, viewerId);
    if (!trip) {
      throw new StrangerTripError('Stranger trip not found', 404);
    }

    if (trip.myRequestStatus === 'BLOCKED') {
      throw new StrangerTripError('You do not have permission to view this trip', 403);
    }

    let requests: StrangerTripRequestWithUserRecord[] | undefined;
    if (trip.hostId === viewerId) {
      requests = await db.listStrangerTripRequests(strangerTripId);
    }

    return {
      trip: this.serializeTrip(trip, viewerId),
      requests,
    };
  }

  public async requestToJoin(
    strangerTripId: string,
    requesterId: string,
    note?: string
  ): Promise<{ request: StrangerTripRequestRecord; alreadyAccepted: boolean }> {
    const trip = await db.findStrangerTripById(strangerTripId, requesterId);
    if (!trip) {
      throw new StrangerTripError('Stranger trip not found', 404);
    }

    if (trip.hostId === requesterId) {
      throw new StrangerTripError('Host cannot send a join request to their own trip', 400);
    }

    const existing = await db.getStrangerTripRequest(strangerTripId, requesterId);
    if (existing?.status === 'BLOCKED') {
      throw new StrangerTripError('You are blocked from requesting this trip', 403);
    }
    if (existing?.status === 'ACCEPTED') {
      return { request: existing, alreadyAccepted: true };
    }

    if (trip.status !== 'OPEN') {
      throw new StrangerTripError(`Cannot join trip with status ${trip.status}`, 400);
    }

    if (trip.acceptedCount >= trip.maxSeats) {
      throw new StrangerTripError('Trip has reached maximum capacity', 400);
    }

    const request = await db.upsertStrangerTripRequest(strangerTripId, requesterId, note);
    return { request, alreadyAccepted: false };
  }

  public async listRequests(strangerTripId: string, hostId: string) {
    const trip = await db.findStrangerTripById(strangerTripId, hostId);
    if (!trip) {
      throw new StrangerTripError('Stranger trip not found', 404);
    }

    if (trip.hostId !== hostId) {
      throw new StrangerTripError('Only the trip host can review join requests', 403);
    }

    return db.listStrangerTripRequests(strangerTripId);
  }

  public async respondToRequest(
    strangerTripId: string,
    requesterId: string,
    hostId: string,
    action: 'ACCEPT' | 'DECLINE' | 'BLOCK'
  ) {
    const trip = await db.findStrangerTripById(strangerTripId, hostId);
    if (!trip) {
      throw new StrangerTripError('Stranger trip not found', 404);
    }

    if (trip.hostId !== hostId) {
      throw new StrangerTripError('Only the trip host can respond to join requests', 403);
    }

    const existing = await db.getStrangerTripRequest(strangerTripId, requesterId);
    if (!existing) {
      throw new StrangerTripError('Join request not found', 404);
    }

    if (action === 'ACCEPT') {
      if (existing.status === 'BLOCKED') {
        throw new StrangerTripError('Cannot accept a blocked user', 400);
      }
      if (existing.status !== 'ACCEPTED' && trip.acceptedCount >= trip.maxSeats) {
        throw new StrangerTripError('Trip has reached maximum seat capacity', 400);
      }
      const updated = await db.updateStrangerTripRequestStatus(strangerTripId, requesterId, 'ACCEPTED');
      if (existing.status !== 'ACCEPTED' && trip.acceptedCount + 1 >= trip.maxSeats && trip.status === 'OPEN') {
        await db.updateStrangerTripStatus(strangerTripId, 'FULL');
      }
      return updated;
    }

    const targetStatus = action === 'BLOCK' ? 'BLOCKED' : 'DECLINED';
    const updated = await db.updateStrangerTripRequestStatus(strangerTripId, requesterId, targetStatus);

    if (existing.status === 'ACCEPTED') {
      await realtimeBridge.publishStrangerTripUserRemoved(strangerTripId, requesterId);
      if (trip.status === 'FULL' && trip.acceptedCount - 1 < trip.maxSeats) {
        await db.updateStrangerTripStatus(strangerTripId, 'OPEN');
      }
    }

    return updated;
  }

  public async updateStatus(strangerTripId: string, hostId: string, status: StrangerTripStatus) {
    const trip = await db.findStrangerTripById(strangerTripId, hostId);
    if (!trip) {
      throw new StrangerTripError('Stranger trip not found', 404);
    }

    if (trip.hostId !== hostId) {
      throw new StrangerTripError('Only the trip host can update trip status', 403);
    }

    await db.updateStrangerTripStatus(strangerTripId, status);
    const updated = await db.findStrangerTripById(strangerTripId, hostId);
    return this.serializeTrip(updated!, hostId);
  }

  public async getMessages(
    strangerTripId: string,
    userId: string,
    limit: number = 50
  ): Promise<ChatMessageRecord[]> {
    const trip = await db.findStrangerTripById(strangerTripId, userId);
    if (!trip) {
      throw new StrangerTripError('Stranger trip not found', 404);
    }

    const allowed = await db.isStrangerTripParticipant(strangerTripId, userId);
    if (!allowed) {
      throw new StrangerTripError(
        'Double Opt-In required: only the host and accepted riders can access this Stranger Trip chat',
        403
      );
    }

    return db.getStrangerTripMessages(strangerTripId, limit);
  }

  public async saveChatMessage(
    strangerTripId: string,
    userId: string,
    body: string
  ): Promise<ChatMessageRecord> {
    const trip = await db.findStrangerTripById(strangerTripId, userId);
    if (!trip) {
      throw new StrangerTripError('Stranger trip not found', 404);
    }

    const allowed = await db.isStrangerTripParticipant(strangerTripId, userId);
    if (!allowed) {
      throw new StrangerTripError(
        'Double Opt-In required: only the host and accepted riders can send messages in this Stranger Trip',
        403
      );
    }

    return db.createChatMessage({
      roomType: 'STRANGER_TRIP',
      strangerTripId,
      senderId: userId,
      messageType: 'TEXT',
      body,
    });
  }

  public async sendMessage(
    strangerTripId: string,
    userId: string,
    body: string
  ): Promise<ChatMessageRecord> {
    const msg = await this.saveChatMessage(strangerTripId, userId, body);
    await realtimeBridge.publishStrangerTripChat(strangerTripId, msg);
    return msg;
  }

  public async reportTrip(
    strangerTripId: string,
    reporterId: string,
    reason: string
  ): Promise<StrangerTripReportRecord> {
    const trip = await db.findStrangerTripById(strangerTripId, reporterId);
    if (!trip) {
      throw new StrangerTripError('Stranger trip not found', 404);
    }

    return db.createStrangerTripReport(strangerTripId, reporterId, reason);
  }
}

export const strangerTripsService = new StrangerTripsService();
