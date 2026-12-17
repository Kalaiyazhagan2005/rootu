import { z } from 'zod';

export const CreateStrangerTripSchema = z.object({
  title: z.string().trim().min(2, 'Title must be at least 2 characters').max(100, 'Title must be at most 100 characters'),
  meetName: z.string().trim().min(2, 'Meet point name is required').max(150),
  meetLat: z.number().finite().min(-90).max(90),
  meetLng: z.number().finite().min(-180).max(180),
  destName: z.string().trim().min(2, 'Travel destination name is required').max(150),
  destLat: z.number().finite().min(-90).max(90),
  destLng: z.number().finite().min(-180).max(180),
  departureAt: z.string().datetime({ offset: true, message: 'departureAt must be a valid ISO-8601 timestamp with timezone' }).or(
    z.string().refine((v) => !Number.isNaN(Date.parse(v)), 'departureAt must be a valid date/time')
  ),
  maxSeats: z.number().int().min(1).max(20).default(3),
  vehicleType: z.enum(['BIKE', 'CAR', 'OTHER']).default('BIKE'),
  notes: z.string().trim().max(400).optional(),
});

export const NearbyStrangerTripsQuerySchema = z.object({
  lat: z.coerce.number().finite().min(-90).max(90),
  lng: z.coerce.number().finite().min(-180).max(180),
  radiusKm: z.coerce.number().finite().min(1).max(250).default(50),
  date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/, 'date must be YYYY-MM-DD').optional(),
});

export const JoinStrangerTripSchema = z.object({
  note: z.string().trim().max(250).optional(),
});

export const RespondStrangerRequestSchema = z.object({
  action: z.enum(['ACCEPT', 'DECLINE', 'BLOCK']),
});

export const UpdateStrangerTripStatusSchema = z.object({
  status: z.enum(['OPEN', 'FULL', 'STARTED', 'COMPLETED', 'CANCELLED']),
});

export const StrangerTripChatSendSchema = z.object({
  body: z.string().trim().min(1, 'Message cannot be empty').max(2000, 'Message cannot exceed 2000 characters'),
});

export const ReportStrangerTripSchema = z.object({
  reason: z.string().trim().min(4, 'Please describe the reason').max(400),
});

