import { HealthData } from '../model/HealthData';

export interface MqttConfig {
  username: string;
  password: string;
  clientId: string;
  hostname: string;
  port: number;
  protocol: 'MQTT' | 'MQTTS';
  qos: 0 | 1;
  keepAlive: number;
  deviceId: string;
}

export interface BasicServiceProperties {
  HR: number;
  Spo2: number;
  E: number;
}

export interface BasicService {
  service_id: 'basic';
  properties: BasicServiceProperties;
}

export interface PropertyReportPayload {
  services: BasicService[];
}

export interface PublishResult {
  success: boolean;
  topic: string;
  message: string;
}

export type MessageListener = (payload: string) => void;

export class HuaweiCloudMQTTMock {
  private timerId: number = -1;
  private listeners: MessageListener[] = [];
  private connected: boolean = false;
  private config?: MqttConfig;

  connect(config: MqttConfig): Promise<boolean> {
    const ok = !!(
      config.username &&
      config.password &&
      config.clientId &&
      config.hostname &&
      config.port > 0 &&
      config.deviceId &&
      config.keepAlive > 0
    );

    this.config = config;
    this.connected = ok;
    return Promise.resolve(ok);
  }

  subscribe(topic: string): void {
    if (!this.connected || !topic) {
      return;
    }

    if (this.timerId > 0) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }

    this.timerId = setInterval(() => {
      const payload = this.createMockPayload();
      this.listeners.forEach((listener: MessageListener) => listener(payload));
    }, 5000);
  }

  reportProperties(data: HealthData, ecgValue: number): Promise<PublishResult> {
    if (!this.connected || !this.config) {
      const result: PublishResult = { success: false, topic: '', message: '\u004d\u0051\u0054\u0054\u0020\u672a\u8fde\u63a5' };
      return Promise.resolve(result);
    }

    const topic = `/v1/devices/${this.config.deviceId}/sys/properties/report`;
    const payload: PropertyReportPayload = {
      services: [
        {
          service_id: 'basic',
          properties: {
            HR: Math.round(data.heartRate),
            Spo2: Math.round(data.spo2),
            E: Number(ecgValue.toFixed(2))
          }
        }
      ]
    };

    const _json = JSON.stringify(payload);
    const result: PublishResult = { success: true, topic, message: '\u4e0a\u62a5\u6210\u529f' };
    return Promise.resolve(result);
  }

  onMessage(listener: MessageListener): void {
    this.listeners.push(listener);
  }

  disconnect(): void {
    this.connected = false;
    this.listeners = [];
    this.config = undefined;
    if (this.timerId > 0) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }
  }

  private createMockPayload(): string {
    const data: HealthData = {
      heartRate: this.randomInt(65, 108),
      spo2: this.randomInt(92, 100),
      timestamp: Date.now()
    };
    return JSON.stringify(data);
  }

  private randomInt(min: number, max: number): number {
    return Math.floor(Math.random() * (max - min + 1)) + min;
  }
}
