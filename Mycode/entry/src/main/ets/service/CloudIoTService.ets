import deviceInfo from '@ohos.deviceInfo';
import {
  MqttAsync,
  MqttClient,
  MqttConnectOptions,
  MqttMessage,
  MqttResponse,
  MqttSubscribeOptions,
  MQTT_SSL_VERSION
} from '@ohos/mqtt';
import { HealthData } from '../model/HealthData';
import {
  ApiConfig,
  DeviceDetail,
  DevicePropertiesResponse,
  DeviceServiceProperties,
  IoTDAApiService,
  PropertyEntry,
  PropertyValueObject
} from './IoTDAApiService';

export type TransportMode = 'mqtt' | 'api';
export type RuntimeMode = 'auto' | 'mqtt' | 'api';

export interface AppIotConfig {
  endpoint: string;
  port: number;
  clientId: string;
  accessKey: string;
  accessCode: string;
  subscribeTopic: string;
  keepAlive: number;
  qos: 0 | 1;
  deviceId: string;
  projectId: string;
  accessKeyId: string;
  secretAccessKey: string;
  runtimeMode?: RuntimeMode;
  instanceId?: string;
  enableServerCertAuth?: boolean;
  verifyServerHost?: boolean;
  connectTimeoutSeconds?: number;
  createClientTimeoutMs?: number;
  apiPollIntervalMs?: number;
}

export interface CloudState {
  endpoint: string;
  connected: boolean;
  authenticated: boolean;
  lastPullAt: number;
  lastError: string;
  authMode: string;
  transportMode: TransportMode;
}

export interface AppTopicData {
  HR?: number;
  Spo2?: number;
  E?: number;
}

export interface AppTopicPayload {
  serviceId: string;
  data: AppTopicData;
}

export type CloudListener = (data: HealthData) => void;

interface RuntimeFingerprint {
  manufacture: string;
  brand: string;
  productModel: string;
  softwareModel: string;
  deviceType: string;
  abiList: string;
}

export class CloudIoTService {
  private state: CloudState = {
    endpoint: '',
    connected: false,
    authenticated: false,
    lastPullAt: 0,
    lastError: '',
    authMode: 'without instanceId',
    transportMode: 'mqtt'
  };

  private listeners: Set<CloudListener> = new Set<CloudListener>();
  private mqttClient?: MqttClient;
  private config?: AppIotConfig;
  private apiService: IoTDAApiService = new IoTDAApiService();
  private apiPollTimer: number = -1;
  private fallbackReason: string = '';

  async authenticate(config: AppIotConfig): Promise<boolean> {
    const valid = !!(
      config.endpoint &&
      config.port > 0 &&
      config.clientId &&
      config.accessKey &&
      config.accessCode &&
      config.subscribeTopic &&
      config.deviceId &&
      config.projectId &&
      config.accessKeyId &&
      config.secretAccessKey
    );

    this.config = config;
    this.state = {
      endpoint: `${config.endpoint}:${config.port}`,
      connected: false,
      authenticated: false,
      lastPullAt: this.state.lastPullAt,
      lastError: valid ? '' : 'cloud config missing',
      authMode: config.instanceId ? 'with instanceId' : 'without instanceId',
      transportMode: 'mqtt'
    };
    this.fallbackReason = '';

    if (!valid) {
      return false;
    }

    await this.stopApiPolling();
    await this.releaseClient();

    if (this.shouldFallbackToApi(config)) {
      return this.authenticateWithApiFallback(config, 'simulator forced api');
    }

    try {
      return await this.authenticateWithMqtt(config);
    } catch (error) {
      const reason = this.describeError(error);
      if (this.canFallbackToApi(config, reason)) {
        return this.authenticateWithApiFallback(config, reason);
      }
      this.state.connected = false;
      this.state.authenticated = false;
      this.state.transportMode = 'mqtt';
      this.state.lastError = reason;
      return false;
    }
  }

  async subscribeOrPull(): Promise<boolean> {
    if (!this.config) {
      this.state.lastError = 'not configured';
      return false;
    }

    if (this.state.transportMode === 'api') {
      this.startApiPolling(this.config);
      return true;
    }

    if (!this.state.authenticated || !this.mqttClient) {
      this.state.lastError = 'not authenticated';
      return false;
    }

    try {
      console.info(`[MQTT] subscribe topic=${this.config.subscribeTopic} qos=${this.config.qos}`);
      const response = await this.mqttClient.subscribe({
        topic: this.config.subscribeTopic,
        qos: this.config.qos
      } as MqttSubscribeOptions);
      console.info(`[MQTT] subscribe response code=${response.code} errorCode=${response.errorCode} reasonCode=${response.reasonCode} message=${response.message}`);

      if (response.code !== 0) {
        this.state.lastError = this.describeResponse('subscribe failed', response);
        return false;
      }

      this.state.lastError = '';
      return true;
    } catch (error) {
      this.state.lastError = this.describeError(error);
      return false;
    }
  }

  parseCloudMessage(payload: string): HealthData | null {
    try {
      const raw = JSON.parse(payload) as AppTopicPayload;
      return this.parseCloudPayload(raw);
    } catch (_err) {
      this.state.lastError = 'invalid cloud payload json';
      return null;
    }
  }

  parseCloudPayload(payload: AppTopicPayload): HealthData | null {
    if (!payload || payload.serviceId !== 's1') {
      this.state.lastError = 'invalid serviceId';
      return null;
    }

    const hasHeartRate = typeof payload.data?.HR === 'number';
    const hasSpo2 = typeof payload.data?.Spo2 === 'number';
    if (!hasHeartRate || !hasSpo2) {
      this.state.lastError = 'missing HR or Spo2';
      return null;
    }

    const data: HealthData = {
      heartRate: payload.data.HR as number,
      spo2: payload.data.Spo2 as number,
      timestamp: Date.now(),
      dataSource: 'cloud'
    };
    return data;
  }

  onCloudData(listener: CloudListener): () => void {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  }

  getConnectionState(): CloudState {
    return this.state;
  }

  async disconnect(): Promise<void> {
    await this.stopApiPolling();
    await this.releaseClient();
    this.state = {
      endpoint: this.state.endpoint,
      connected: false,
      authenticated: false,
      lastPullAt: this.state.lastPullAt,
      lastError: '',
      authMode: this.state.authMode,
      transportMode: this.state.transportMode
    };
  }

  private async authenticateWithMqtt(config: AppIotConfig): Promise<boolean> {
    const client = await this.connectWithMqttClient(config);
    this.mqttClient = client;
    this.installCallbacks(client);
    this.state.connected = true;
    this.state.authenticated = true;
    this.state.transportMode = 'mqtt';
    this.state.lastError = '';
    return true;
  }

  private async authenticateWithApiFallback(config: AppIotConfig, reason: string): Promise<boolean> {
    const apiConfig: ApiConfig = {
      endpoint: config.endpoint,
      projectId: config.projectId,
      accessKeyId: config.accessKeyId,
      secretAccessKey: config.secretAccessKey
    };

    this.apiService.configure(apiConfig);
    this.fallbackReason = reason;
    this.state.transportMode = 'api';
    this.state.authMode = 'api-aksk';
    this.state.lastError = reason;

    const ok = await this.pollApiOnce(config);
    if (!ok) {
      this.state.connected = false;
      this.state.authenticated = false;
      return false;
    }

    this.state.authenticated = true;
    if (!this.state.lastError) {
      this.state.lastError = reason;
    }
    return true;
  }

  private shouldFallbackToApi(config: AppIotConfig): boolean {
    if (config.runtimeMode === 'api') {
      return true;
    }
    if (config.runtimeMode === 'mqtt') {
      return false;
    }

    const fingerprint = this.getRuntimeFingerprint();
    const text = `${fingerprint.manufacture}|${fingerprint.brand}|${fingerprint.productModel}|${fingerprint.softwareModel}|${fingerprint.deviceType}|${fingerprint.abiList}`.toLowerCase();
    console.info(`[CLOUD] runtime fingerprint: ${text}`);
    return text.includes('emulator') ||
      text.includes('simulator') ||
      text.includes('sdk') ||
      text.includes('generic') ||
      text.includes('x86') ||
      text.includes('x86_64');
  }

  private canFallbackToApi(config: AppIotConfig, reason: string): boolean {
    if (config.runtimeMode === 'mqtt') {
      return false;
    }
    const lowerReason = reason.toLowerCase();
    return lowerReason.includes('mqtt create timeout') || lowerReason.includes('simulator') || lowerReason.includes('create');
  }

  private buildUsername(config: AppIotConfig): string {
    const parts: string[] = [
      `accessKey=${config.accessKey}`,
      `timestamp=${Date.now()}`
    ];

    if (config.instanceId) {
      parts.push(`instanceId=${config.instanceId}`);
    }

    return parts.join('|');
  }

  private buildBrokerUrl(config: AppIotConfig): string {
    return `ssl://${config.endpoint}:${config.port}`;
  }

  private async connectWithMqttClient(config: AppIotConfig): Promise<MqttClient> {
    const brokerUrl = this.buildBrokerUrl(config);
    const username = this.buildUsername(config);
    console.info(`[MQTT] broker=${brokerUrl}`);
    console.info(`[MQTT] username=${username}`);
    console.info(`[MQTT] authMode=${config.instanceId ? 'with instanceId' : 'without instanceId'}`);
    console.info('[MQTT] creating native mqtt client');

    const client = await this.withTimeout(
      MqttAsync.createMqttAsync({
        url: brokerUrl,
        clientId: config.clientId,
        persistenceType: 1,
        MQTTVersion: 4
      }),
      config.createClientTimeoutMs ?? 4000,
      'mqtt create timeout'
    );
    console.info('[MQTT] native mqtt client created');

    const connectOptions: MqttConnectOptions = {
      cleanSession: true,
      connectTimeout: config.connectTimeoutSeconds ?? 30,
      keepAliveInterval: config.keepAlive,
      MQTTVersion: 4,
      userName: username,
      password: config.accessCode,
      sslOptions: {
        enableServerCertAuth: config.enableServerCertAuth ?? false,
        verify: config.verifyServerHost ?? false,
        sslVersion: MQTT_SSL_VERSION.MQTT_SSL_VERSION_TLS_1_2
      }
    };
    console.info(`[MQTT] connect start timeout=${connectOptions.connectTimeout}s keepAlive=${config.keepAlive}s`);

    const response = await this.withTimeout(
      client.connect(connectOptions),
      ((config.connectTimeoutSeconds ?? 30) + 5) * 1000,
      'mqtt connect timeout'
    );
    console.info(`[MQTT] connect response code=${response.code} errorCode=${response.errorCode} reasonCode=${response.reasonCode} message=${response.message}`);
    if (response.code !== 0) {
      await client.destroy();
      throw new Error(this.describeResponse('connect failed', response));
    }

    return client;
  }

  private installCallbacks(client: MqttClient): void {
    client.connectLost((_err: Error, response: MqttResponse) => {
      console.error(`[MQTT] connectLost code=${response.code} errorCode=${response.errorCode} reasonCode=${response.reasonCode} message=${response.message}`);
      this.state.connected = false;
      this.state.authenticated = false;
      this.state.lastError = this.describeResponse('connection lost', response);
    });

    client.messageArrived((_err: Error, message: MqttMessage) => {
      console.info(`[MQTT] message arrived topic=${message.topic}`);
      const payload = message.payload ?? '';
      if (!payload) {
        return;
      }

      const parsed = this.parseCloudMessage(payload);
      if (!parsed) {
        return;
      }

      this.state.lastPullAt = Date.now();
      this.state.lastError = '';
      this.listeners.forEach((listener: CloudListener) => listener(parsed));
    });
  }

  private async pollApiOnce(config: AppIotConfig): Promise<boolean> {
    const device = await this.apiService.queryDevice(config.deviceId);
    if (!device) {
      this.state.lastError = this.apiService.getState().lastError || this.fallbackReason;
      return false;
    }

    this.state.connected = this.isDeviceOnline(device);
    this.state.authenticated = true;

    const properties = await this.apiService.queryDeviceProperties(config.deviceId);
    if (!properties) {
      this.state.lastError = this.apiService.getState().lastError || this.fallbackReason;
      return true;
    }

    const data = this.parseApiProperties(properties);
    this.state.lastPullAt = Date.now();
    this.state.lastError = this.fallbackReason || '';
    if (data) {
      this.listeners.forEach((listener: CloudListener) => listener(data));
    }
    return true;
  }

  private startApiPolling(config: AppIotConfig): void {
    if (this.apiPollTimer > 0) {
      return;
    }

    const intervalMs = config.apiPollIntervalMs ?? 12000;
    this.apiPollTimer = setInterval(() => {
      void this.pollApiOnce(config);
    }, intervalMs);
  }

  private async stopApiPolling(): Promise<void> {
    if (this.apiPollTimer > 0) {
      clearInterval(this.apiPollTimer);
      this.apiPollTimer = -1;
    }
  }

  private parseApiProperties(response: DevicePropertiesResponse): HealthData | null {
    const propertyMap = this.extractPropertyMap(response);
    if (!propertyMap) {
      return null;
    }

    const heartRate = this.readNumericProperty(propertyMap, ['HR', 'heartRate']);
    const spo2 = this.readNumericProperty(propertyMap, ['Spo2', 'spo2', 'bloodOxygen']);
    if (heartRate === null || spo2 === null) {
      return null;
    }

    const data: HealthData = {
      heartRate,
      spo2,
      timestamp: Date.now(),
      dataSource: 'cloud'
    };
    return data;
  }

  private extractPropertyMap(response: DevicePropertiesResponse): Record<string, PropertyEntry> | null {
    if (response.properties) {
      return response.properties;
    }

    const services = response.services;
    if (services && services.length > 0) {
      for (let i = 0; i < services.length; i++) {
        const service = services[i] as DeviceServiceProperties;
        if (service.properties) {
          return service.properties;
        }
      }
    }

    return null;
  }

  private readNumericProperty(propertyMap: Record<string, PropertyEntry>, keys: string[]): number | null {
    const availableKeys = Object.keys(propertyMap);
    for (let i = 0; i < keys.length; i++) {
      const key = keys[i];
      if (availableKeys.indexOf(key) < 0) {
        continue;
      }
      const value = this.unwrapPropertyValue(propertyMap[key]);
      const numberValue = Number(value);
      if (!Number.isNaN(numberValue)) {
        return numberValue;
      }
    }
    return null;
  }

  private unwrapPropertyValue(entry: PropertyEntry): string | number | boolean {
    if (typeof entry === 'string' || typeof entry === 'number' || typeof entry === 'boolean') {
      return entry;
    }

    const objectEntry = entry as PropertyValueObject;
    if (typeof objectEntry.value === 'string' || typeof objectEntry.value === 'number' || typeof objectEntry.value === 'boolean') {
      return objectEntry.value;
    }

    return '';
  }

  private isDeviceOnline(device: DeviceDetail): boolean {
    if (typeof device.online_status === 'number') {
      return device.online_status === 1;
    }
    return device.status === 'ONLINE';
  }

  private getRuntimeFingerprint(): RuntimeFingerprint {
    const fingerprint: RuntimeFingerprint = {
      manufacture: deviceInfo.manufacture,
      brand: deviceInfo.brand,
      productModel: deviceInfo.productModel,
      softwareModel: deviceInfo.softwareModel,
      deviceType: deviceInfo.deviceType,
      abiList: deviceInfo.abiList
    };
    return fingerprint;
  }

  private describeResponse(prefix: string, response: MqttResponse): string {
    return `${prefix}: code=${response.code} errorCode=${response.errorCode} reasonCode=${response.reasonCode} message=${response.message}`;
  }

  private describeError(error: Object): string {
    const err = error as Error;
    if (err && err.message) {
      return err.message;
    }
    try {
      return JSON.stringify(error);
    } catch (_stringifyError) {
      return String(error);
    }
  }

  private async releaseClient(): Promise<void> {
    if (!this.mqttClient) {
      return;
    }

    const client = this.mqttClient;
    this.mqttClient = undefined;

    try {
      const connected = await client.isConnected();
      if (connected) {
        await client.disconnect();
      }
    } catch (_disconnectError) {
    }

    try {
      await client.destroy();
    } catch (_destroyError) {
    }
  }

  private withTimeout<T>(promise: Promise<T>, timeoutMs: number, message: string): Promise<T> {
    return new Promise<T>((resolve: (value: T) => void, reject: (reason?: Object) => void) => {
      const timer = setTimeout(() => {
        reject(new Error(`${message} after ${timeoutMs}ms`));
      }, timeoutMs);

      promise.then((value: T) => {
        clearTimeout(timer);
        resolve(value);
      }).catch((error: Object) => {
        clearTimeout(timer);
        reject(error);
      });
    });
  }
}
