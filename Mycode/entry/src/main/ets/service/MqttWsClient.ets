/**
 * 纯ArkTS MQTT-over-WebSocket 客户端
 * 使用 HarmonyOS 原生 WebSocket API，无需依赖 @ohos/mqtt 的 native 库
 *
 * 支持 MQTT v3.1.1 协议：
 * - CONNECT/CONNACK（连接认证）
 * - SUBSCRIBE/SUBACK（订阅Topic）
 * - PUBLISH（发布消息）
 * - PINGREQ/PINGRESP（心跳保活）
 * - DISCONNECT（断开连接）
 */

import { webSocket } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';

// ==================== 类型定义 ====================

export interface MqttWsConfig {
  url: string;
  clientId: string;
  username: string;
  password: string;
  keepAliveSeconds?: number;
}

export interface MqttWsConnectResult {
  code: number;
  message: string;
}

export interface MqttWsMessage {
  topic: string;
  payload: string;
}

export interface MqttWsSubscribeOptions {
  topic: string;
  qos: number;
}

export interface MqttWsPublishOptions {
  topic: string;
  qos: number;
  payload: string;
}

export interface RemainingLengthResult {
  length: number;
  consumed: number;
}

// ==================== MQTT 协议常量 ====================

class MqttMsgType {
  static readonly CONNECT: number = 1;
  static readonly CONNACK: number = 2;
  static readonly PUBLISH: number = 3;
  static readonly SUBSCRIBE: number = 8;
  static readonly SUBACK: number = 9;
  static readonly PINGREQ: number = 12;
  static readonly PINGRESP: number = 13;
  static readonly DISCONNECT: number = 14;
}

// CONNACK 返回码含义
class ConnackMessage {
  static getMessage(code: number): string {
    switch (code) {
      case 0: return 'Accepted';
      case 1: return 'Unacceptable protocol version';
      case 2: return 'Identifier rejected';
      case 3: return 'Server unavailable';
      case 4: return 'Bad username or password';
      case 5: return 'Not authorized';
      default: return 'Unknown code ' + code;
    }
  }
}

// ==================== Packet 构建 ====================

function encodeRemainingLength(length: number): Uint8Array {
  const bytes: number[] = [];
  let x: number = length;
  do {
    let b: number = x % 128;
    x = Math.floor(x / 128);
    if (x > 0) {
      b = b | 0x80;
    }
    bytes.push(b);
  } while (x > 0);
  return new Uint8Array(bytes);
}

function decodeRemainingLength(data: Uint8Array, offset: number): RemainingLengthResult {
  let multiplier: number = 1;
  let value: number = 0;
  let consumed: number = 0;
  let encodedByte: number = 0;
  do {
    if (offset + consumed >= data.length) {
      const result: RemainingLengthResult = { length: 0, consumed: 0 };
      return result;
    }
    encodedByte = data[offset + consumed];
    value += (encodedByte & 0x7F) * multiplier;
    multiplier *= 128;
    consumed++;
    if (multiplier > 128 * 128 * 128) {
      const result: RemainingLengthResult = { length: 0, consumed: 0 };
      return result;
    }
  } while ((encodedByte & 0x80) !== 0);
  const result: RemainingLengthResult = { length: value, consumed: consumed };
  return result;
}

function encodeMqttString(str: string): Uint8Array {
  const encoder: util.TextEncoder = new util.TextEncoder();
  const utf8: Uint8Array = encoder.encodeInto(str);
  const result: Uint8Array = new Uint8Array(2 + utf8.length);
  result[0] = (utf8.length >> 8) & 0xFF;
  result[1] = utf8.length & 0xFF;
  result.set(utf8, 2);
  return result;
}

function stringToUtf8Array(str: string): Uint8Array {
  const encoder: util.TextEncoder = new util.TextEncoder();
  return encoder.encodeInto(str);
}

function utf8ArrayToString(data: Uint8Array): string {
  const decoder: util.TextDecoder = util.TextDecoder.create('utf-8');
  const decodeOpts: util.DecodeToStringOptions = { stream: false };
  return decoder.decodeToString(data, decodeOpts);
}

function buildConnectPacket(config: MqttWsConfig): Uint8Array {
  const clientIdBytes: Uint8Array = encodeMqttString(config.clientId);
  const usernameBytes: Uint8Array = encodeMqttString(config.username);
  const passwordBytes: Uint8Array = encodeMqttString(config.password);

  const protocolName: Uint8Array = encodeMqttString('MQTT');
  const protocolLevel: number = 0x04;
  const connectFlags: number = 0xC2;
  const keepAlive: number = config.keepAliveSeconds ?? 60;

  const remainingLength: number =
    protocolName.length + 1 + 1 + 2 + clientIdBytes.length + usernameBytes.length + passwordBytes.length;

  const remainingLengthBytes: Uint8Array = encodeRemainingLength(remainingLength);

  const result: Uint8Array = new Uint8Array(1 + remainingLengthBytes.length + remainingLength);
  let offset: number = 0;
  result[offset] = MqttMsgType.CONNECT << 4;
  offset = offset + 1;
  result.set(remainingLengthBytes, offset);
  offset = offset + remainingLengthBytes.length;
  result.set(protocolName, offset);
  offset = offset + protocolName.length;
  result[offset] = protocolLevel;
  offset = offset + 1;
  result[offset] = connectFlags;
  offset = offset + 1;
  result[offset] = (keepAlive >> 8) & 0xFF;
  offset = offset + 1;
  result[offset] = keepAlive & 0xFF;
  offset = offset + 1;
  result.set(clientIdBytes, offset);
  offset = offset + clientIdBytes.length;
  result.set(usernameBytes, offset);
  offset = offset + usernameBytes.length;
  result.set(passwordBytes, offset);

  return result;
}

function buildSubscribePacket(topic: string, qos: number, packetId: number): Uint8Array {
  const topicBytes: Uint8Array = encodeMqttString(topic);
  const remainingLength: number = 2 + topicBytes.length + 1;

  const remainingLengthBytes: Uint8Array = encodeRemainingLength(remainingLength);
  const result: Uint8Array = new Uint8Array(1 + remainingLengthBytes.length + remainingLength);
  let offset: number = 0;
  result[offset] = (MqttMsgType.SUBSCRIBE << 4) | 0x02;
  offset = offset + 1;
  result.set(remainingLengthBytes, offset);
  offset = offset + remainingLengthBytes.length;
  result[offset] = (packetId >> 8) & 0xFF;
  offset = offset + 1;
  result[offset] = packetId & 0xFF;
  offset = offset + 1;
  result.set(topicBytes, offset);
  offset = offset + topicBytes.length;
  result[offset] = qos & 0x03;

  return result;
}

function buildPublishPacket(topic: string, payload: string, qos: number): Uint8Array {
  const topicBytes: Uint8Array = encodeMqttString(topic);
  const payloadBytes: Uint8Array = stringToUtf8Array(payload);
  const remainingLength: number = topicBytes.length + payloadBytes.length;

  const remainingLengthBytes: Uint8Array = encodeRemainingLength(remainingLength);
  const result: Uint8Array = new Uint8Array(1 + remainingLengthBytes.length + remainingLength);
  let offset: number = 0;
  result[offset] = (MqttMsgType.PUBLISH << 4) | ((qos & 0x03) << 1);
  offset = offset + 1;
  result.set(remainingLengthBytes, offset);
  offset = offset + remainingLengthBytes.length;
  result.set(topicBytes, offset);
  offset = offset + topicBytes.length;
  result.set(payloadBytes, offset);

  return result;
}

function buildPingReqPacket(): Uint8Array {
  const bytes: number[] = [];
  bytes[0] = MqttMsgType.PINGREQ << 4;
  bytes[1] = 0x00;
  return new Uint8Array(bytes);
}

function buildDisconnectPacket(): Uint8Array {
  const bytes: number[] = [];
  bytes[0] = MqttMsgType.DISCONNECT << 4;
  bytes[1] = 0x00;
  return new Uint8Array(bytes);
}

// ==================== MQTT 客户端 ====================

export class MqttWsClient {
  private ws: webSocket.WebSocket | null = null;
  private config: MqttWsConfig | null = null;
  private connected: boolean = false;
  private authenticated: boolean = false;
  private packetId: number = 1;
  private pingTimer: number = -1;
  private onMessageArrived: ((err: Error, msg: MqttWsMessage) => void) | null = null;
  private onConnectLost: ((err: Error, resp: MqttWsConnectResult) => void) | null = null;

  // ============ 公开API ============

  async connect(config: MqttWsConfig): Promise<MqttWsConnectResult> {
    this.config = config;

    try {
      console.info('[MQTT-WS] 正在连接: ' + config.url);

      // 1. 创建并连接 WebSocket
      this.ws = webSocket.createWebSocket();

      // 注册事件
      this.ws.on('error', (err: Error) => {
        console.error('[MQTT-WS] WebSocket error: ' + JSON.stringify(err));
        this.connected = false;
        this.authenticated = false;
      });

      this.ws.on('close', (_err: Error, value: webSocket.CloseResult) => {
        const code: number = value ? value.code : -1;
        const reason: string = value ? value.reason : 'closed';
        console.info('[MQTT-WS] WebSocket closed: code=' + code + ', reason=' + reason);
        this.connected = false;
        this.authenticated = false;
        this.stopPing();
        if (this.onConnectLost) {
          const result: MqttWsConnectResult = { code: code, message: reason };
          this.onConnectLost(new Error('connection closed'), result);
        }
      });

      // 2. 建立WebSocket连接 — 竞态修复：close/open 事件可能几乎同时到达
      let handshakeResolved: boolean = false;
      const handshakePromise: Promise<boolean> = new Promise<boolean>((resolve: Function, reject: Function) => {
        if (!this.ws) {
          reject(new Error('WebSocket instance is null'));
          return;
        }
        // open 事件 → 握手成功
        this.ws.on('open', (_err: Error, _value: Object) => {
          if (!handshakeResolved) {
            handshakeResolved = true;
            console.info('[MQTT-WS] WebSocket open');
            resolve(true);
          }
        });
        // close 事件 → 服务端拒绝连接，需要 reject 而不是沉默
        this.ws.on('close', (_err: Error, value: webSocket.CloseResult) => {
          if (!handshakeResolved) {
            handshakeResolved = true;
            const closeCode: number = value ? value.code : -1;
            const closeReason: string = value ? value.reason : '';
            reject(new Error('服务端关闭连接: code=' + closeCode + ' reason=' + closeReason));
          }
        });
        // error 事件 → 连接异常
        this.ws.on('error', (err: Error) => {
          if (!handshakeResolved) {
            handshakeResolved = true;
            reject(new Error('WebSocket error: ' + JSON.stringify(err)));
          }
        });
      });

      // connect() 返回 Promise<boolean>
      // MQTT over WebSocket 不需要子协议声明，直接使用标准 WebSocket 连接
      if (this.ws) {
        await this.ws.connect(config.url);
      }

      // 等待握手完成（open 成功 / close 失败）
      await handshakePromise;
      this.connected = true;
      console.info('[MQTT-WS] WebSocket 连接建立成功');

      // 3. 发MQTT CONNECT包
      const connectPacket: Uint8Array = buildConnectPacket(config);
      await this.wsSend(connectPacket);
      console.info('[MQTT-WS] MQTT CONNECT 包已发送');

      // 4. 等待CONNACK
      const connackData: Uint8Array | null = await this.waitForPacket(MqttMsgType.CONNACK);
      if (!connackData || connackData.length < 4) {
        const failResult: MqttWsConnectResult = { code: -1, message: 'No CONNACK received' };
        return failResult;
      }

      const returnCode: number = connackData[3];
      const message: string = ConnackMessage.getMessage(returnCode);
      console.info('[MQTT-WS] CONNACK: code=' + returnCode + ', msg=' + message);

      if (returnCode === 0) {
        this.authenticated = true;
        this.startMessageListener();
        this.startPing();
        const okResult: MqttWsConnectResult = { code: 0, message: 'Connected' };
        return okResult;
      } else {
        const errResult: MqttWsConnectResult = { code: returnCode, message: message };
        return errResult;
      }
    } catch (e) {
      const err: Error = e as Error;
      const errMsg: string = err.message ?? String(e);
      console.error('[MQTT-WS] 连接异常: ' + errMsg);
      console.error('[MQTT-WS] 异常详情: ' + JSON.stringify(e));
      this.connected = false;
      this.authenticated = false;
      const failResult: MqttWsConnectResult = { code: -1, message: errMsg };
      return failResult;
    }
  }

  async subscribe(opts: MqttWsSubscribeOptions): Promise<void> {
    if (!this.authenticated || !this.ws) {
      throw new Error('not connected');
    }

    const pid: number = this.nextPacketId();
    const packet: Uint8Array = buildSubscribePacket(opts.topic, opts.qos, pid);
    await this.wsSend(packet);
    console.info('[MQTT-WS] SUBSCRIBE sent: topic=' + opts.topic + ', pid=' + pid);

    const suback: number | null = await this.waitForSuback(pid);
    if (suback !== null) {
      console.info('[MQTT-WS] SUBACK received: pid=' + pid + ', code=' + suback);
    }
  }

  async publish(opts: MqttWsPublishOptions): Promise<void> {
    if (!this.authenticated || !this.ws) {
      throw new Error('not connected');
    }

    const packet: Uint8Array = buildPublishPacket(opts.topic, opts.payload, opts.qos);
    await this.wsSend(packet);
    console.info('[MQTT-WS] PUBLISH sent: topic=' + opts.topic);
  }

  messageArrived(callback: (err: Error, msg: MqttWsMessage) => void): void {
    this.onMessageArrived = callback;
  }

  connectLost(callback: (err: Error, resp: MqttWsConnectResult) => void): void {
    this.onConnectLost = callback;
  }

  async disconnect(): Promise<void> {
    this.stopPing();
    if (this.ws && this.connected) {
      try {
        const packet: Uint8Array = buildDisconnectPacket();
        await this.wsSend(packet);
      } catch (_e) {
        // ignore
      }
    }
    this.authenticated = false;
    this.connected = false;
    this.closeWs();
  }

  async destroy(): Promise<void> {
    await this.disconnect();
    this.onMessageArrived = null;
    this.onConnectLost = null;
  }

  // ============ 内部方法 ============

  private closeWs(): void {
    if (this.ws) {
      try {
        this.ws.close();
      } catch (_e) {
        // ignore
      }
      this.ws = null;
    }
  }

  private wsSend(data: Uint8Array): Promise<void> {
    return new Promise<void>((resolve: Function, reject: Function) => {
      if (!this.ws) {
        reject(new Error('WebSocket not connected'));
        return;
      }
      // 1. 创建独立副本避免 Uint8Array.buffer(ArrayBufferLike) 与 webSocket.send(ArrayBuffer) 类型不兼容
      // 2. 使用 slice 而非直接引用 .buffer 是为了防止 ArkTS 严格模式下底层 buffer 被回收导致 send 拿到空数据
      const sendBuf: ArrayBuffer = data.buffer.slice(0) as ArrayBuffer;
      this.ws.send(sendBuf, (err: Error, _value: boolean) => {
        if (err) {
          reject(err);
        } else {
          resolve();
        }
      });
    });
  }

  private nextPacketId(): number {
    const id: number = this.packetId;
    this.packetId = (this.packetId + 1) & 0xFFFF;
    if (this.packetId === 0) {
      this.packetId = 1;
    }
    return id;
  }

  private startMessageListener(): void {
    if (!this.ws) {
      return;
    }

    this.ws.on('message', (_err: Error, value: string | ArrayBuffer) => {
      if (value instanceof ArrayBuffer) {
        const data: Uint8Array = new Uint8Array(value);
        this.handleMqttData(data);
      }
    });
  }

  private handleMqttData(data: Uint8Array): void {
    if (data.length < 2) {
      return;
    }

    const messageType: number = (data[0] >> 4) & 0x0F;

    if (messageType === MqttMsgType.PUBLISH) {
      const rl: RemainingLengthResult = decodeRemainingLength(data, 1);
      if (rl.consumed === 0) {
        return;
      }
      const headerEnd: number = 1 + rl.consumed;
      const topicLen: number = (data[headerEnd] << 8) | data[headerEnd + 1];
      const topicStart: number = headerEnd + 2;
      const topicBytes: Uint8Array = data.slice(topicStart, topicStart + topicLen);
      const payloadStart: number = topicStart + topicLen;
      const payloadBytes: Uint8Array = data.slice(payloadStart, headerEnd + rl.length);

      const topic: string = utf8ArrayToString(topicBytes);
      const payload: string = utf8ArrayToString(payloadBytes);
      console.info('[MQTT-WS] 收到消息 [' + topic + ']: ' + payload.substring(0, 200));

      if (this.onMessageArrived) {
        const msg: MqttWsMessage = { topic: topic, payload: payload };
        this.onMessageArrived(new Error(''), msg);
      }
    }
  }

  private waitForPacket(expectedType: number, timeoutMs: number = 15000): Promise<Uint8Array | null> {
    return new Promise((resolve: Function) => {
      const timeout: number = setTimeout(() => {
        resolve(null);
      }, timeoutMs);

      const handler: (err: Error, value: string | ArrayBuffer) => void =
        (_err: Error, value: string | ArrayBuffer) => {
          if (value instanceof ArrayBuffer) {
            const data: Uint8Array = new Uint8Array(value);
            if (data.length >= 2) {
              const msgType: number = (data[0] >> 4) & 0x0F;
              if (msgType === expectedType) {
                clearTimeout(timeout);
                resolve(data);
                this.startMessageListener();
                return;
              }
              this.handleMqttData(data);
            }
          }
        };

      if (this.ws) {
        this.ws.on('message', handler);
      }
    });
  }

  private waitForSuback(packetId: number, timeoutMs: number = 10000): Promise<number | null> {
    return new Promise((resolve: Function) => {
      const timeout: number = setTimeout(() => {
        resolve(null);
      }, timeoutMs);

      const handler: (err: Error, value: string | ArrayBuffer) => void =
        (_err: Error, value: string | ArrayBuffer) => {
          if (value instanceof ArrayBuffer) {
            const data: Uint8Array = new Uint8Array(value);
            if (data.length >= 4) {
              const msgType: number = (data[0] >> 4) & 0x0F;
              if (msgType === MqttMsgType.SUBACK) {
                const pid: number = (data[2] << 8) | data[3];
                if (pid === packetId) {
                  clearTimeout(timeout);
                  const returnCode: number = data.length >= 5 ? data[4] : 0x80;
                  resolve(returnCode);
                  this.startMessageListener();
                  return;
                }
              }
              this.handleMqttData(data);
            }
          }
        };

      if (this.ws) {
        this.ws.on('message', handler);
      }
    });
  }

  private startPing(): void {
    this.stopPing();
    const keepAlive: number = this.config?.keepAliveSeconds ?? 60;
    const interval: number = (keepAlive * 1000) / 2;
    this.pingTimer = setInterval(() => {
      if (this.connected && this.ws) {
        const pingPacket: Uint8Array = buildPingReqPacket();
        this.wsSend(pingPacket).catch((_e: Error) => {
          // ping失败不处理，由close事件处理断连
        });
      }
    }, interval);
  }

  private stopPing(): void {
    if (this.pingTimer !== -1) {
      clearInterval(this.pingTimer);
      this.pingTimer = -1;
    }
  }
}
