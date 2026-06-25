import { HealthData, HealthDataFactory, MetricPoint, MetricStats, MetricType, getMetricValue } from '../model/HealthData';

export type HealthDataListener = (data: HealthData) => void;

const KEEP_WINDOW_MS: number = 24 * 60 * 60 * 1000;

class HealthDataRepository {
  private history: HealthData[] = [];
  private listeners: Set<HealthDataListener> = new Set<HealthDataListener>();

  constructor() {
    const initial = HealthDataFactory.createInitial();
    this.history = [initial];
  }

  add(data: HealthData): void {
    this.history.push(data);
    this.trimHistory();
    this.listeners.forEach((listener: HealthDataListener) => listener(data));
  }

  subscribe(listener: HealthDataListener): () => void {
    this.listeners.add(listener);
    const latest = this.getLatest();
    if (latest) {
      listener(latest);
    }
    return () => {
      this.listeners.delete(listener);
    };
  }

  getLatest(): HealthData {
    return this.history[this.history.length - 1];
  }

  getPoints(metricType: MetricType, windowMs: number): MetricPoint[] {
    const begin = Date.now() - windowMs;
    return this.history
      .filter((item: HealthData) => item.timestamp >= begin)
      .map((item: HealthData) => {
        const point: MetricPoint = {
          timestamp: item.timestamp,
          value: getMetricValue(item, metricType)
        };
        return point;
      });
  }

  getStats(metricType: MetricType, windowMs: number): MetricStats {
    const points = this.getPoints(metricType, windowMs);
    if (points.length === 0) {
      const emptyStats: MetricStats = { max: 0, min: 0, avg: 0 };
      return emptyStats;
    }

    let sum = 0;
    let max = points[0].value;
    let min = points[0].value;
    points.forEach((point: MetricPoint) => {
      sum += point.value;
      if (point.value > max) {
        max = point.value;
      }
      if (point.value < min) {
        min = point.value;
      }
    });

    const stats: MetricStats = {
      max,
      min,
      avg: sum / points.length
    };
    return stats;
  }

  private trimHistory(): void {
    const begin = Date.now() - KEEP_WINDOW_MS;
    this.history = this.history.filter((item: HealthData) => item.timestamp >= begin);
  }
}

export const healthDataRepository = new HealthDataRepository();
