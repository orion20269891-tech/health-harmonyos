import { EcgPacket, EcgStartCommand, EcgStartResponse } from '../ecg/EcgModels';

interface DeviceHeartbeat {
  connected: boolean;
  updatedAt: number;
}

export class DeviceManager {
  static isDeviceConnected(): Promise<boolean> {
    const heartbeat: DeviceHeartbeat = {
      connected: true,
      updatedAt: Date.now()
    };
    return Promise.resolve(heartbeat.connected);
  }
}

export class EcgNetworkManager {
  static sendCommand(command: EcgStartCommand): Promise<EcgStartResponse> {
    if (command.cmd !== 'ECG_START') {
      const failed: EcgStartResponse = { success: false, reason: 'unsupported command' };
      return Promise.resolve(failed);
    }
    const ok: EcgStartResponse = { success: true, reason: 'ok' };
    return Promise.resolve(ok);
  }

  static fetchSingleEcgPacket(durationSec: number): Promise<EcgPacket> {
    const sampleRate = 200;
    const total = durationSec * sampleRate;
    const points: number[] = [];

    for (let i = 0; i < total; i++) {
      const t = i / sampleRate;
      const base = 1.6 + 0.12 * Math.sin(2 * Math.PI * 1.2 * t);
      const rPulse = EcgNetworkManager.makeRPulse(t);
      const noise = (Math.random() - 0.5) * 0.04;
      const v = Math.max(0, Math.min(3.3, base + rPulse + noise));
      points.push(Number(v.toFixed(3)));
    }

    const packet: EcgPacket = {
      type: 'ECG_DATA',
      sampleRate,
      durationSec,
      points,
      timestamp: Date.now()
    };
    return Promise.resolve(packet);
  }

  private static makeRPulse(t: number): number {
    const cycle = 0.86;
    const phase = t % cycle;
    if (phase > 0.08 && phase < 0.1) {
      return 1.15;
    }
    if (phase > 0.06 && phase <= 0.08) {
      return 0.55;
    }
    if (phase >= 0.1 && phase < 0.13) {
      return -0.15;
    }
    return 0;
  }
}
