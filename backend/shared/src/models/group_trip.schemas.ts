import { z } from 'zod';

export const UsernameSchema = z.object({
  username: z
    .string()
    .trim()
    .min(3, 'Username must be at least 3 characters')
    .max(24, 'Username cannot exceed 24 characters')
    .regex(
      /^[a-zA-Z0-9_]+$/,
      'Username may only contain letters, numbers, and underscores'
    ),
});

export const FriendRequestSchema = z
  .object({
    targetUserId: z.string().uuid('Invalid target user ID').optional(),
    username: z.string().trim().min(3).max(24).optional(),
  })
  .refine((d) => Boolean(d.targetUserId || d.username), {
    message: 'Either targetUserId or username is required',
  });

export const FriendRespondSchema = z.object({
  requesterId: z.string().uuid('Invalid requester user ID'),
  action: z.enum(['ACCEPT', 'DECLINE', 'BLOCK']),
});

export const MatchContactsSchema = z.object({
  phones: z.array(z.string().min(5).max(20)).max(200),
});

export const CreateTripSchema = z.object({
  title: z
    .string()
    .trim()
    .min(2, 'Trip title must be at least 2 characters')
    .max(120, 'Trip title cannot exceed 120 characters'),
  destinationName: z.string().trim().max(255).optional(),
  description: z.string().trim().max(500).optional(),
  friendIds: z.array(z.string().uuid('Invalid friend ID')).max(50).optional(),
});

export const AddTripMemberSchema = z.object({
  userId: z.string().uuid('Invalid user ID'),
});

export const UpdateMemberRoleSchema = z.object({
  role: z.enum(['ADMIN', 'RIDER']),
});

export const JoinTripByCodeSchema = z.object({
  code: z
    .string()
    .trim()
    .min(4, 'Invite code is too short')
    .max(16, 'Invite code is too long'),
});

export const SendChatMessageSchema = z.object({
  body: z
    .string()
    .trim()
    .min(1, 'Message cannot be empty')
    .max(2000, 'Message cannot exceed 2000 characters'),
});

