import { APP_LIMITS } from '../common/HealthConstants';
import { HealthData } from '../model/HealthData';

export type AlarmLevel = 'none' | 'warning';

export interface AlarmState {
  isActive: boolean;
  level: AlarmLevel;
  reasons: string[];
  message: string;
  triggeredAt: number;
  shouldPlaySound: boolean;
}

export class AlarmMonitor {
  static evaluate(data: HealthData): AlarmState {
    const reasons: string[] = [];

    if (data.heartRate > APP_LIMITS.heartRateHigh) {
      reasons.push(`\u5fc3\u7387\u504f\u9ad8\uff1a${Math.round(data.heartRate)} bpm`);
    }

    if (data.spo2 < APP_LIMITS.spo2Low) {
      reasons.push(`\u8840\u6c27\u504f\u4f4e\uff1a${Math.round(data.spo2)}%`);
    }

    const active = reasons.length > 0;
    return {
      isActive: active,
      level: active ? 'warning' : 'none',
      reasons,
      message: active ? `\u68c0\u6d4b\u5230${reasons.length}\u9879\u5f02\u5e38\uff0c\u8bf7\u53ca\u65f6\u5173\u6ce8\u8001\u4eba\u72b6\u6001\u3002` : '\u5065\u5eb7\u6570\u636e\u6b63\u5e38',
      triggeredAt: Date.now(),
      shouldPlaySound: active
    };
  }

  static isHeartRateAlert(data: HealthData): boolean {
    return data.heartRate > APP_LIMITS.heartRateHigh;
  }

  static isSpo2Alert(data: HealthData): boolean {
    return data.spo2 < APP_LIMITS.spo2Low;
  }
}

export const NormalAlarmState: AlarmState = {
  isActive: false,
  level: 'none',
  reasons: [],
  message: '\u5065\u5eb7\u6570\u636e\u6b63\u5e38',
  triggeredAt: 0,
  shouldPlaySound: false
};
