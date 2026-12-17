import { z } from 'zod';

export const CreateSafetyContactSchema = z.object({
  name: z.string().trim().min(2, 'Contact name is required').max(100),
  phone: z.string().trim().min(7, 'Valid phone number is required').max(25),
  relationship: z.string().trim().min(2).max(60).default('Emergency Contact'),
  isPrimary: z.boolean().default(false),
});

export const StartSafeRideSchema = z.object({
  checkinIntervalMinutes: z.number().int().min(1).max(480).default(60),
  contactIds: z.array(z.string().uuid()).optional(),
  latitude: z.number().finite().min(-90).max(90).optional(),
  longitude: z.number().finite().min(-180).max(180).optional(),
  locationLabel: z.string().trim().max(180).optional(),
  note: z.string().trim().max(300).optional(),
});

export const SafeRideCheckinSchema = z.object({
  latitude: z.number().finite().min(-90).max(90).optional(),
  longitude: z.number().finite().min(-180).max(180).optional(),
  locationLabel: z.string().trim().max(180).optional(),
});

export const SafeRideSosSchema = z.object({
  latitude: z.number().finite().min(-90).max(90).optional(),
  longitude: z.number().finite().min(-180).max(180).optional(),
  locationLabel: z.string().trim().max(180).optional(),
  details: z.string().trim().max(300).optional(),
});

export const PlacesSearchQuerySchema = z.object({
  q: z.string().trim().min(2, 'Query must be at least 2 characters').max(120),
  lat: z.coerce.number().finite().min(-90).max(90).optional(),
  lng: z.coerce.number().finite().min(-180).max(180).optional(),
  limit: z.coerce.number().int().min(1).max(15).default(8),
});

export const ReverseGeocodeQuerySchema = z.object({
  lat: z.coerce.number().finite().min(-90).max(90),
  lng: z.coerce.number().finite().min(-180).max(180),
});

export const CreateGeofenceSchema = z.object({
  placeName: z.string().trim().min(2).max(255),
  latitude: z.number().finite().min(-90).max(90),
  longitude: z.number().finite().min(-180).max(180),
  radiusMeters: z.number().finite().min(50).max(50000).default(1000),
  alarmType: z.enum(['ARRIVAL', 'DEPARTURE']).default('ARRIVAL'),
});

export const UpdateGeofenceSchema = z.object({
  isActive: z.boolean().optional(),
  triggered: z.boolean().optional(),
});

export const CreatePhotoPinSchema = z.object({
  title: z.string().trim().min(2).max(100),
  caption: z.string().trim().max(400).optional(),
  category: z.enum(['SCENIC', 'TEA_BREAK', 'FUEL', 'HAZARD', 'MEETUP']).default('SCENIC'),
  latitude: z.number().finite().min(-90).max(90),
  longitude: z.number().finite().min(-180).max(180),
  imageUrl: z.string().trim().url('imageUrl must be a valid URL').max(1000).optional(),
  visibility: z.enum(['PUBLIC', 'FRIENDS', 'TRIP']).default('PUBLIC'),
  tripId: z.string().uuid().optional(),
});

export const NearbyPinsQuerySchema = z.object({
  lat: z.coerce.number().finite().min(-90).max(90),
  lng: z.coerce.number().finite().min(-180).max(180),
  radiusKm: z.coerce.number().finite().min(1).max(250).default(50),
});

export const ReportPhotoPinSchema = z.object({
  reason: z.string().trim().min(4, 'Reason must be at least 4 characters').max(400),
});

export const RegisterPushTokenSchema = z.object({
  platform: z.enum(['ANDROID', 'IOS', 'WEB']),
  pushToken: z.string().trim().min(16, 'Invalid push token').max(512),
});

export const RemovePushTokenSchema = z.object({
  pushToken: z.string().trim().min(1).max(512),
});

export const UpdateProfileSchema = z.object({
  fullName: z.string().trim().min(2).max(100).optional(),
  username: z.string().trim().min(3).max(32).optional(),
});

