export type MetricType = 'heartRate' | 'spo2';
export type DataSource = 'local' | 'cloud';

export interface HealthData {
  heartRate: number;
  spo2: number;
  timestamp: number;
  dataSource: DataSource;
}

export interface MetricPoint {
  timestamp: number;
  value: number;
}

export interface MetricStats {
  max: number;
  min: number;
  avg: number;
}

export function getMetricLabel(metricType: MetricType): string {
  switch (metricType) {
    case 'heartRate':
      return '\u5fc3\u7387';
    case 'spo2':
      return '\u8840\u6c27';
    default:
      return '';
  }
}

export function getMetricUnit(metricType: MetricType): string {
  switch (metricType) {
    case 'heartRate':
      return 'bpm';
    case 'spo2':
      return '%';
    default:
      return '';
  }
}

export function getMetricValue(data: HealthData, metricType: MetricType): number {
  switch (metricType) {
    case 'heartRate':
      return data.heartRate;
    case 'spo2':
      return data.spo2;
    default:
      return 0;
  }
}

export function formatMetricValue(metricType: MetricType, value: number): string {
  return Math.round(value).toString();
}

export class HealthDataFactory {
  static fromJson(payload: string, dataSource: DataSource = 'local'): HealthData {
    const raw = JSON.parse(payload) as Partial<HealthData>;
    return {
      heartRate: raw.heartRate ?? 0,
      spo2: raw.spo2 ?? 0,
      timestamp: raw.timestamp ?? Date.now(),
      dataSource
    };
  }

  static createInitial(): HealthData {
    return {
      heartRate: 72,
      spo2: 98,
      timestamp: Date.now(),
      dataSource: 'local'
    };
  }
}
