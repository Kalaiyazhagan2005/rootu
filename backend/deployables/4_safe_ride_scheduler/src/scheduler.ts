import { config } from '../../../shared/src/config/env';
import { safeRideService } from '../../../shared/src/services/safe_ride.service';

export class SafeRideScheduler {
  private timer: NodeJS.Timeout | null = null;
  private isTicking = false;

  constructor(
    private readonly intervalMs: number = config.safeRide.schedulerTickMs,
    private readonly reminderGraceMinutes: number = config.safeRide.reminderGraceMinutes
  ) {}

  public start(): void {
    if (this.timer) return;
    this.timer = setInterval(() => {
      void this.tick();
    }, this.intervalMs);
    this.timer.unref?.();
    console.log(
      `[SafeRideScheduler] Running every ${this.intervalMs}ms (grace=${this.reminderGraceMinutes}m)`
    );
  }

  public stop(): void {
    if (this.timer) {
      clearInterval(this.timer);
      this.timer = null;
    }
  }

  public async tick(now: Date = new Date()): Promise<{
    remindersSent: number;
    escalationsTriggered: number;
  }> {
    if (this.isTicking) {
      return { remindersSent: 0, escalationsTriggered: 0 };
    }
    this.isTicking = true;
    try {
      return await safeRideService.processDueSessions(now, this.reminderGraceMinutes);
    } catch (err) {
      console.error('[SafeRideScheduler Tick Error]:', err);
      return { remindersSent: 0, escalationsTriggered: 0 };
    } finally {
      this.isTicking = false;
    }
  }
}

export const safeRideScheduler = new SafeRideScheduler();

if (require.main === module) {
  safeRideScheduler.start();
}

