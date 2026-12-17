import crypto from 'crypto';
import { Pool } from 'pg';
import { config } from '../config/env';
import { CryptoService } from '../services/crypto.service';

export interface UserRecord {
  id: string;
  phoneE164: string;
  fullName: string;
  username?: string | null;
  passwordHash: string;
  termsAcceptedAt: Date;
  isActive: boolean;
  passwordChangedAt?: Date;
  createdAt: Date;
  updatedAt: Date;
}

export interface PublicUserSummary {
  id: string;
  fullName: string;
  username: string | null;
}

export interface RefreshTokenRecord {
  id: string;
  userId: string;
  tokenHash: string;
  deviceInfo?: string;
  ipAddress?: string;
  expiresAt: Date;
  revokedAt: Date | null;
  createdAt: Date;
}

export interface OtpRecord {
  phoneE164: string;
  otpHash: string;
  purpose: 'registration' | 'forgot_password';
  attempts: number;
  maxAttempts: number;
  expiresAt: number; // epoch ms
  cooldownUntil: number; // epoch ms
  createdAt: number;
}

export interface LoginAttemptRecord {
  phoneE164: string;
  failedCount: number;
  lockedUntil: number | null; // epoch ms
  lastAttemptAt: number;
}

export interface BreadcrumbRecord {
  id?: number | string;
  userId: string;
  latitude: number;
  longitude: number;
  speedKmh: number;
  bearingDegrees: number;
  recordedAt: Date;
}

export interface TripRecord {
  id: string;
  title: string;
  joinCode: string;
  creatorId: string;
  destinationName?: string | null;
  description?: string | null;
  inviteExpiresAt?: Date | null;
  isActive: boolean;
  createdAt: Date;
}

export interface TripMemberRecord {
  id: string;
  tripId: string;
  userId: string;
  role: 'ADMIN' | 'RIDER' | string;
  joinedAt: Date;
}

export interface TripMemberDetailedRecord extends TripMemberRecord {
  fullName: string;
  username: string | null;
}

export interface TripWithMembership extends TripRecord {
  myRole: string;
  memberCount: number;
}

export interface FriendshipRecord {
  id: string;
  requesterId: string;
  addresseeId: string;
  status: 'PENDING' | 'ACCEPTED' | 'BLOCKED';
  createdAt: Date;
  updatedAt: Date;
}

export interface FriendWithProfile {
  friendshipId: string;
  status: 'PENDING' | 'ACCEPTED' | 'BLOCKED';
  direction: 'INCOMING' | 'OUTGOING' | 'MUTUAL';
  user: PublicUserSummary;
  updatedAt: Date;
}

export type StrangerTripVehicleType = 'BIKE' | 'CAR' | 'OTHER';
export type StrangerTripStatus = 'OPEN' | 'FULL' | 'STARTED' | 'COMPLETED' | 'CANCELLED';
export type StrangerTripRequestStatus = 'PENDING' | 'ACCEPTED' | 'DECLINED' | 'BLOCKED';

export interface StrangerTripRecord {
  id: string;
  hostId: string;
  title: string;
  meetName: string;
  meetLat: number;
  meetLng: number;
  destName: string;
  destLat: number;
  destLng: number;
  departureAt: Date;
  maxSeats: number;
  vehicleType: StrangerTripVehicleType;
  notes: string | null;
  status: StrangerTripStatus;
  createdAt: Date;
}

export interface StrangerTripWithHostRecord extends StrangerTripRecord {
  hostName: string;
  hostUsername: string | null;
  acceptedCount: number;
  myRequestStatus: StrangerTripRequestStatus | null;
  distanceKm: number | null;
}

export interface StrangerTripRequestRecord {
  id: string;
  strangerTripId: string;
  requesterId: string;
  note: string | null;
  status: StrangerTripRequestStatus;
  createdAt: Date;
  updatedAt: Date;
}

export interface StrangerTripRequestWithUserRecord extends StrangerTripRequestRecord {
  requesterName: string;
  requesterUsername: string | null;
}

export interface StrangerTripReportRecord {
  id: string;
  strangerTripId: string;
  reporterId: string;
  reason: string;
  createdAt: Date;
}

export interface ChatMessageRecord {
  id: string;
  roomType: 'TRIP' | 'DM' | 'STRANGER_TRIP';
  tripId: string | null;
  strangerTripId?: string | null;
  dmPairKey: string | null;
  senderId: string;
  senderName: string;
  senderUsername: string | null;
  messageType: 'TEXT' | 'SYSTEM' | 'INVITE';
  body: string;
  createdAt: Date;
}

/**
 * Enterprise Production PostgreSQL Database Store with In-Memory Test Fallback.
 * Ensures strict ACID transactions, parameterized SQL injection immunity,
 * and high-concurrency session security.
 */
export class DatabaseStore {
  private pool: Pool | null = null;

  // In-memory fallback structures
  private usersByPhone = new Map<string, UserRecord>();
  private usersById = new Map<string, UserRecord>();
  private refreshTokens = new Map<string, RefreshTokenRecord>(); // key: tokenHash
  private otps = new Map<string, OtpRecord>(); // key: `${phoneE164}:${purpose}`
  private loginAttempts = new Map<string, LoginAttemptRecord>(); // key: phoneE164
  private consumedVerificationTokens = new Map<string, number>(); // key: jti, value: expiresAt ms
  private otpRequestsByPhone = new Map<string, number[]>(); // key: phoneE164, value: timestamps ms
  private breadcrumbs: BreadcrumbRecord[] = [];
  private tripsById = new Map<string, TripRecord>();
  private tripMembers = new Map<string, TripMemberRecord[]>(); // key: tripId
  private friendships = new Map<string, FriendshipRecord>(); // key: sorted pair key
  private chatMessages: ChatMessageRecord[] = [];
  private strangerTrips = new Map<string, StrangerTripRecord>();
  private strangerTripRequests = new Map<string, StrangerTripRequestRecord>(); // key: `${tripId}:${requesterId}`
  private strangerTripReports: StrangerTripReportRecord[] = [];

  constructor() {
    if (config.database.url) {
      try {
        this.pool = new Pool({
          connectionString: config.database.url,
          max: 20,
          idleTimeoutMillis: 30000,
          connectionTimeoutMillis: 5000,
        });
        this.pool.on('error', (err) => {
          console.error('[PostgreSQL Pool Background Error]:', err);
        });
      } catch (err) {
        console.error('[PostgreSQL Pool Init Failed, using memory store]:', err);
        this.pool = null;
      }
    }
  }

  public getPool(): Pool | null {
    return this.pool;
  }

  // --- Helpers ---

  private mapUserRow(row: any): UserRecord {
    return {
      id: row.id,
      phoneE164: row.phone_e164,
      fullName: row.full_name,
      username: row.username ?? null,
      passwordHash: row.password_hash,
      termsAcceptedAt: new Date(row.terms_accepted_at),
      isActive: Boolean(row.is_active),
      passwordChangedAt: row.password_changed_at ? new Date(row.password_changed_at) : undefined,
      createdAt: new Date(row.created_at),
      updatedAt: new Date(row.updated_at),
    };
  }

  private mapTripRow(row: any): TripRecord {
    return {
      id: row.id,
      title: row.title,
      joinCode: row.join_code,
      creatorId: row.creator_id,
      destinationName: row.destination_name ?? null,
      description: row.description ?? null,
      inviteExpiresAt: row.invite_expires_at ? new Date(row.invite_expires_at) : null,
      isActive: Boolean(row.is_active),
      createdAt: new Date(row.created_at),
    };
  }

  public static makeDmPairKey(userA: string, userB: string): string {
    return userA < userB ? `${userA}:${userB}` : `${userB}:${userA}`;
  }

  // --- User Operations ---

  public async findUserByPhone(phoneE164: string): Promise<UserRecord | null> {
    if (this.pool) {
      const res = await this.pool.query(
        `SELECT id, phone_e164, full_name, username, password_hash, terms_accepted_at, is_active, password_changed_at, created_at, updated_at
         FROM users WHERE phone_e164 = $1`,
        [phoneE164]
      );
      if (res.rows.length === 0) return null;
      return this.mapUserRow(res.rows[0]);
    }

    const user = this.usersByPhone.get(phoneE164);
    return user ? { ...user } : null;
  }

  public async findUserById(id: string): Promise<UserRecord | null> {
    if (this.pool) {
      const res = await this.pool.query(
        `SELECT id, phone_e164, full_name, username, password_hash, terms_accepted_at, is_active, password_changed_at, created_at, updated_at
         FROM users WHERE id = $1`,
        [id]
      );
      if (res.rows.length === 0) return null;
      return this.mapUserRow(res.rows[0]);
    }

    const user = this.usersById.get(id);
    return user ? { ...user } : null;
  }

  public async findUserByUsername(username: string): Promise<UserRecord | null> {
    const normalized = username.trim().toLowerCase();
    if (!normalized) return null;

    if (this.pool) {
      const res = await this.pool.query(
        `SELECT id, phone_e164, full_name, username, password_hash, terms_accepted_at, is_active, password_changed_at, created_at, updated_at
         FROM users WHERE LOWER(username) = $1`,
        [normalized]
      );
      if (res.rows.length === 0) return null;
      return this.mapUserRow(res.rows[0]);
    }

    for (const user of this.usersById.values()) {
      if (user.username && user.username.toLowerCase() === normalized) {
        return { ...user };
      }
    }
    return null;
  }

  public async createUser(data: {
    phoneE164: string;
    fullName: string;
    username?: string | null;
    passwordHash: string;
    termsAcceptedAt: Date;
  }): Promise<UserRecord> {
    const cleanUsername = data.username ? data.username.trim().toLowerCase() : null;

    if (this.pool) {
      try {
        const res = await this.pool.query(
          `INSERT INTO users (phone_e164, full_name, username, password_hash, terms_accepted_at, is_active, password_changed_at)
           VALUES ($1, $2, $3, $4, $5, TRUE, NOW())
           RETURNING id, phone_e164, full_name, username, password_hash, terms_accepted_at, is_active, password_changed_at, created_at, updated_at`,
          [data.phoneE164, data.fullName, cleanUsername, data.passwordHash, data.termsAcceptedAt]
        );
        return this.mapUserRow(res.rows[0]);
      } catch (err: any) {
        if (err.code === '23505') {
          const isUsernameConflict = String(err.constraint || '').includes('username');
          const conflictErr: any = new Error(
            isUsernameConflict
              ? 'This username is already taken'
              : 'A user with this mobile number already exists'
          );
          conflictErr.status = 409;
          throw conflictErr;
        }
        throw err;
      }
    }

    if (this.usersByPhone.has(data.phoneE164)) {
      const err: any = new Error('A user with this mobile number already exists');
      err.status = 409;
      throw err;
    }

    if (cleanUsername && (await this.findUserByUsername(cleanUsername))) {
      const err: any = new Error('This username is already taken');
      err.status = 409;
      throw err;
    }

    const now = new Date();
    const user: UserRecord = {
      id: crypto.randomUUID(),
      phoneE164: data.phoneE164,
      fullName: data.fullName,
      username: cleanUsername,
      passwordHash: data.passwordHash,
      termsAcceptedAt: data.termsAcceptedAt,
      isActive: true,
      passwordChangedAt: now,
      createdAt: now,
      updatedAt: now,
    };

    this.usersByPhone.set(user.phoneE164, user);
    this.usersById.set(user.id, user);
    return { ...user };
  }

  public async updateUsername(userId: string, username: string): Promise<UserRecord> {
    const clean = username.trim().toLowerCase();

    if (this.pool) {
      try {
        const res = await this.pool.query(
          `UPDATE users
           SET username = $1, updated_at = NOW()
           WHERE id = $2
           RETURNING id, phone_e164, full_name, username, password_hash, terms_accepted_at, is_active, password_changed_at, created_at, updated_at`,
          [clean, userId]
        );
        if (res.rows.length === 0) {
          const err: any = new Error('User not found');
          err.status = 404;
          throw err;
        }
        return this.mapUserRow(res.rows[0]);
      } catch (err: any) {
        if (err.code === '23505') {
          const conflictErr: any = new Error('This username is already taken');
          conflictErr.status = 409;
          throw conflictErr;
        }
        throw err;
      }
    }

    const existing = await this.findUserByUsername(clean);
    if (existing && existing.id !== userId) {
      const conflictErr: any = new Error('This username is already taken');
      conflictErr.status = 409;
      throw conflictErr;
    }

    const user = this.usersById.get(userId);
    if (!user) {
      const err: any = new Error('User not found');
      err.status = 404;
      throw err;
    }
    user.username = clean;
    user.updatedAt = new Date();
    this.usersById.set(user.id, user);
    this.usersByPhone.set(user.phoneE164, user);
    return { ...user };
  }

  private isBlockedPair(userA: string, userB: string): boolean {
    const f = this.friendships.get(DatabaseStore.makeDmPairKey(userA, userB));
    return f?.status === 'BLOCKED';
  }

  public async searchUsers(query: string, excludeUserId: string, limit: number = 20): Promise<PublicUserSummary[]> {
    const clean = query.trim().replace(/^@/, '').toLowerCase();
    if (!clean) return [];

    if (this.pool) {
      const pattern = `%${clean}%`;
      const res = await this.pool.query(
        `SELECT u.id, u.full_name, u.username
         FROM users u
         WHERE u.is_active = TRUE
           AND u.id <> $1
           AND (LOWER(COALESCE(u.username, '')) LIKE $2 OR LOWER(u.full_name) LIKE $2)
           AND NOT EXISTS (
             SELECT 1 FROM friendships f
             WHERE f.status = 'BLOCKED'
               AND ((f.requester_id = $1 AND f.addressee_id = u.id)
                 OR (f.requester_id = u.id AND f.addressee_id = $1))
           )
         ORDER BY
           CASE WHEN LOWER(COALESCE(u.username, '')) = $3 THEN 0 ELSE 1 END,
           u.full_name ASC
         LIMIT $4`,
        [excludeUserId, pattern, clean, limit]
      );
      return res.rows.map((r) => ({
        id: r.id,
        fullName: r.full_name,
        username: r.username ?? null,
      }));
    }

    const matches: PublicUserSummary[] = [];
    for (const u of this.usersById.values()) {
      if (!u.isActive || u.id === excludeUserId || this.isBlockedPair(excludeUserId, u.id)) continue;
      const uname = (u.username || '').toLowerCase();
      const fname = u.fullName.toLowerCase();
      if (uname.includes(clean) || fname.includes(clean)) {
        matches.push({ id: u.id, fullName: u.fullName, username: u.username ?? null });
      }
    }
    return matches.slice(0, limit);
  }

  public async findUsersByPhones(phonesE164: string[], excludeUserId: string): Promise<PublicUserSummary[]> {
    const unique = Array.from(new Set(phonesE164.filter(Boolean))).slice(0, 200);
    if (unique.length === 0) return [];

    if (this.pool) {
      const res = await this.pool.query(
        `SELECT u.id, u.full_name, u.username
         FROM users u
         WHERE u.is_active = TRUE
           AND u.id <> $1
           AND u.phone_e164 = ANY($2::varchar[])
           AND NOT EXISTS (
             SELECT 1 FROM friendships f
             WHERE f.status = 'BLOCKED'
               AND ((f.requester_id = $1 AND f.addressee_id = u.id)
                 OR (f.requester_id = u.id AND f.addressee_id = $1))
           )`,
        [excludeUserId, unique]
      );
      return res.rows.map((r) => ({
        id: r.id,
        fullName: r.full_name,
        username: r.username ?? null,
      }));
    }

    const results: PublicUserSummary[] = [];
    for (const phone of unique) {
      const u = this.usersByPhone.get(phone);
      if (u && u.isActive && u.id !== excludeUserId && !this.isBlockedPair(excludeUserId, u.id)) {
        results.push({ id: u.id, fullName: u.fullName, username: u.username ?? null });
      }
    }
    return results;
  }

  public async updatePassword(userId: string, newPasswordHash: string): Promise<void> {
    if (this.pool) {
      const res = await this.pool.query(
        `UPDATE users
         SET password_hash = $1, updated_at = NOW(), password_changed_at = NOW()
         WHERE id = $2`,
        [newPasswordHash, userId]
      );
      if (res.rowCount === 0) {
        throw new Error('User not found');
      }
      return;
    }

    const user = this.usersById.get(userId);
    if (!user) {
      throw new Error('User not found');
    }

    const now = new Date();
    user.passwordHash = newPasswordHash;
    user.updatedAt = now;
    user.passwordChangedAt = now;
    this.usersByPhone.set(user.phoneE164, user);
    this.usersById.set(user.id, user);
  }

  public async setUserActive(userIdOrPhone: string, isActive: boolean): Promise<void> {
    if (this.pool) {
      await this.pool.query(
        `UPDATE users
         SET is_active = $1, updated_at = NOW()
         WHERE id::text = $2 OR phone_e164 = $2`,
        [isActive, userIdOrPhone]
      );
      return;
    }

    const user = this.usersById.get(userIdOrPhone) || this.usersByPhone.get(userIdOrPhone);
    if (user) {
      user.isActive = isActive;
      user.updatedAt = new Date();
      this.usersByPhone.set(user.phoneE164, user);
      this.usersById.set(user.id, user);
    }
  }

  // --- Refresh Token & Session Management ---

  public async createRefreshToken(data: {
    userId: string;
    tokenHash: string;
    expiresAt: Date;
    deviceInfo?: string;
    ipAddress?: string;
  }): Promise<RefreshTokenRecord> {
    if (this.pool) {
      const res = await this.pool.query(
        `INSERT INTO refresh_tokens (user_id, token_hash, expires_at, device_info, ip_address)
         VALUES ($1, $2, $3, $4, $5)
         RETURNING id, user_id, token_hash, device_info, ip_address, expires_at, revoked_at, created_at`,
        [data.userId, data.tokenHash, data.expiresAt, data.deviceInfo || null, data.ipAddress || null]
      );
      const row = res.rows[0];
      return {
        id: row.id,
        userId: row.user_id,
        tokenHash: row.token_hash,
        deviceInfo: row.device_info || undefined,
        ipAddress: row.ip_address || undefined,
        expiresAt: new Date(row.expires_at),
        revokedAt: row.revoked_at ? new Date(row.revoked_at) : null,
        createdAt: new Date(row.created_at),
      };
    }

    const record: RefreshTokenRecord = {
      id: crypto.randomUUID(),
      userId: data.userId,
      tokenHash: data.tokenHash,
      deviceInfo: data.deviceInfo,
      ipAddress: data.ipAddress,
      expiresAt: data.expiresAt,
      revokedAt: null,
      createdAt: new Date(),
    };

    this.refreshTokens.set(data.tokenHash, record);
    return { ...record };
  }

  public async findRefreshToken(tokenHash: string): Promise<RefreshTokenRecord | null> {
    if (this.pool) {
      const res = await this.pool.query(
        `SELECT id, user_id, token_hash, device_info, ip_address, expires_at, revoked_at, created_at
         FROM refresh_tokens WHERE token_hash = $1`,
        [tokenHash]
      );
      if (res.rows.length === 0) return null;
      const row = res.rows[0];
      return {
        id: row.id,
        userId: row.user_id,
        tokenHash: row.token_hash,
        deviceInfo: row.device_info || undefined,
        ipAddress: row.ip_address || undefined,
        expiresAt: new Date(row.expires_at),
        revokedAt: row.revoked_at ? new Date(row.revoked_at) : null,
        createdAt: new Date(row.created_at),
      };
    }

    const token = this.refreshTokens.get(tokenHash);
    return token ? { ...token } : null;
  }

  public async revokeRefreshToken(tokenHash: string): Promise<void> {
    if (this.pool) {
      await this.pool.query(
        `UPDATE refresh_tokens SET revoked_at = NOW() WHERE token_hash = $1`,
        [tokenHash]
      );
      return;
    }

    const token = this.refreshTokens.get(tokenHash);
    if (token) {
      token.revokedAt = new Date();
    }
  }

  /**
   * Atomically rotates an active refresh token: marks it as revoked only if currently active.
   * Eliminates concurrent refresh token race conditions and precisely detects token replay/theft.
   */
  public async rotateRefreshToken(tokenHash: string): Promise<{
    status: 'active' | 'revoked' | 'not_found';
    record: RefreshTokenRecord | null;
  }> {
    if (this.pool) {
      const res = await this.pool.query(
        `UPDATE refresh_tokens
         SET revoked_at = NOW()
         WHERE token_hash = $1 AND revoked_at IS NULL
         RETURNING id, user_id, token_hash, device_info, ip_address, expires_at, revoked_at, created_at`,
        [tokenHash]
      );
      if (res.rowCount === 1) {
        const row = res.rows[0];
        return {
          status: 'active',
          record: {
            id: row.id,
            userId: row.user_id,
            tokenHash: row.token_hash,
            deviceInfo: row.device_info || undefined,
            ipAddress: row.ip_address || undefined,
            expiresAt: new Date(row.expires_at),
            revokedAt: new Date(row.revoked_at),
            createdAt: new Date(row.created_at),
          },
        };
      }

      const existing = await this.findRefreshToken(tokenHash);
      if (!existing) {
        return { status: 'not_found', record: null };
      }
      return { status: 'revoked', record: existing };
    }

    const token = this.refreshTokens.get(tokenHash);
    if (!token) return { status: 'not_found', record: null };
    if (token.revokedAt) return { status: 'revoked', record: { ...token } };

    token.revokedAt = new Date();
    return { status: 'active', record: { ...token } };
  }


  /**
   * CRITICAL SECURITY REQUIREMENT:
   * When password is reset or a security breach is detected,
   * immediately revoke ALL active refresh tokens for the user account.
   */
  public async revokeAllUserTokens(userId: string): Promise<number> {
    if (this.pool) {
      const res = await this.pool.query(
        `UPDATE refresh_tokens SET revoked_at = NOW() WHERE user_id = $1 AND revoked_at IS NULL`,
        [userId]
      );
      return res.rowCount || 0;
    }

    let count = 0;
    const now = new Date();
    for (const [_, token] of this.refreshTokens) {
      if (token.userId === userId && !token.revokedAt) {
        token.revokedAt = now;
        count++;
      }
    }
    return count;
  }

  // --- OTP Management ---

  public async setOtp(record: OtpRecord): Promise<void> {
    if (this.pool) {
      const client = await this.pool.connect();
      try {
        await client.query('BEGIN');
        await client.query(
          `DELETE FROM otps WHERE phone_e164 = $1 AND purpose = $2`,
          [record.phoneE164, record.purpose]
        );
        await client.query(
          `INSERT INTO otps (phone_e164, otp_hash, purpose, attempts, max_attempts, expires_at, cooldown_until, created_at)
           VALUES ($1, $2, $3, $4, $5, to_timestamp($6 / 1000.0), to_timestamp($7 / 1000.0), to_timestamp($8 / 1000.0))`,
          [
            record.phoneE164,
            record.otpHash,
            record.purpose,
            record.attempts,
            record.maxAttempts,
            record.expiresAt,
            record.cooldownUntil,
            record.createdAt,
          ]
        );
        await client.query('COMMIT');
      } catch (err) {
        await client.query('ROLLBACK');
        throw err;
      } finally {
        client.release();
      }
      return;
    }


    const key = `${record.phoneE164}:${record.purpose}`;
    this.otps.set(key, { ...record });
  }

  public async getOtp(phoneE164: string, purpose: 'registration' | 'forgot_password'): Promise<OtpRecord | null> {
    if (this.pool) {
      const res = await this.pool.query(
        `SELECT phone_e164, otp_hash, purpose, attempts, max_attempts,
                EXTRACT(EPOCH FROM expires_at) * 1000 AS expires_at,
                EXTRACT(EPOCH FROM cooldown_until) * 1000 AS cooldown_until,
                EXTRACT(EPOCH FROM created_at) * 1000 AS created_at
         FROM otps
         WHERE phone_e164 = $1 AND purpose = $2
         ORDER BY created_at DESC
         LIMIT 1`,
        [phoneE164, purpose]
      );
      if (res.rows.length === 0) return null;
      const row = res.rows[0];
      const expiresAt = Math.round(Number(row.expires_at));
      if (Date.now() > expiresAt) {
        await this.pool.query(
          `DELETE FROM otps WHERE phone_e164 = $1 AND purpose = $2`,
          [phoneE164, purpose]
        );
        return null;
      }
      return {
        phoneE164: row.phone_e164,
        otpHash: row.otp_hash,
        purpose: row.purpose,
        attempts: Number(row.attempts),
        maxAttempts: Number(row.max_attempts),
        expiresAt,
        cooldownUntil: Math.round(Number(row.cooldown_until)),
        createdAt: Math.round(Number(row.created_at)),
      };
    }

    const key = `${phoneE164}:${purpose}`;
    const record = this.otps.get(key);
    if (!record) return null;

    if (Date.now() > record.expiresAt) {
      this.otps.delete(key);
      return null;
    }

    return { ...record };
  }

  public async incrementOtpAttempt(phoneE164: string, purpose: 'registration' | 'forgot_password'): Promise<number> {
    if (this.pool) {
      const res = await this.pool.query(
        `UPDATE otps
         SET attempts = attempts + 1
         WHERE phone_e164 = $1 AND purpose = $2
         RETURNING attempts, max_attempts`,
        [phoneE164, purpose]
      );
      if (res.rows.length === 0) return 0;
      const attempts = Number(res.rows[0].attempts);
      const maxAttempts = Number(res.rows[0].max_attempts);
      if (attempts >= maxAttempts) {
        await this.pool.query(
          `DELETE FROM otps WHERE phone_e164 = $1 AND purpose = $2`,
          [phoneE164, purpose]
        );
      }
      return attempts;
    }

    const key = `${phoneE164}:${purpose}`;
    const record = this.otps.get(key);
    if (!record) return 0;

    record.attempts += 1;
    if (record.attempts >= record.maxAttempts) {
      this.otps.delete(key);
      return record.attempts;
    }

    return record.attempts;
  }

  public async deleteOtp(phoneE164: string, purpose: 'registration' | 'forgot_password'): Promise<void> {
    if (this.pool) {
      await this.pool.query(
        `DELETE FROM otps WHERE phone_e164 = $1 AND purpose = $2`,
        [phoneE164, purpose]
      );
      return;
    }

    const key = `${phoneE164}:${purpose}`;
    this.otps.delete(key);
  }

  /**
   * Atomically burns an OTP record and returns true if deleted.
   * If another concurrent request already burned it, returns false (eliminates race condition).
   */
  public async burnOtp(phoneE164: string, purpose: 'registration' | 'forgot_password'): Promise<boolean> {
    if (this.pool) {
      const res = await this.pool.query(
        `DELETE FROM otps WHERE phone_e164 = $1 AND purpose = $2 RETURNING id`,
        [phoneE164, purpose]
      );
      return (res.rowCount ?? 0) > 0;
    }

    const key = `${phoneE164}:${purpose}`;
    if (!this.otps.has(key)) return false;
    this.otps.delete(key);
    return true;
  }

  // --- Login Attempts & Lockout Management ---

  public async getLoginAttempt(phoneE164: string): Promise<LoginAttemptRecord | null> {
    const lockoutWindowMs = config.security.lockoutDurationSeconds * 1000;
    const now = Date.now();

    if (this.pool) {
      const res = await this.pool.query(
        `SELECT phone_e164, failed_count,
                EXTRACT(EPOCH FROM locked_until) * 1000 AS locked_until,
                EXTRACT(EPOCH FROM last_attempt_at) * 1000 AS last_attempt_at
         FROM login_attempts
         WHERE phone_e164 = $1`,
        [phoneE164]
      );
      if (res.rows.length === 0) return null;
      const row = res.rows[0];
      let lockedUntil: number | null = row.locked_until ? Math.round(Number(row.locked_until)) : null;
      let failedCount = Number(row.failed_count);
      const lastAttemptAt = Math.round(Number(row.last_attempt_at));

      if ((lockedUntil && now > lockedUntil) || (!lockedUntil && now - lastAttemptAt > lockoutWindowMs)) {
        failedCount = 0;
        lockedUntil = null;
        await this.pool.query(
          `UPDATE login_attempts SET failed_count = 0, locked_until = NULL WHERE phone_e164 = $1`,
          [phoneE164]
        );
      }

      return {
        phoneE164: row.phone_e164,
        failedCount,
        lockedUntil,
        lastAttemptAt,
      };
    }

    const record = this.loginAttempts.get(phoneE164);
    if (!record) return null;

    if ((record.lockedUntil && now > record.lockedUntil) || (!record.lockedUntil && now - record.lastAttemptAt > lockoutWindowMs)) {
      record.failedCount = 0;
      record.lockedUntil = null;
    }

    return { ...record };
  }


  public async recordFailedLogin(
    phoneE164: string,
    maxAttempts: number,
    lockoutDurationMs: number
  ): Promise<{ failedCount: number; isLocked: boolean; lockUntilMs: number | null }> {
    if (this.pool) {
      const now = Date.now();
      const existing = await this.getLoginAttempt(phoneE164);
      let failedCount = (existing ? existing.failedCount : 0) + 1;
      let lockedUntil: number | null = null;
      let isLocked = false;

      if (failedCount >= maxAttempts) {
        lockedUntil = now + lockoutDurationMs;
        isLocked = true;
      }

      await this.pool.query(
        `INSERT INTO login_attempts (phone_e164, failed_count, locked_until, last_attempt_at)
         VALUES ($1, $2, $3, NOW())
         ON CONFLICT (phone_e164) DO UPDATE
         SET failed_count = EXCLUDED.failed_count,
             locked_until = EXCLUDED.locked_until,
             last_attempt_at = NOW()`,
        [
          phoneE164,
          failedCount,
          lockedUntil ? new Date(lockedUntil) : null,
        ]
      );

      return {
        failedCount,
        isLocked,
        lockUntilMs: lockedUntil,
      };
    }

    let record = this.loginAttempts.get(phoneE164);
    const now = Date.now();

    if (!record) {
      record = {
        phoneE164,
        failedCount: 0,
        lockedUntil: null,
        lastAttemptAt: now,
      };
      this.loginAttempts.set(phoneE164, record);
    }

    if (record.lockedUntil && now > record.lockedUntil) {
      record.failedCount = 0;
      record.lockedUntil = null;
    }

    record.failedCount += 1;
    record.lastAttemptAt = now;

    if (record.failedCount >= maxAttempts) {
      record.lockedUntil = now + lockoutDurationMs;
      return {
        failedCount: record.failedCount,
        isLocked: true,
        lockUntilMs: record.lockedUntil,
      };
    }

    return {
      failedCount: record.failedCount,
      isLocked: false,
      lockUntilMs: null,
    };
  }

  public async resetFailedLogins(phoneE164: string): Promise<void> {
    if (this.pool) {
      await this.pool.query(`DELETE FROM login_attempts WHERE phone_e164 = $1`, [phoneE164]);
      return;
    }
    this.loginAttempts.delete(phoneE164);
  }

  // --- Step-Bypass & Replay Defense: Single-Use Verification Token Tracking ---

  public async isVerificationTokenConsumed(jti: string): Promise<boolean> {
    if (this.pool) {
      const res = await this.pool.query(
        `SELECT jti, EXTRACT(EPOCH FROM expires_at) * 1000 AS expires_at
         FROM consumed_verification_tokens WHERE jti = $1`,
        [jti]
      );
      if (res.rows.length === 0) return false;
      const expiresAt = Math.round(Number(res.rows[0].expires_at));
      if (Date.now() > expiresAt) {
        await this.pool.query(`DELETE FROM consumed_verification_tokens WHERE jti = $1`, [jti]);
        return false;
      }
      return true;
    }

    const expiresAt = this.consumedVerificationTokens.get(jti);
    if (!expiresAt) return false;
    if (Date.now() > expiresAt) {
      this.consumedVerificationTokens.delete(jti);
      return false;
    }
    return true;
  }

  public async consumeVerificationToken(jti: string, ttlMs: number = 600000): Promise<void> {
    if (this.pool) {
      const expiresAt = new Date(Date.now() + ttlMs);
      await this.pool.query(
        `INSERT INTO consumed_verification_tokens (jti, expires_at)
         VALUES ($1, $2)
         ON CONFLICT (jti) DO NOTHING`,
        [jti, expiresAt]
      );
      return;
    }

    this.consumedVerificationTokens.set(jti, Date.now() + ttlMs);
  }

  /**
   * Atomically claims and consumes a single-use verification token in one operation.
   * Completely eliminates TOCTOU (Time-Of-Check to Time-Of-Use) race conditions under high concurrency.
   * Returns true if successfully consumed for the first time.
   * Returns false if already consumed or replayed.
   */
  public async consumeVerificationTokenOnce(jti: string, ttlMs: number = 600000): Promise<boolean> {
    if (this.pool) {
      await this.pool.query(`DELETE FROM consumed_verification_tokens WHERE expires_at < NOW()`);
      const expiresAt = new Date(Date.now() + ttlMs);
      const res = await this.pool.query(
        `INSERT INTO consumed_verification_tokens (jti, expires_at)
         VALUES ($1, $2)
         ON CONFLICT (jti) DO NOTHING
         RETURNING jti`,
        [jti, expiresAt]
      );
      return (res.rowCount ?? 0) === 1;
    }

    const now = Date.now();
    const existing = this.consumedVerificationTokens.get(jti);
    if (existing && now <= existing) {
      return false;
    }

    this.consumedVerificationTokens.set(jti, now + ttlMs);
    return true;
  }


  // --- Anti-SMS Toll Fraud & Pumping Rate Limiter (Per Phone Hourly Cap) ---

  public async checkAndRecordOtpRateLimit(
    phoneE164: string,
    maxPerHour: number
  ): Promise<{ allowed: boolean; retryAfterSeconds: number }> {
    if (this.pool) {
      await this.pool.query(`DELETE FROM otp_requests WHERE requested_at < NOW() - INTERVAL '1 hour'`);

      const res = await this.pool.query(
        `SELECT COUNT(*)::int AS count, MIN(EXTRACT(EPOCH FROM requested_at) * 1000) AS oldest_ms
         FROM otp_requests
         WHERE phone_e164 = $1 AND requested_at > NOW() - INTERVAL '1 hour'`,
        [phoneE164]
      );

      const count = Number(res.rows[0]?.count || 0);
      const oldestMs = res.rows[0]?.oldest_ms ? Math.round(Number(res.rows[0].oldest_ms)) : Date.now();

      if (count >= maxPerHour) {
        const retryAfter = Math.ceil((oldestMs + 3600 * 1000 - Date.now()) / 1000);
        return { allowed: false, retryAfterSeconds: Math.max(1, retryAfter) };
      }

      await this.pool.query(
        `INSERT INTO otp_requests (phone_e164, requested_at) VALUES ($1, NOW())`,
        [phoneE164]
      );
      return { allowed: true, retryAfterSeconds: 0 };
    }

    const now = Date.now();
    const oneHourAgo = now - 3600 * 1000;
    const history = (this.otpRequestsByPhone.get(phoneE164) || []).filter((t) => t > oneHourAgo);

    if (history.length >= maxPerHour) {
      const oldestInWindow = history[0];
      const retryAfter = Math.ceil((oldestInWindow + 3600 * 1000 - now) / 1000);
      return { allowed: false, retryAfterSeconds: Math.max(1, retryAfter) };
    }

    history.push(now);
    this.otpRequestsByPhone.set(phoneE164, history);
    return { allowed: true, retryAfterSeconds: 0 };
  }

  // --- Breadcrumb Operations ---

  public async insertBreadcrumbsBatch(records: BreadcrumbRecord[]): Promise<void> {
    if (records.length === 0) return;

    if (this.pool) {
      const values: any[] = [];
      const rowPlaceholders: string[] = [];

      records.forEach((record, idx) => {
        const offset = idx * 6;
        rowPlaceholders.push(
          `($${offset + 1}, $${offset + 2}, $${offset + 3}, $${offset + 4}, $${offset + 5}, $${offset + 6})`
        );
        values.push(
          record.userId,
          record.latitude,
          record.longitude,
          record.speedKmh,
          record.bearingDegrees,
          record.recordedAt
        );
      });

      const sql = `INSERT INTO breadcrumbs (user_id, latitude, longitude, speed_kmh, bearing_degrees, recorded_at) VALUES ${rowPlaceholders.join(
        ', '
      )}`;
      await this.pool.query(sql, values);
      return;
    }

    for (const record of records) {
      this.breadcrumbs.push({
        ...record,
        id: this.breadcrumbs.length + 1,
      });
    }
  }

  public async getRecentBreadcrumbs(userId: string, limit: number = 50): Promise<BreadcrumbRecord[]> {
    if (this.pool) {
      const res = await this.pool.query(
        `SELECT id, user_id, latitude, longitude, speed_kmh, bearing_degrees, recorded_at
         FROM breadcrumbs
         WHERE user_id = $1
         ORDER BY recorded_at DESC
         LIMIT $2`,
        [userId, limit]
      );
      return res.rows.map((row) => ({
        id: row.id,
        userId: row.user_id,
        latitude: Number(row.latitude),
        longitude: Number(row.longitude),
        speedKmh: Number(row.speed_kmh),
        bearingDegrees: Number(row.bearing_degrees),
        recordedAt: new Date(row.recorded_at),
      }));
    }

    return this.breadcrumbs
      .filter((b) => b.userId === userId)
      .slice(-limit)
      .reverse();
  }

  // --- Trip & Convoy Operations ---

  public async createTrip(data: {
    title: string;
    joinCode: string;
    creatorId: string;
    destinationName?: string | null;
    description?: string | null;
    inviteExpiresAt?: Date | null;
  }): Promise<TripRecord> {
    const expiresAt = data.inviteExpiresAt ?? new Date(Date.now() + 7 * 24 * 60 * 60 * 1000);

    if (this.pool) {
      const res = await this.pool.query(
        `INSERT INTO trips (title, join_code, creator_id, destination_name, description, invite_expires_at, is_active)
         VALUES ($1, $2, $3, $4, $5, $6, TRUE)
         RETURNING id, title, join_code, creator_id, destination_name, description, invite_expires_at, is_active, created_at`,
        [
          data.title,
          data.joinCode,
          data.creatorId,
          data.destinationName ?? null,
          data.description ?? null,
          expiresAt,
        ]
      );
      const trip = this.mapTripRow(res.rows[0]);
      await this.addTripMember(trip.id, data.creatorId, 'ADMIN');
      return trip;
    }

    const trip: TripRecord = {
      id: crypto.randomUUID(),
      title: data.title,
      joinCode: data.joinCode,
      creatorId: data.creatorId,
      destinationName: data.destinationName ?? null,
      description: data.description ?? null,
      inviteExpiresAt: expiresAt,
      isActive: true,
      createdAt: new Date(),
    };
    this.tripsById.set(trip.id, trip);
    await this.addTripMember(trip.id, data.creatorId, 'ADMIN');
    return { ...trip };
  }

  public async findTripById(tripId: string): Promise<TripRecord | null> {
    if (this.pool) {
      const res = await this.pool.query(
        `SELECT id, title, join_code, creator_id, destination_name, description, invite_expires_at, is_active, created_at
         FROM trips WHERE id = $1`,
        [tripId]
      );
      if (res.rows.length === 0) return null;
      return this.mapTripRow(res.rows[0]);
    }

    const trip = this.tripsById.get(tripId);
    return trip ? { ...trip } : null;
  }

  public async findTripByJoinCode(joinCode: string): Promise<TripRecord | null> {
    const code = joinCode.trim().toUpperCase();
    if (!code) return null;

    if (this.pool) {
      const res = await this.pool.query(
        `SELECT id, title, join_code, creator_id, destination_name, description, invite_expires_at, is_active, created_at
         FROM trips WHERE UPPER(join_code) = $1`,
        [code]
      );
      if (res.rows.length === 0) return null;
      return this.mapTripRow(res.rows[0]);
    }

    for (const trip of this.tripsById.values()) {
      if (trip.joinCode.toUpperCase() === code) {
        return { ...trip };
      }
    }
    return null;
  }

  public async listTripsForUser(userId: string): Promise<TripWithMembership[]> {
    if (this.pool) {
      const res = await this.pool.query(
        `SELECT t.id, t.title, t.join_code, t.creator_id, t.destination_name, t.description, t.invite_expires_at, t.is_active, t.created_at,
                tm.role AS my_role,
                (SELECT COUNT(*)::int FROM trip_members WHERE trip_id = t.id) AS member_count
         FROM trips t
         INNER JOIN trip_members tm ON tm.trip_id = t.id
         WHERE tm.user_id = $1 AND t.is_active = TRUE
         ORDER BY t.created_at DESC`,
        [userId]
      );
      return res.rows.map((row) => ({
        ...this.mapTripRow(row),
        myRole: row.my_role,
        memberCount: Number(row.member_count),
      }));
    }

    const results: TripWithMembership[] = [];
    for (const trip of this.tripsById.values()) {
      if (!trip.isActive) continue;
      const members = this.tripMembers.get(trip.id) || [];
      const me = members.find((m) => m.userId === userId);
      if (me) {
        results.push({
          ...trip,
          myRole: me.role,
          memberCount: members.length,
        });
      }
    }
    return results.sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime());
  }

  public async addTripMember(tripId: string, userId: string, role: string = 'RIDER'): Promise<TripMemberRecord> {
    if (this.pool) {
      const res = await this.pool.query(
        `INSERT INTO trip_members (trip_id, user_id, role)
         VALUES ($1, $2, $3)
         ON CONFLICT (trip_id, user_id) DO UPDATE SET role = EXCLUDED.role
         RETURNING id, trip_id, user_id, role, joined_at`,
        [tripId, userId, role]
      );
      const row = res.rows[0];
      return {
        id: row.id,
        tripId: row.trip_id,
        userId: row.user_id,
        role: row.role,
        joinedAt: new Date(row.joined_at),
      };
    }

    const list = this.tripMembers.get(tripId) || [];
    const existingIdx = list.findIndex((m) => m.userId === userId);
    const member: TripMemberRecord = {
      id: crypto.randomUUID(),
      tripId,
      userId,
      role,
      joinedAt: new Date(),
    };
    if (existingIdx >= 0) {
      list[existingIdx] = member;
    } else {
      list.push(member);
    }
    this.tripMembers.set(tripId, list);
    return { ...member };
  }

  public async getTripMemberRole(tripId: string, userId: string): Promise<string | null> {
    if (this.pool) {
      const res = await this.pool.query(
        `SELECT role FROM trip_members WHERE trip_id = $1 AND user_id = $2`,
        [tripId, userId]
      );
      return res.rows.length > 0 ? res.rows[0].role : null;
    }

    const members = this.tripMembers.get(tripId) || [];
    const found = members.find((m) => m.userId === userId);
    return found ? found.role : null;
  }

  public async updateTripMemberRole(
    tripId: string,
    userId: string,
    role: 'ADMIN' | 'RIDER'
  ): Promise<TripMemberRecord | null> {
    if (this.pool) {
      const res = await this.pool.query(
        `UPDATE trip_members
         SET role = $1
         WHERE trip_id = $2 AND user_id = $3
         RETURNING id, trip_id, user_id, role, joined_at`,
        [role, tripId, userId]
      );
      if (res.rows.length === 0) return null;
      const row = res.rows[0];
      return {
        id: row.id,
        tripId: row.trip_id,
        userId: row.user_id,
        role: row.role,
        joinedAt: new Date(row.joined_at),
      };
    }

    const members = this.tripMembers.get(tripId) || [];
    const idx = members.findIndex((m) => m.userId === userId);
    if (idx < 0) return null;
    members[idx].role = role;
    return { ...members[idx] };
  }

  public async removeTripMember(tripId: string, userId: string): Promise<boolean> {
    if (this.pool) {
      const res = await this.pool.query(
        `DELETE FROM trip_members WHERE trip_id = $1 AND user_id = $2`,
        [tripId, userId]
      );
      return (res.rowCount ?? 0) > 0;
    }

    const members = this.tripMembers.get(tripId) || [];
    const filtered = members.filter((m) => m.userId !== userId);
    if (filtered.length === members.length) return false;
    this.tripMembers.set(tripId, filtered);
    return true;
  }

  public async regenerateTripInvite(
    tripId: string,
    newJoinCode: string,
    expiresAt: Date
  ): Promise<TripRecord | null> {
    if (this.pool) {
      const res = await this.pool.query(
        `UPDATE trips
         SET join_code = $1, invite_expires_at = $2
         WHERE id = $3
         RETURNING id, title, join_code, creator_id, destination_name, description, invite_expires_at, is_active, created_at`,
        [newJoinCode, expiresAt, tripId]
      );
      if (res.rows.length === 0) return null;
      return this.mapTripRow(res.rows[0]);
    }

    const trip = this.tripsById.get(tripId);
    if (!trip) return null;
    trip.joinCode = newJoinCode;
    trip.inviteExpiresAt = expiresAt;
    return { ...trip };
  }

  public async isTripMember(tripId: string, userId: string): Promise<boolean> {
    if (this.pool) {
      const res = await this.pool.query(
        `SELECT 1 FROM trip_members WHERE trip_id = $1 AND user_id = $2`,
        [tripId, userId]
      );
      return res.rows.length > 0;
    }

    const members = this.tripMembers.get(tripId);
    if (!members) return false;
    return members.some((m) => m.userId === userId);
  }

  public async getTripMembers(tripId: string): Promise<TripMemberRecord[]> {
    if (this.pool) {
      const res = await this.pool.query(
        `SELECT id, trip_id, user_id, role, joined_at
         FROM trip_members WHERE trip_id = $1`,
        [tripId]
      );
      return res.rows.map((row) => ({
        id: row.id,
        tripId: row.trip_id,
        userId: row.user_id,
        role: row.role,
        joinedAt: new Date(row.joined_at),
      }));
    }

    return (this.tripMembers.get(tripId) || []).map((m) => ({ ...m }));
  }

  public async getTripMembersDetailed(tripId: string): Promise<TripMemberDetailedRecord[]> {
    if (this.pool) {
      const res = await this.pool.query(
        `SELECT tm.id, tm.trip_id, tm.user_id, tm.role, tm.joined_at, u.full_name, u.username
         FROM trip_members tm
         INNER JOIN users u ON u.id = tm.user_id
         WHERE tm.trip_id = $1
         ORDER BY CASE WHEN tm.role = 'ADMIN' THEN 0 ELSE 1 END, tm.joined_at ASC`,
        [tripId]
      );
      return res.rows.map((row) => ({
        id: row.id,
        tripId: row.trip_id,
        userId: row.user_id,
        role: row.role,
        joinedAt: new Date(row.joined_at),
        fullName: row.full_name,
        username: row.username ?? null,
      }));
    }

    const members = this.tripMembers.get(tripId) || [];
    return members
      .map((m) => {
        const u = this.usersById.get(m.userId);
        return {
          ...m,
          fullName: u?.fullName || 'Unknown Rider',
          username: u?.username ?? null,
        };
      })
      .sort((a, b) => (a.role === 'ADMIN' ? -1 : 1) - (b.role === 'ADMIN' ? -1 : 1));
  }

  // --- Friendship Operations ---

  public async getFriendshipBetween(userA: string, userB: string): Promise<FriendshipRecord | null> {
    if (this.pool) {
      const res = await this.pool.query(
        `SELECT id, requester_id, addressee_id, status, created_at, updated_at
         FROM friendships
         WHERE (requester_id = $1 AND addressee_id = $2)
            OR (requester_id = $2 AND addressee_id = $1)`,
        [userA, userB]
      );
      if (res.rows.length === 0) return null;
      const r = res.rows[0];
      return {
        id: r.id,
        requesterId: r.requester_id,
        addresseeId: r.addressee_id,
        status: r.status,
        createdAt: new Date(r.created_at),
        updatedAt: new Date(r.updated_at),
      };
    }

    const key = DatabaseStore.makeDmPairKey(userA, userB);
    const f = this.friendships.get(key);
    return f ? { ...f } : null;
  }

  public async upsertFriendRequest(requesterId: string, addresseeId: string): Promise<FriendshipRecord> {
    const existing = await this.getFriendshipBetween(requesterId, addresseeId);
    if (existing) {
      if (existing.status === 'ACCEPTED') {
        const err: any = new Error('You are already friends with this user');
        err.status = 409;
        throw err;
      }
      if (existing.status === 'BLOCKED') {
        const err: any = new Error('Unable to send friend request to this user');
        err.status = 403;
        throw err;
      }
      // Mutual auto-accept: if the other user already sent a pending request to us
      if (existing.requesterId === addresseeId && existing.status === 'PENDING') {
        return this.updateFriendshipStatus(existing.id, 'ACCEPTED');
      }
      return existing;
    }

    if (this.pool) {
      const res = await this.pool.query(
        `INSERT INTO friendships (requester_id, addressee_id, status)
         VALUES ($1, $2, 'PENDING')
         RETURNING id, requester_id, addressee_id, status, created_at, updated_at`,
        [requesterId, addresseeId]
      );
      const r = res.rows[0];
      return {
        id: r.id,
        requesterId: r.requester_id,
        addresseeId: r.addressee_id,
        status: r.status,
        createdAt: new Date(r.created_at),
        updatedAt: new Date(r.updated_at),
      };
    }

    const now = new Date();
    const record: FriendshipRecord = {
      id: crypto.randomUUID(),
      requesterId,
      addresseeId,
      status: 'PENDING',
      createdAt: now,
      updatedAt: now,
    };
    this.friendships.set(DatabaseStore.makeDmPairKey(requesterId, addresseeId), record);
    return { ...record };
  }

  public async updateFriendshipStatus(
    friendshipId: string,
    status: 'ACCEPTED' | 'BLOCKED'
  ): Promise<FriendshipRecord> {
    if (this.pool) {
      const res = await this.pool.query(
        `UPDATE friendships SET status = $1, updated_at = NOW()
         WHERE id = $2
         RETURNING id, requester_id, addressee_id, status, created_at, updated_at`,
        [status, friendshipId]
      );
      const r = res.rows[0];
      return {
        id: r.id,
        requesterId: r.requester_id,
        addresseeId: r.addressee_id,
        status: r.status,
        createdAt: new Date(r.created_at),
        updatedAt: new Date(r.updated_at),
      };
    }

    for (const [key, f] of this.friendships.entries()) {
      if (f.id === friendshipId) {
        f.status = status;
        f.updatedAt = new Date();
        this.friendships.set(key, f);
        return { ...f };
      }
    }
    throw new Error('Friendship not found');
  }

  public async removeFriendship(userA: string, userB: string): Promise<boolean> {
    if (this.pool) {
      const res = await this.pool.query(
        `DELETE FROM friendships
         WHERE (requester_id = $1 AND addressee_id = $2)
            OR (requester_id = $2 AND addressee_id = $1)`,
        [userA, userB]
      );
      return (res.rowCount ?? 0) > 0;
    }

    return this.friendships.delete(DatabaseStore.makeDmPairKey(userA, userB));
  }

  public async listFriendshipsForUser(userId: string): Promise<FriendWithProfile[]> {
    if (this.pool) {
      const res = await this.pool.query(
        `SELECT f.id AS friendship_id, f.requester_id, f.addressee_id, f.status, f.updated_at,
                u.id AS peer_id, u.full_name, u.username
         FROM friendships f
         INNER JOIN users u ON u.id = CASE
           WHEN f.requester_id = $1 THEN f.addressee_id
           ELSE f.requester_id
         END
         WHERE (f.requester_id = $1 OR f.addressee_id = $1)
           AND u.is_active = TRUE
           AND f.status <> 'BLOCKED'
         ORDER BY f.updated_at DESC`,
        [userId]
      );
      return res.rows.map((r) => ({
        friendshipId: r.friendship_id,
        status: r.status,
        direction:
          r.status === 'ACCEPTED'
            ? 'MUTUAL'
            : r.requester_id === userId
            ? 'OUTGOING'
            : 'INCOMING',
        user: {
          id: r.peer_id,
          fullName: r.full_name,
          username: r.username ?? null,
        },
        updatedAt: new Date(r.updated_at),
      }));
    }

    const list: FriendWithProfile[] = [];
    for (const f of this.friendships.values()) {
      if (f.status === 'BLOCKED') continue;
      if (f.requesterId !== userId && f.addresseeId !== userId) continue;
      const peerId = f.requesterId === userId ? f.addresseeId : f.requesterId;
      const peer = this.usersById.get(peerId);
      if (!peer || !peer.isActive) continue;
      list.push({
        friendshipId: f.id,
        status: f.status,
        direction:
          f.status === 'ACCEPTED'
            ? 'MUTUAL'
            : f.requesterId === userId
            ? 'OUTGOING'
            : 'INCOMING',
        user: { id: peer.id, fullName: peer.fullName, username: peer.username ?? null },
        updatedAt: f.updatedAt,
      });
    }
    return list.sort((a, b) => b.updatedAt.getTime() - a.updatedAt.getTime());
  }

  public async areUsersFriends(userA: string, userB: string): Promise<boolean> {
    const f = await this.getFriendshipBetween(userA, userB);
    return f?.status === 'ACCEPTED';
  }

  // --- Chat Message Operations ---

  private mapChatMessageRow(r: any): ChatMessageRecord {
    return {
      id: r.id,
      roomType: r.room_type,
      tripId: r.trip_id,
      strangerTripId: r.stranger_trip_id ?? null,
      dmPairKey: r.dm_pair_key,
      senderId: r.sender_id,
      senderName: r.sender_name,
      senderUsername: r.sender_username ?? null,
      messageType: r.message_type,
      body: CryptoService.decryptMessageBody(r.body),
      createdAt: new Date(r.created_at),
    };
  }

  public async createChatMessage(data: {
    roomType: 'TRIP' | 'DM' | 'STRANGER_TRIP';
    tripId?: string | null;
    strangerTripId?: string | null;
    dmPairKey?: string | null;
    senderId: string;
    messageType?: 'TEXT' | 'SYSTEM' | 'INVITE';
    body: string;
  }): Promise<ChatMessageRecord> {
    const msgType = data.messageType || 'TEXT';
    const encryptedBody = CryptoService.encryptMessageBody(data.body);

    if (this.pool) {
      const res = await this.pool.query(
        `WITH inserted AS (
           INSERT INTO chat_messages (room_type, trip_id, stranger_trip_id, dm_pair_key, sender_id, message_type, body)
           VALUES ($1, $2, $3, $4, $5, $6, $7)
           RETURNING id, room_type, trip_id, stranger_trip_id, dm_pair_key, sender_id, message_type, body, created_at
         )
         SELECT i.*, u.full_name AS sender_name, u.username AS sender_username
         FROM inserted i
         INNER JOIN users u ON u.id = i.sender_id`,
        [
          data.roomType,
          data.tripId ?? null,
          data.strangerTripId ?? null,
          data.dmPairKey ?? null,
          data.senderId,
          msgType,
          encryptedBody,
        ]
      );
      return this.mapChatMessageRow(res.rows[0]);
    }

    const sender = this.usersById.get(data.senderId);
    const storedMsg: ChatMessageRecord = {
      id: crypto.randomUUID(),
      roomType: data.roomType,
      tripId: data.tripId ?? null,
      strangerTripId: data.strangerTripId ?? null,
      dmPairKey: data.dmPairKey ?? null,
      senderId: data.senderId,
      senderName: sender?.fullName || 'Unknown Rider',
      senderUsername: sender?.username ?? null,
      messageType: msgType,
      body: encryptedBody,
      createdAt: new Date(),
    };
    this.chatMessages.push(storedMsg);
    return { ...storedMsg, body: data.body };
  }

  public async getTripMessages(tripId: string, limit: number = 50): Promise<ChatMessageRecord[]> {
    if (this.pool) {
      const res = await this.pool.query(
        `SELECT m.id, m.room_type, m.trip_id, m.stranger_trip_id, m.dm_pair_key, m.sender_id,
                u.full_name AS sender_name, u.username AS sender_username,
                m.message_type, m.body, m.created_at
         FROM chat_messages m
         INNER JOIN users u ON u.id = m.sender_id
         WHERE m.room_type = 'TRIP' AND m.trip_id = $1
         ORDER BY m.created_at DESC
         LIMIT $2`,
        [tripId, limit]
      );
      return res.rows.map((r) => this.mapChatMessageRow(r)).reverse();
    }

    return this.chatMessages
      .filter((m) => m.roomType === 'TRIP' && m.tripId === tripId)
      .slice(-limit)
      .map((m) => ({ ...m, body: CryptoService.decryptMessageBody(m.body) }));
  }

  public async getDmMessages(userA: string, userB: string, limit: number = 50): Promise<ChatMessageRecord[]> {
    const pairKey = DatabaseStore.makeDmPairKey(userA, userB);

    if (this.pool) {
      const res = await this.pool.query(
        `SELECT m.id, m.room_type, m.trip_id, m.stranger_trip_id, m.dm_pair_key, m.sender_id,
                u.full_name AS sender_name, u.username AS sender_username,
                m.message_type, m.body, m.created_at
         FROM chat_messages m
         INNER JOIN users u ON u.id = m.sender_id
         WHERE m.room_type = 'DM' AND m.dm_pair_key = $1
         ORDER BY m.created_at DESC
         LIMIT $2`,
        [pairKey, limit]
      );
      return res.rows.map((r) => this.mapChatMessageRow(r)).reverse();
    }

    return this.chatMessages
      .filter((m) => m.roomType === 'DM' && m.dmPairKey === pairKey)
      .slice(-limit)
      .map((m) => ({ ...m, body: CryptoService.decryptMessageBody(m.body) }));
  }

  public async getStrangerTripMessages(strangerTripId: string, limit: number = 50): Promise<ChatMessageRecord[]> {
    if (this.pool) {
      const res = await this.pool.query(
        `SELECT m.id, m.room_type, m.trip_id, m.stranger_trip_id, m.dm_pair_key, m.sender_id,
                u.full_name AS sender_name, u.username AS sender_username,
                m.message_type, m.body, m.created_at
         FROM chat_messages m
         INNER JOIN users u ON u.id = m.sender_id
         WHERE m.room_type = 'STRANGER_TRIP' AND m.stranger_trip_id = $1
         ORDER BY m.created_at DESC
         LIMIT $2`,
        [strangerTripId, limit]
      );
      return res.rows.map((r) => this.mapChatMessageRow(r)).reverse();
    }

    return this.chatMessages
      .filter((m) => m.roomType === 'STRANGER_TRIP' && m.strangerTripId === strangerTripId)
      .slice(-limit)
      .map((m) => ({ ...m, body: CryptoService.decryptMessageBody(m.body) }));
  }

  // --- Stranger Trip Discovery Operations ---

  private static haversineKm(lat1: number, lng1: number, lat2: number, lng2: number): number {
    const toRad = (deg: number) => (deg * Math.PI) / 180;
    const dLat = toRad(lat2 - lat1);
    const dLng = toRad(lng2 - lng1);
    const a =
      Math.sin(dLat / 2) * Math.sin(dLat / 2) +
      Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) * Math.sin(dLng / 2);
    return 6371 * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  }

  private mapStrangerTripRow(r: any): StrangerTripRecord {
    return {
      id: r.id,
      hostId: r.host_id,
      title: r.title,
      meetName: r.meet_name,
      meetLat: Number(r.meet_lat),
      meetLng: Number(r.meet_lng),
      destName: r.dest_name,
      destLat: Number(r.dest_lat),
      destLng: Number(r.dest_lng),
      departureAt: new Date(r.departure_at),
      maxSeats: Number(r.max_seats),
      vehicleType: r.vehicle_type,
      notes: r.notes ?? null,
      status: r.status,
      createdAt: new Date(r.created_at),
    };
  }

  private mapStrangerTripWithHostRow(r: any): StrangerTripWithHostRecord {
    return {
      ...this.mapStrangerTripRow(r),
      hostName: r.host_name || 'Unknown Rider',
      hostUsername: r.host_username ?? null,
      acceptedCount: Number(r.accepted_count ?? 0),
      myRequestStatus: r.my_request_status ?? null,
      distanceKm: r.distance_km != null ? Math.round(Number(r.distance_km) * 100) / 100 : null,
    };
  }

  public async createStrangerTrip(data: {
    hostId: string;
    title: string;
    meetName: string;
    meetLat: number;
    meetLng: number;
    destName: string;
    destLat: number;
    destLng: number;
    departureAt: Date;
    maxSeats: number;
    vehicleType: StrangerTripVehicleType;
    notes?: string | null;
  }): Promise<StrangerTripWithHostRecord> {
    if (this.pool) {
      const res = await this.pool.query(
        `WITH inserted AS (
           INSERT INTO stranger_trips (
             host_id, title, meet_name, meet_lat, meet_lng,
             dest_name, dest_lat, dest_lng, departure_at,
             max_seats, vehicle_type, notes, status
           )
           VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, 'OPEN')
           RETURNING *
         )
         SELECT i.*, u.full_name AS host_name, u.username AS host_username,
                0::int AS accepted_count, NULL::text AS my_request_status, NULL::float8 AS distance_km
         FROM inserted i
         INNER JOIN users u ON u.id = i.host_id`,
        [
          data.hostId,
          data.title,
          data.meetName,
          data.meetLat,
          data.meetLng,
          data.destName,
          data.destLat,
          data.destLng,
          data.departureAt,
          data.maxSeats,
          data.vehicleType,
          data.notes ?? null,
        ]
      );
      return this.mapStrangerTripWithHostRow(res.rows[0]);
    }

    const record: StrangerTripRecord = {
      id: crypto.randomUUID(),
      hostId: data.hostId,
      title: data.title,
      meetName: data.meetName,
      meetLat: data.meetLat,
      meetLng: data.meetLng,
      destName: data.destName,
      destLat: data.destLat,
      destLng: data.destLng,
      departureAt: data.departureAt,
      maxSeats: data.maxSeats,
      vehicleType: data.vehicleType,
      notes: data.notes ?? null,
      status: 'OPEN',
      createdAt: new Date(),
    };
    this.strangerTrips.set(record.id, record);
    const host = this.usersById.get(data.hostId);
    return {
      ...record,
      hostName: host?.fullName || 'Unknown Rider',
      hostUsername: host?.username ?? null,
      acceptedCount: 0,
      myRequestStatus: null,
      distanceKm: null,
    };
  }

  public async findStrangerTripById(
    strangerTripId: string,
    viewerId?: string
  ): Promise<StrangerTripWithHostRecord | undefined> {
    if (this.pool) {
      const res = await this.pool.query(
        `SELECT st.*, u.full_name AS host_name, u.username AS host_username,
                (SELECT COUNT(*)::int FROM stranger_trip_requests r
                 WHERE r.stranger_trip_id = st.id AND r.status = 'ACCEPTED') AS accepted_count,
                (SELECT r.status FROM stranger_trip_requests r
                 WHERE r.stranger_trip_id = st.id AND r.requester_id = $2
                 LIMIT 1) AS my_request_status,
                NULL::float8 AS distance_km
         FROM stranger_trips st
         INNER JOIN users u ON u.id = st.host_id
         WHERE st.id = $1`,
        [strangerTripId, viewerId ?? null]
      );
      return res.rows.length > 0 ? this.mapStrangerTripWithHostRow(res.rows[0]) : undefined;
    }

    const st = this.strangerTrips.get(strangerTripId);
    if (!st) return undefined;
    const host = this.usersById.get(st.hostId);
    let acceptedCount = 0;
    for (const req of this.strangerTripRequests.values()) {
      if (req.strangerTripId === st.id && req.status === 'ACCEPTED') acceptedCount++;
    }
    const myReq = viewerId ? this.strangerTripRequests.get(`${st.id}:${viewerId}`) : undefined;
    return {
      ...st,
      hostName: host?.fullName || 'Unknown Rider',
      hostUsername: host?.username ?? null,
      acceptedCount,
      myRequestStatus: myReq?.status ?? null,
      distanceKm: null,
    };
  }

  public async listNearbyStrangerTrips(
    viewerId: string,
    lat: number,
    lng: number,
    radiusKm: number,
    datePrefix?: string
  ): Promise<StrangerTripWithHostRecord[]> {
    if (this.pool) {
      const res = await this.pool.query(
        `WITH candidate_trips AS (
           SELECT st.*, u.full_name AS host_name, u.username AS host_username,
                  (SELECT COUNT(*)::int FROM stranger_trip_requests r
                   WHERE r.stranger_trip_id = st.id AND r.status = 'ACCEPTED') AS accepted_count,
                  (SELECT r.status FROM stranger_trip_requests r
                   WHERE r.stranger_trip_id = st.id AND r.requester_id = $1
                   LIMIT 1) AS my_request_status,
                  (6371 * 2 * ASIN(SQRT(
                    POWER(SIN(RADIANS((st.meet_lat - $2) / 2)), 2) +
                    COS(RADIANS($2)) * COS(RADIANS(st.meet_lat)) *
                    POWER(SIN(RADIANS((st.meet_lng - $3) / 2)), 2)
                  ))) AS distance_km
           FROM stranger_trips st
           INNER JOIN users u ON u.id = st.host_id
           WHERE st.status IN ('OPEN', 'FULL', 'STARTED')
             AND st.departure_at >= NOW() - INTERVAL '2 hours'
             AND NOT EXISTS (
               SELECT 1 FROM stranger_trip_requests br
               WHERE br.stranger_trip_id = st.id AND br.requester_id = $1 AND br.status = 'BLOCKED'
             )
             AND NOT EXISTS (
               SELECT 1 FROM friendships f
               WHERE f.status = 'BLOCKED'
                 AND ((f.requester_id = $1 AND f.addressee_id = st.host_id)
                   OR (f.requester_id = st.host_id AND f.addressee_id = $1))
             )
             AND ($5::text IS NULL OR TO_CHAR(st.departure_at AT TIME ZONE 'UTC', 'YYYY-MM-DD') = $5)
         )
         SELECT * FROM candidate_trips
         WHERE distance_km <= $4
         ORDER BY distance_km ASC, departure_at ASC
         LIMIT 100`,
        [viewerId, lat, lng, radiusKm, datePrefix ?? null]
      );
      return res.rows.map((r) => this.mapStrangerTripWithHostRow(r));
    }

    const cutoff = Date.now() - 2 * 60 * 60 * 1000;
    const results: StrangerTripWithHostRecord[] = [];

    for (const st of this.strangerTrips.values()) {
      if (!['OPEN', 'FULL', 'STARTED'].includes(st.status)) continue;
      if (st.departureAt.getTime() < cutoff) continue;

      const myReq = this.strangerTripRequests.get(`${st.id}:${viewerId}`);
      if (myReq?.status === 'BLOCKED') continue;

      const friendship = this.friendships.get(DatabaseStore.makeDmPairKey(viewerId, st.hostId));
      if (friendship?.status === 'BLOCKED') continue;

      if (datePrefix) {
        const isoDay = st.departureAt.toISOString().slice(0, 10);
        if (isoDay !== datePrefix) continue;
      }

      const distanceKm = DatabaseStore.haversineKm(lat, lng, st.meetLat, st.meetLng);
      if (distanceKm > radiusKm) continue;

      const host = this.usersById.get(st.hostId);
      let acceptedCount = 0;
      for (const req of this.strangerTripRequests.values()) {
        if (req.strangerTripId === st.id && req.status === 'ACCEPTED') acceptedCount++;
      }

      results.push({
        ...st,
        hostName: host?.fullName || 'Unknown Rider',
        hostUsername: host?.username ?? null,
        acceptedCount,
        myRequestStatus: myReq?.status ?? null,
        distanceKm: Math.round(distanceKm * 100) / 100,
      });
    }

    return results.sort(
      (a, b) =>
        (a.distanceKm ?? 0) - (b.distanceKm ?? 0) ||
        a.departureAt.getTime() - b.departureAt.getTime()
    );
  }

  public async listMyStrangerTrips(userId: string): Promise<StrangerTripWithHostRecord[]> {
    if (this.pool) {
      const res = await this.pool.query(
        `SELECT DISTINCT st.*, u.full_name AS host_name, u.username AS host_username,
                (SELECT COUNT(*)::int FROM stranger_trip_requests r
                 WHERE r.stranger_trip_id = st.id AND r.status = 'ACCEPTED') AS accepted_count,
                (SELECT r.status FROM stranger_trip_requests r
                 WHERE r.stranger_trip_id = st.id AND r.requester_id = $1
                 LIMIT 1) AS my_request_status,
                NULL::float8 AS distance_km
         FROM stranger_trips st
         INNER JOIN users u ON u.id = st.host_id
         LEFT JOIN stranger_trip_requests req
           ON req.stranger_trip_id = st.id AND req.requester_id = $1
         WHERE st.host_id = $1
            OR (req.id IS NOT NULL AND req.status IN ('PENDING', 'ACCEPTED', 'DECLINED'))
         ORDER BY st.departure_at ASC
         LIMIT 100`,
        [userId]
      );
      return res.rows.map((r) => this.mapStrangerTripWithHostRow(r));
    }

    const results: StrangerTripWithHostRecord[] = [];
    for (const st of this.strangerTrips.values()) {
      const myReq = this.strangerTripRequests.get(`${st.id}:${userId}`);
      const isHost = st.hostId === userId;
      const hasVisibleReq = myReq && myReq.status !== 'BLOCKED';
      if (!isHost && !hasVisibleReq) continue;

      const host = this.usersById.get(st.hostId);
      let acceptedCount = 0;
      for (const req of this.strangerTripRequests.values()) {
        if (req.strangerTripId === st.id && req.status === 'ACCEPTED') acceptedCount++;
      }

      results.push({
        ...st,
        hostName: host?.fullName || 'Unknown Rider',
        hostUsername: host?.username ?? null,
        acceptedCount,
        myRequestStatus: myReq?.status ?? null,
        distanceKm: null,
      });
    }
    return results.sort((a, b) => a.departureAt.getTime() - b.departureAt.getTime());
  }

  public async updateStrangerTripStatus(
    strangerTripId: string,
    status: StrangerTripStatus
  ): Promise<void> {
    if (this.pool) {
      await this.pool.query(
        `UPDATE stranger_trips SET status = $2 WHERE id = $1`,
        [strangerTripId, status]
      );
      return;
    }

    const trip = this.strangerTrips.get(strangerTripId);
    if (trip) {
      trip.status = status;
    }
  }

  public async getStrangerTripRequest(
    strangerTripId: string,
    requesterId: string
  ): Promise<StrangerTripRequestRecord | undefined> {
    if (this.pool) {
      const res = await this.pool.query(
        `SELECT * FROM stranger_trip_requests WHERE stranger_trip_id = $1 AND requester_id = $2`,
        [strangerTripId, requesterId]
      );
      if (res.rows.length === 0) return undefined;
      const r = res.rows[0];
      return {
        id: r.id,
        strangerTripId: r.stranger_trip_id,
        requesterId: r.requester_id,
        note: r.note ?? null,
        status: r.status,
        createdAt: new Date(r.created_at),
        updatedAt: new Date(r.updated_at),
      };
    }

    return this.strangerTripRequests.get(`${strangerTripId}:${requesterId}`);
  }

  public async upsertStrangerTripRequest(
    strangerTripId: string,
    requesterId: string,
    note?: string | null
  ): Promise<StrangerTripRequestRecord> {
    if (this.pool) {
      const res = await this.pool.query(
        `INSERT INTO stranger_trip_requests (stranger_trip_id, requester_id, note, status, updated_at)
         VALUES ($1, $2, $3, 'PENDING', NOW())
         ON CONFLICT (stranger_trip_id, requester_id)
         DO UPDATE SET note = COALESCE($3, stranger_trip_requests.note),
                       status = CASE WHEN stranger_trip_requests.status = 'DECLINED' THEN 'PENDING' ELSE stranger_trip_requests.status END,
                       updated_at = NOW()
         RETURNING *`,
        [strangerTripId, requesterId, note ?? null]
      );
      const r = res.rows[0];
      return {
        id: r.id,
        strangerTripId: r.stranger_trip_id,
        requesterId: r.requester_id,
        note: r.note ?? null,
        status: r.status,
        createdAt: new Date(r.created_at),
        updatedAt: new Date(r.updated_at),
      };
    }

    const key = `${strangerTripId}:${requesterId}`;
    const existing = this.strangerTripRequests.get(key);
    if (existing) {
      existing.note = note ?? existing.note;
      if (existing.status === 'DECLINED') existing.status = 'PENDING';
      existing.updatedAt = new Date();
      return existing;
    }

    const created: StrangerTripRequestRecord = {
      id: crypto.randomUUID(),
      strangerTripId,
      requesterId,
      note: note ?? null,
      status: 'PENDING',
      createdAt: new Date(),
      updatedAt: new Date(),
    };
    this.strangerTripRequests.set(key, created);
    return created;
  }

  public async listStrangerTripRequests(
    strangerTripId: string
  ): Promise<StrangerTripRequestWithUserRecord[]> {
    if (this.pool) {
      const res = await this.pool.query(
        `SELECT r.*, u.full_name AS requester_name, u.username AS requester_username
         FROM stranger_trip_requests r
         INNER JOIN users u ON u.id = r.requester_id
         WHERE r.stranger_trip_id = $1
         ORDER BY CASE r.status WHEN 'PENDING' THEN 0 WHEN 'ACCEPTED' THEN 1 WHEN 'DECLINED' THEN 2 ELSE 3 END, r.created_at ASC`,
        [strangerTripId]
      );
      return res.rows.map((r) => ({
        id: r.id,
        strangerTripId: r.stranger_trip_id,
        requesterId: r.requester_id,
        note: r.note ?? null,
        status: r.status,
        createdAt: new Date(r.created_at),
        updatedAt: new Date(r.updated_at),
        requesterName: r.requester_name,
        requesterUsername: r.requester_username ?? null,
      }));
    }

    const list: StrangerTripRequestWithUserRecord[] = [];
    for (const req of this.strangerTripRequests.values()) {
      if (req.strangerTripId !== strangerTripId) continue;
      const user = this.usersById.get(req.requesterId);
      list.push({
        ...req,
        requesterName: user?.fullName || 'Unknown Rider',
        requesterUsername: user?.username ?? null,
      });
    }
    const order: Record<StrangerTripRequestStatus, number> = {
      PENDING: 0,
      ACCEPTED: 1,
      DECLINED: 2,
      BLOCKED: 3,
    };
    return list.sort((a, b) => order[a.status] - order[b.status] || a.createdAt.getTime() - b.createdAt.getTime());
  }

  public async updateStrangerTripRequestStatus(
    strangerTripId: string,
    requesterId: string,
    status: StrangerTripRequestStatus
  ): Promise<StrangerTripRequestRecord | undefined> {
    if (this.pool) {
      const res = await this.pool.query(
        `UPDATE stranger_trip_requests
         SET status = $3, updated_at = NOW()
         WHERE stranger_trip_id = $1 AND requester_id = $2
         RETURNING *`,
        [strangerTripId, requesterId, status]
      );
      if (res.rows.length === 0) return undefined;
      const r = res.rows[0];
      return {
        id: r.id,
        strangerTripId: r.stranger_trip_id,
        requesterId: r.requester_id,
        note: r.note ?? null,
        status: r.status,
        createdAt: new Date(r.created_at),
        updatedAt: new Date(r.updated_at),
      };
    }

    const key = `${strangerTripId}:${requesterId}`;
    const existing = this.strangerTripRequests.get(key);
    if (!existing) return undefined;
    existing.status = status;
    existing.updatedAt = new Date();
    return existing;
  }

  public async isStrangerTripParticipant(strangerTripId: string, userId: string): Promise<boolean> {
    if (this.pool) {
      const res = await this.pool.query(
        `SELECT 1 FROM stranger_trips st
         WHERE st.id = $1
           AND (
             st.host_id = $2
             OR EXISTS (
               SELECT 1 FROM stranger_trip_requests r
               WHERE r.stranger_trip_id = st.id AND r.requester_id = $2 AND r.status = 'ACCEPTED'
             )
           )
         LIMIT 1`,
        [strangerTripId, userId]
      );
      return res.rows.length > 0;
    }

    const trip = this.strangerTrips.get(strangerTripId);
    if (!trip) return false;
    if (trip.hostId === userId) return true;
    const req = this.strangerTripRequests.get(`${strangerTripId}:${userId}`);
    return req?.status === 'ACCEPTED';
  }

  public async createStrangerTripReport(
    strangerTripId: string,
    reporterId: string,
    reason: string
  ): Promise<StrangerTripReportRecord> {
    if (this.pool) {
      const res = await this.pool.query(
        `INSERT INTO stranger_trip_reports (stranger_trip_id, reporter_id, reason)
         VALUES ($1, $2, $3)
         RETURNING *`,
        [strangerTripId, reporterId, reason]
      );
      const r = res.rows[0];
      return {
        id: r.id,
        strangerTripId: r.stranger_trip_id,
        reporterId: r.reporter_id,
        reason: r.reason,
        createdAt: new Date(r.created_at),
      };
    }

    const report: StrangerTripReportRecord = {
      id: crypto.randomUUID(),
      strangerTripId,
      reporterId,
      reason,
      createdAt: new Date(),
    };
    this.strangerTripReports.push(report);
    return report;
  }

  public async clearAll(): Promise<void> {
    if (this.pool) {
      try {
        await this.pool.query(`
          TRUNCATE TABLE
            users,
            refresh_tokens,
            otps,
            login_attempts,
            consumed_verification_tokens,
            otp_requests,
            trip_members,
            trips,
            friendships,
            chat_messages,
            stranger_trip_reports,
            stranger_trip_requests,
            stranger_trips,
            breadcrumbs
          CASCADE;
        `);
      } catch (err) {
        console.error('[PostgreSQL TRUNCATE Failed]:', err);
      }
    }

    this.usersByPhone.clear();
    this.usersById.clear();
    this.refreshTokens.clear();
    this.otps.clear();
    this.loginAttempts.clear();
    this.consumedVerificationTokens.clear();
    this.otpRequestsByPhone.clear();
    this.breadcrumbs = [];
    this.tripsById.clear();
    this.tripMembers.clear();
    this.friendships.clear();
    this.chatMessages = [];
    this.strangerTrips.clear();
    this.strangerTripRequests.clear();
    this.strangerTripReports = [];
  }

  public async close(): Promise<void> {
    if (this.pool) {
      await this.pool.end();
      this.pool = null;
    }
  }
}

// Global Singleton Database Store
export const db = new DatabaseStore();
