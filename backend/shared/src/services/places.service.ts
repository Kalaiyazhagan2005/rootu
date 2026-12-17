import Redis from 'ioredis';
import { config } from '../config/env';
import { resilientTelecomRequest } from './sms_provider';

export interface PlaceCandidate {
  displayName: string;
  shortName: string;
  latitude: number;
  longitude: number;
  placeType: string;
  score: number;
}

export type ExternalPlaceFetcher = (
  query: string,
  lat?: number,
  lng?: number
) => Promise<PlaceCandidate[]>;

const INDIA_ABBREVIATIONS: Record<string, string> = {
  omr: 'old mahabalipuram road',
  ecr: 'east coast road',
  gst: 'grand southern trunk road',
  tnagar: 't nagar',
  blr: 'bengaluru',
  chn: 'chennai',
  hyd: 'hyderabad',
  cbe: 'coimbatore',
  mdu: 'madurai',
  pondy: 'puducherry',
};

const PLACE_TYPE_WEIGHTS: Record<string, number> = {
  city: 130,
  town: 110,
  administrative: 95,
  municipality: 90,
  suburb: 65,
  neighbourhood: 55,
  station: 55,
  railway: 55,
  bus_station: 50,
  bus_stop: 40,
  fuel: 40,
  junction: 45,
  village: 25,
  hamlet: 15,
};

export class PlacesService {
  private memoryCache = new Map<string, { expiresAt: number; data: PlaceCandidate[] }>();
  private reverseCache = new Map<string, { expiresAt: number; label: string | null }>();
  private redisClient: Redis | null = null;
  private redisUnavailable = false;
  private customFetcher: ExternalPlaceFetcher | null = null;

  public setFetcherForTesting(fetcher: ExternalPlaceFetcher | null): void {
    this.customFetcher = fetcher;
    this.memoryCache.clear();
  }

  public clearCache(): void {
    this.memoryCache.clear();
    this.reverseCache.clear();
  }

  private getRedis(): Redis | null {
    if (process.env.NODE_ENV === 'test' || this.redisUnavailable || !config.redis.url) {
      return null;
    }
    if (this.redisClient) return this.redisClient;
    try {
      this.redisClient = new Redis(config.redis.url, {
        lazyConnect: true,
        maxRetriesPerRequest: 1,
        retryStrategy: () => null,
        enableOfflineQueue: false,
      });
      this.redisClient.on('error', () => {
        this.redisUnavailable = true;
      });
      return this.redisClient;
    } catch {
      this.redisUnavailable = true;
      return null;
    }
  }

  public static normalizeQuery(raw: string): string {
    const tokens = raw
      .trim()
      .toLowerCase()
      .split(/\s+/)
      .map((tok) => INDIA_ABBREVIATIONS[tok] || tok);

    let q = tokens.join(' ');
    if (q.startsWith('th')) q = 't' + q.slice(2);
    q = q.replace(/dh/g, 'd').replace(/zh/g, 'l').replace(/oo/g, 'u').replace(/ee/g, 'i');
    return q;
  }

  private static haversineKm(lat1: number, lng1: number, lat2: number, lng2: number): number {
    const toRad = (d: number) => (d * Math.PI) / 180;
    const dLat = toRad(lat2 - lat1);
    const dLng = toRad(lng2 - lng1);
    const a =
      Math.sin(dLat / 2) ** 2 +
      Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) ** 2;
    return 6371 * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  }

  private static scoreCandidate(
    placeType: string,
    importance: number,
    lat: number,
    lng: number,
    shortName: string,
    query: string,
    userLat?: number,
    userLng?: number
  ): number {
    const typeScore = PLACE_TYPE_WEIGHTS[placeType.toLowerCase()] ?? 20;
    const prominenceScore = Math.min(Math.max(importance, 0), 1) * 90;
    let distBonus = 0;
    if (userLat != null && userLng != null) {
      const distKm = PlacesService.haversineKm(userLat, userLng, lat, lng);
      distBonus = 65 / (1 + distKm / 90);
    }

    const qLower = query.toLowerCase();
    const sLower = shortName.toLowerCase();
    let matchBonus = 0;
    if (sLower === qLower) matchBonus = 50;
    else if (sLower.startsWith(qLower)) matchBonus = 35;
    else if (sLower.includes(qLower)) matchBonus = 20;

    return Math.round((typeScore + prominenceScore + distBonus + matchBonus) * 100) / 100;
  }

  private buildCacheKey(query: string, lat?: number, lng?: number): string {
    const gridLat = lat != null ? lat.toFixed(1) : 'any';
    const gridLng = lng != null ? lng.toFixed(1) : 'any';
    return `rootu:places:v1:${query.toLowerCase()}:${gridLat}:${gridLng}`;
  }

  public async searchPlaces(
    rawQuery: string,
    lat?: number,
    lng?: number,
    limit: number = 8
  ): Promise<{ cached: boolean; results: PlaceCandidate[] }> {
    const normalized = PlacesService.normalizeQuery(rawQuery);
    const cacheKey = this.buildCacheKey(normalized, lat, lng);
    const now = Date.now();

    const memHit = this.memoryCache.get(cacheKey);
    if (memHit && memHit.expiresAt > now) {
      return { cached: true, results: memHit.data.slice(0, limit) };
    }

    const redis = this.getRedis();
    if (redis) {
      try {
        if (redis.status === 'wait') await redis.connect();
        if (redis.status === 'ready') {
          const cachedJson = await redis.get(cacheKey);
          if (cachedJson) {
            const parsed = JSON.parse(cachedJson) as PlaceCandidate[];
            this.memoryCache.set(cacheKey, { expiresAt: now + 3600 * 1000, data: parsed });
            return { cached: true, results: parsed.slice(0, limit) };
          }
        }
      } catch {
        // Ignore Redis miss
      }
    }

    let candidates: PlaceCandidate[];
    if (this.customFetcher) {
      candidates = await this.customFetcher(normalized, lat, lng);
    } else {
      const queries = Array.from(new Set([rawQuery.trim(), normalized]));
      const tasks = queries.flatMap((q) => [
        this.fetchNominatim(q, lat, lng),
        this.fetchPhoton(q, lat, lng),
      ]);
      const batches = await Promise.all(tasks);
      const dedup = new Map<string, PlaceCandidate>();
      for (const list of batches) {
        for (const item of list) {
          const coordKey = `${item.latitude.toFixed(3)}:${item.longitude.toFixed(3)}:${item.shortName.toLowerCase()}`;
          const prev = dedup.get(coordKey);
          if (!prev || item.score > prev.score) {
            dedup.set(coordKey, item);
          }
        }
      }
      candidates = Array.from(dedup.values()).sort((a, b) => b.score - a.score);
    }

    const top = candidates.slice(0, 15);
    if (this.memoryCache.size > 500) {
      const firstKey = this.memoryCache.keys().next().value;
      if (firstKey) this.memoryCache.delete(firstKey);
    }
    this.memoryCache.set(cacheKey, { expiresAt: now + 24 * 3600 * 1000, data: top });

    if (redis && redis.status === 'ready') {
      try {
        await redis.set(cacheKey, JSON.stringify(top), 'EX', 86400);
      } catch {
        // Non-fatal
      }
    }

    return { cached: false, results: top.slice(0, limit) };
  }

  private async fetchNominatim(q: string, userLat?: number, userLng?: number): Promise<PlaceCandidate[]> {
    let viewbox = '';
    if (userLat != null && userLng != null) {
      const minLat = Math.max(8, Math.min(37, userLat - 2.5));
      const maxLat = Math.max(8, Math.min(37, userLat + 2.5));
      const minLng = Math.max(68, Math.min(97, userLng - 2.5));
      const maxLng = Math.max(68, Math.min(97, userLng + 2.5));
      viewbox = `&viewbox=${minLng},${maxLat},${maxLng},${minLat}&bounded=0`;
    }
    const url = `https://nominatim.openstreetmap.org/search?q=${encodeURIComponent(q)}&countrycodes=in${viewbox}&format=json&addressdetails=1&limit=8`;
    try {
      const res = await resilientTelecomRequest(
        url,
        {
          method: 'GET',
          headers: { 'User-Agent': 'RootUBackend/1.0 (contact@rootu.app)' },
          timeoutMs: 3500,
          maxRetries: 0,
        },
        'Nominatim'
      );
      if (!res.ok) return [];
      const rows = await res.json<any[]>();
      return rows.map((item) => {
        const lat = Number(item.lat);
        const lng = Number(item.lon);
        const displayName = String(item.display_name || '');
        const shortName = displayName.split(',')[0].trim() || displayName;
        const placeType = String(item.type || 'place').toLowerCase();
        const importance = Number(item.importance ?? 0.2);
        return {
          displayName,
          shortName,
          latitude: lat,
          longitude: lng,
          placeType,
          score: PlacesService.scoreCandidate(
            placeType,
            importance,
            lat,
            lng,
            shortName,
            q,
            userLat,
            userLng
          ),
        };
      });
    } catch {
      return [];
    }
  }

  private async fetchPhoton(q: string, userLat?: number, userLng?: number): Promise<PlaceCandidate[]> {
    const locParam = userLat != null && userLng != null ? `&lat=${userLat}&lon=${userLng}` : '';
    const url = `https://photon.komoot.io/api/?q=${encodeURIComponent(q)}${locParam}&limit=6&bbox=68.1,6.7,97.4,35.5`;
    try {
      const res = await resilientTelecomRequest(
        url,
        {
          method: 'GET',
          headers: { 'User-Agent': 'RootUBackend/1.0 (contact@rootu.app)' },
          timeoutMs: 3500,
          maxRetries: 0,
        },
        'Photon'
      );
      if (!res.ok) return [];
      const json = await res.json<{ features?: any[] }>();
      const features = json.features || [];
      const out: PlaceCandidate[] = [];
      for (const f of features) {
        const coords = f.geometry?.coordinates;
        if (!Array.isArray(coords) || coords.length < 2) continue;
        const lng = Number(coords[0]);
        const lat = Number(coords[1]);
        const props = f.properties || {};
        const name = String(props.name || '');
        const city = String(props.city || props.county || '');
        const state = String(props.state || '');
        const placeType = String(props.type || props.osm_value || 'place').toLowerCase();
        const displayName = [name, city !== name ? city : '', state, 'India']
          .filter(Boolean)
          .join(', ');
        const shortName = name || displayName.split(',')[0].trim();
        out.push({
          displayName,
          shortName,
          latitude: lat,
          longitude: lng,
          placeType,
          score: PlacesService.scoreCandidate(
            placeType,
            0.35,
            lat,
            lng,
            shortName,
            q,
            userLat,
            userLng
          ),
        });
      }
      return out;
    } catch {
      return [];
    }
  }

  public async reverseGeocode(lat: number, lng: number): Promise<string | null> {
    const key = `${lat.toFixed(4)}:${lng.toFixed(4)}`;
    const now = Date.now();
    const cached = this.reverseCache.get(key);
    if (cached && cached.expiresAt > now) {
      return cached.label;
    }

    const url = `https://nominatim.openstreetmap.org/reverse?lat=${lat}&lon=${lng}&format=json`;
    try {
      const res = await resilientTelecomRequest(
        url,
        {
          method: 'GET',
          headers: { 'User-Agent': 'RootUBackend/1.0 (contact@rootu.app)' },
          timeoutMs: 3500,
          maxRetries: 0,
        },
        'NominatimReverse'
      );
      if (!res.ok) return null;
      const data = await res.json<any>();
      const addr = data?.address;
      let label: string | null = null;
      if (addr) {
        const local =
          addr.village || addr.hamlet || addr.suburb || addr.town || addr.city || addr.road || '';
        const district = addr.county || addr.state_district || '';
        label = local && district ? `${local}, ${district}` : local || district || null;
      }
      if (!label && data?.display_name) {
        label = String(data.display_name).split(',').slice(0, 2).join(',').trim();
      }
      this.reverseCache.set(key, { expiresAt: now + 3600 * 1000, label });
      return label;
    } catch {
      return null;
    }
  }

  public async close(): Promise<void> {
    if (this.redisClient) {
      try {
        await this.redisClient.quit();
      } catch {
        this.redisClient.disconnect();
      }
      this.redisClient = null;
    }
  }
}

export const placesService = new PlacesService();

