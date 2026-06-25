import http from '@ohos.net.http';
import cryptoFramework from '@ohos.security.cryptoFramework';
import util from '@ohos.util';

export interface ApiConfig {
  endpoint: string;
  projectId: string;
  accessKeyId: string;
  secretAccessKey: string;
}

export interface ApiState {
  lastError: string;
  lastQueryAt: number;
}

export interface DeviceDetail {
  device_id: string;
  device_name?: string;
  status?: string;
  online_status?: number;
  connection_status?: string;
  last_online_time?: string;
}

export interface PropertyValueObject {
  value: string | number | boolean;
  timestamp?: string;
}

export type PropertyEntry = PropertyValueObject | string | number | boolean;

export interface DeviceServiceProperties {
  service_id?: string;
  properties?: Record<string, PropertyEntry>;
  event_time?: string;
}

export interface DevicePropertiesResponse {
  device_id?: string;
  service_id?: string;
  properties?: Record<string, PropertyEntry>;
  services?: DeviceServiceProperties[];
}

export class IoTDAApiService {
  private endpoint: string = '';
  private projectId: string = '';
  private ak: string = '';
  private sk: string = '';
  private state: ApiState = {
    lastError: '',
    lastQueryAt: 0
  };

  configure(config: ApiConfig): void {
    this.endpoint = config.endpoint;
    this.projectId = config.projectId;
    this.ak = config.accessKeyId;
    this.sk = config.secretAccessKey;
  }

  async queryDevice(deviceId: string): Promise<DeviceDetail | null> {
    const path = `/v5/iot/${this.projectId}/devices/${deviceId}`;
    return this.getJson<DeviceDetail>(path);
  }

  async queryDeviceProperties(deviceId: string): Promise<DevicePropertiesResponse | null> {
    const path = `/v5/iot/${this.projectId}/devices/${deviceId}/properties`;
    return this.getJson<DevicePropertiesResponse>(path);
  }

  getState(): ApiState {
    return {
      lastError: this.state.lastError,
      lastQueryAt: this.state.lastQueryAt
    };
  }

  private async getJson<T>(path: string): Promise<T | null> {
    try {
      const method = 'GET';
      const url = `https://${this.endpoint}${path}`;
      const sdkDate = this.formatSdkDate(new Date());
      const headers: Record<string, string> = {
        'X-Sdk-Content-Sha256': 'UNSIGNED-PAYLOAD',
        'X-Sdk-Date': sdkDate,
        'Content-Type': 'application/json',
        'Host': this.endpoint,
        'X-Project-Id': this.projectId
      };

      headers['Authorization'] = await this.signRequest(method, path, headers, sdkDate);

      const httpRequest = http.createHttp();
      const response = await httpRequest.request(url, {
        method: http.RequestMethod.GET,
        header: headers,
        connectTimeout: 15000,
        readTimeout: 15000
      });
      httpRequest.destroy();

      if (response.responseCode !== 200) {
        this.state.lastError = `api request failed: ${response.responseCode}`;
        return null;
      }

      const result = JSON.parse(response.result as string) as T;
      this.state.lastQueryAt = Date.now();
      this.state.lastError = '';
      return result;
    } catch (error) {
      this.state.lastError = this.describeError(error);
      return null;
    }
  }

  private async signRequest(
    method: string,
    path: string,
    headers: Record<string, string>,
    sdkDate: string
  ): Promise<string> {
    const canonicalHeaders = this.buildCanonicalHeaders(headers);
    const signedHeaders = 'content-type;host;x-project-id;x-sdk-content-sha256;x-sdk-date';
    const canonicalRequest = [
      method,
      path,
      '',
      canonicalHeaders,
      signedHeaders,
      'UNSIGNED-PAYLOAD'
    ].join('\n');

    const canonicalRequestHash = await this.sha256Hex(canonicalRequest);
    const stringToSign = ['SDK-HMAC-SHA256', sdkDate, canonicalRequestHash].join('\n');
    const signature = await this.hmacSha256Hex(this.sk, stringToSign);
    return `SDK-HMAC-SHA256 Credential=${this.ak},SignedHeaders=${signedHeaders},Signature=${signature}`;
  }

  private buildCanonicalHeaders(headers: Record<string, string>): string {
    const sortedKeys = Object.keys(headers).sort((a: string, b: string) => a.localeCompare(b));
    return sortedKeys
      .map((key: string) => `${key.toLowerCase()}:${headers[key].trim()}`)
      .join('\n');
  }

  private formatSdkDate(date: Date): string {
    const pad = (value: number): string => value.toString().padStart(2, '0');
    return `${date.getUTCFullYear()}${pad(date.getUTCMonth() + 1)}${pad(date.getUTCDate())}T` +
      `${pad(date.getUTCHours())}${pad(date.getUTCMinutes())}${pad(date.getUTCSeconds())}Z`;
  }

  private async sha256Hex(data: string): Promise<string> {
    const encoder = new util.TextEncoder();
    const inputData = encoder.encodeInto(data);
    const md = cryptoFramework.createMd('SHA256');
    await md.update({ data: inputData });
    const result = await md.digest();
    return Array.from(result.data)
      .map((value: number) => value.toString(16).padStart(2, '0'))
      .join('');
  }

  private async hmacSha256Hex(key: string, data: string): Promise<string> {
    const encoder = new util.TextEncoder();
    const keyData = encoder.encodeInto(key);
    const inputData = encoder.encodeInto(data);
    const mac = cryptoFramework.createMac('HMAC|SHA256');
    const symKey = await this.generateSymKey(keyData);
    await mac.init(symKey);
    await mac.update({ data: inputData });
    const result = await mac.doFinal();
    return Array.from(result.data)
      .map((value: number) => value.toString(16).padStart(2, '0'))
      .join('');
  }

  private async generateSymKey(keyData: Uint8Array): Promise<cryptoFramework.SymKey> {
    const keyBlob: cryptoFramework.DataBlob = { data: keyData };
    const generator = cryptoFramework.createSymKeyGenerator('HMAC|SHA256');
    return generator.convertKey(keyBlob);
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
}
