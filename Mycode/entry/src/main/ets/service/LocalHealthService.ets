import { HealthData } from '../model/HealthData';

export type LocalDataListener = (data: HealthData) => void;

export class LocalHealthService {
  private timerId: number = -1;
  private listeners: Set<LocalDataListener> = new Set<LocalDataListener>();

  // 保存上一次的数据值，用于平滑变化
  private lastHeartRate: number = 72;
  private lastSpo2: number = 98;

  // 数据边界约束
  private readonly heartRateMin: number = 60;
  private readonly heartRateMax: number = 100;
  private readonly spo2Min: number = 94;
  private readonly spo2Max: number = 100;

  // 变化幅度限制
  private readonly heartRateDelta: number = 3;
  private readonly spo2Delta: number = 1;

  start(): void {
    if (this.timerId > 0) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }

    console.info('[LocalHealth] 服务启动，初始数据: 心率=' + this.lastHeartRate + ' bpm, 血氧=' + this.lastSpo2 + '%');

    this.timerId = setInterval(() => {
      // 基于上一次值进行小幅度变化
      const heartRateChange = this.randomInt(-this.heartRateDelta, this.heartRateDelta);
      const spo2Change = this.randomInt(-this.spo2Delta, this.spo2Delta);

      // 计算新值并约束在边界范围内
      let newHeartRate = this.lastHeartRate + heartRateChange;
      let newSpo2 = this.lastSpo2 + spo2Change;

      // 边界检查
      newHeartRate = Math.max(this.heartRateMin, Math.min(this.heartRateMax, newHeartRate));
      newSpo2 = Math.max(this.spo2Min, Math.min(this.spo2Max, newSpo2));

      // 更新保存的值
      this.lastHeartRate = newHeartRate;
      this.lastSpo2 = newSpo2;

      const data: HealthData = {
        heartRate: newHeartRate,
        spo2: newSpo2,
        timestamp: Date.now(),
        dataSource: 'local'
      };

      // 输出日志信息
      const timeStr = new Date(data.timestamp).toLocaleTimeString();
      console.info(`[LocalHealth] ${timeStr} 虚拟数据更新: 心率=${data.heartRate} bpm (变化${heartRateChange >= 0 ? '+' : ''}${heartRateChange}), 血氧=${data.spo2}% (变化${spo2Change >= 0 ? '+' : ''}${spo2Change})`);

      this.listeners.forEach((listener: LocalDataListener) => listener(data));
    }, 5000);
  }

  subscribe(listener: LocalDataListener): () => void {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  }

  stop(): void {
    if (this.timerId > 0) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }
    this.listeners.clear();
    console.info('[LocalHealth] 服务已停止');
  }

  private randomInt(min: number, max: number): number {
    return Math.floor(Math.random() * (max - min + 1)) + min;
  }
}
