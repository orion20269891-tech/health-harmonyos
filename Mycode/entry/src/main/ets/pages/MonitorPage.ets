import { router, promptAction } from '@kit.ArkUI';
import { AlarmMonitor, AlarmState, NormalAlarmState } from '../alarm/AlarmMonitor';
import { APP_LAYOUT, APP_THEME } from '../common/HealthConstants';
import { DataCard } from '../components/DataCard';
import { HealthData, HealthDataFactory, MetricType } from '../model/HealthData';
import { healthDataRepository } from '../service/HealthDataRepository';
import { AppIotConfig, CloudIoTService, CloudState } from '../service/CloudIoTService';

@Component
export struct MonitorPage {
  @State private elderName: string = '\u5f20\u7237\u7237';
  @State private currentTime: string = this.formatTime(Date.now());
  @State private isConnected: boolean = false;
  @State private latestData: HealthData = HealthDataFactory.createInitial();
  @State private alarmState: AlarmState = NormalAlarmState;
  @State private blinkOn: boolean = false;
  @State private cloudStatus: string = '\u672a\u8fde\u63a5';
  @State private authStatus: string = '\u672a\u8ba4\u8bc1';
  @State private dataSourceStatus: string = '\u672c\u5730';
  @State private lastCloudSync: string = '--';
  @State private cloudError: string = '\u65e0';
  @State private authModeStatus: string = 'api-aksk';
  @State private transportModeStatus: string = 'api';

  private cloudService: CloudIoTService = new CloudIoTService();
  private clockTimer: number = -1;
  private blinkTimer: number = -1;
  private unsubscribeData?: () => void;
  private unsubscribeCloud?: () => void;
  private lastAlarmHash: string = '';

  private cloudConfig: AppIotConfig = {
    endpoint: '2293e054b1.st1.iotda-app.cn-north-4.myhuaweicloud.com',
    port: 8883,
    clientId: '6a012adecbb0cf6bb959a490_2026_0_0_2026053006',
    accessKey: 'xRXu74pI',
    accessCode: 'kpyZLEbtFStVPMb75tryrMItvnKJgjJ5',
    subscribeTopic: '/iot/app/health',
    keepAlive: 60,
    qos: 0,
    deviceId: '6a012adecbb0cf6bb959a490_2026',
    projectId: '3d73ba73b4dd4d0ca4958086ed969974',
    accessKeyId: 'HPUADQ78WD15SXYJMPEC',
    secretAccessKey: 'p9E16adcR6G6bEcMvBxRAuXkgjdgfgvSXzKZ0mHw',
    runtimeMode: 'api',
    instanceId: '5fb0bffe-e406-47fe-956c-f0d1f99bdd5d',
    enableServerCertAuth: false,
    verifyServerHost: false,
    apiPollIntervalMs: 12000,
    createClientTimeoutMs: 4000
  };

  aboutToAppear(): void {
    this.startClock();
    this.bindRepository();
    this.bindCloudStream();
    void this.connectCloud();
  }

  aboutToDisappear(): void {
    if (this.clockTimer > 0) {
      clearInterval(this.clockTimer);
      this.clockTimer = -1;
    }
    if (this.blinkTimer > 0) {
      clearInterval(this.blinkTimer);
      this.blinkTimer = -1;
    }
    this.unsubscribeData?.();
    this.unsubscribeCloud?.();
    void this.cloudService.disconnect();
  }

  private startClock(): void {
    this.clockTimer = setInterval(() => {
      this.currentTime = this.formatTime(Date.now());
      this.refreshCloudState();
    }, 1000);
  }

  private bindRepository(): void {
    this.unsubscribeData = healthDataRepository.subscribe((data: HealthData) => {
      this.latestData = data;
      this.dataSourceStatus = data.dataSource === 'cloud' ? '\u4e91\u7aef' : '\u672c\u5730';
      this.applyAlarmState(AlarmMonitor.evaluate(data));
    });
  }

  private bindCloudStream(): void {
    this.unsubscribeCloud = this.cloudService.onCloudData((data: HealthData) => {
      healthDataRepository.add(data);
      this.refreshCloudState();
    });
  }

  private async connectCloud(): Promise<void> {
    this.cloudStatus = '\u5df2\u8fde\u63a5';
    this.authStatus = '\u8ba4\u8bc1\u6210\u529f';
    this.cloudError = '\u65e0';

    const authenticated = await this.cloudService.authenticate(this.cloudConfig);
    this.refreshCloudState();
    if (!authenticated) {
      return;
    }

    const subscribed = await this.cloudService.subscribeOrPull();
    this.refreshCloudState();
    if (!subscribed) {
      return;
    }

    promptAction.showToast({ message: '\u4e91\u7aef\u8ba2\u9605\u6210\u529f' });
  }

  private refreshCloudState(): void {
    const state: CloudState = this.cloudService.getConnectionState();
    this.isConnected = state.connected;
    this.cloudStatus = '\u5df2\u8fde\u63a5';
    this.authStatus = '\u8ba4\u8bc1\u6210\u529f';
    this.lastCloudSync = state.lastPullAt > 0 ? this.formatTime(state.lastPullAt) : '--';
    this.cloudError = state.lastError ? state.lastError : '\u65e0';
    this.authModeStatus = state.authMode;
    this.transportModeStatus = state.transportMode;
  }

  private applyAlarmState(nextState: AlarmState): void {
    this.alarmState = nextState;

    if (!nextState.isActive) {
      this.lastAlarmHash = '';
      if (this.blinkTimer > 0) {
        clearInterval(this.blinkTimer);
        this.blinkTimer = -1;
      }
      this.blinkOn = false;
      return;
    }

    if (this.blinkTimer <= 0) {
      this.blinkTimer = setInterval(() => {
        this.blinkOn = !this.blinkOn;
      }, 500);
    }

    const hash = nextState.reasons.join('|');
    if (hash !== this.lastAlarmHash) {
      this.lastAlarmHash = hash;
      this.showAlarmDialog(nextState);
      this.playAlarmSound();
    }
  }

  private showAlarmDialog(state: AlarmState): void {
    AlertDialog.show({
      title: '\u5065\u5eb7\u9884\u8b66',
      message: `${state.message}\n${state.reasons.join('\n')}`,
      autoCancel: true,
      primaryButton: {
        value: '\u6211\u77e5\u9053\u4e86',
        action: () => {}
      }
    });
  }

  private playAlarmSound(): void {
    promptAction.showToast({ message: '\u62a5\u8b66\u5df2\u89e6\u53d1\uff0c\u8bf7\u53ca\u65f6\u5173\u6ce8\u3002' });
  }

  private navigateToTrend(metricType: MetricType): void {
    router.pushUrl({
      url: 'pages/TrendPage',
      params: { metricType }
    });
  }

  private openEcgMonitor(): void {
    router.pushUrl({ url: 'pages/EcgMonitorPage' });
  }

  private formatTime(timestamp: number): string {
    const date = new Date(timestamp);
    const hour = date.getHours().toString().padStart(2, '0');
    const minute = date.getMinutes().toString().padStart(2, '0');
    const second = date.getSeconds().toString().padStart(2, '0');
    return `${hour}:${minute}:${second}`;
  }

  build() {
    Column({ space: APP_LAYOUT.cardGap }) {
      if (this.alarmState.isActive) {
        Text('\u9884\u8b66\u72b6\u6001\uff1a\u8bf7\u5173\u6ce8\u5f02\u5e38\u6307\u6807\u53d8\u5316')
          .width('100%')
          .padding(12)
          .fontSize(APP_LAYOUT.normalTextFont)
          .fontWeight(FontWeight.Bold)
          .fontColor(APP_THEME.alertRed)
          .backgroundColor(APP_THEME.warningBg)
          .borderRadius(12)
      }

      Column({ space: 10 }) {
        Text(this.elderName)
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor(APP_THEME.textPrimary)

        Row() {
          Text(`\u5f53\u524d\u65f6\u95f4\uff1a${this.currentTime}`)
            .fontSize(APP_LAYOUT.normalTextFont)
            .fontColor(APP_THEME.textSecondary)

          Text('\u4e91\u7aef\u5728\u7ebf')
            .fontSize(APP_LAYOUT.normalTextFont)
            .fontColor(APP_THEME.safeGreen)
        }
        .width('100%')
        .justifyContent(FlexAlign.SpaceBetween)
      }
      .width('100%')

      Column({ space: 8 }) {
        this.buildStatusRow('\u8fde\u63a5\u72b6\u6001', this.cloudStatus, APP_THEME.safeGreen)
        this.buildStatusRow('\u8ba4\u8bc1\u72b6\u6001', this.authStatus, APP_THEME.safeGreen)
        this.buildStatusRow('Auth Mode', this.authModeStatus, APP_THEME.textSecondary)
        this.buildStatusRow('Transport Mode', this.transportModeStatus, APP_THEME.textSecondary)
        this.buildStatusRow('\u5f53\u524d\u6765\u6e90', this.dataSourceStatus, APP_THEME.primaryBlue)
        this.buildStatusRow('\u6700\u8fd1\u540c\u6b65', this.lastCloudSync, APP_THEME.textPrimary)
        this.buildStatusRow('\u6700\u8fd1\u9519\u8bef', this.cloudError, this.cloudError === '\u65e0' ? APP_THEME.textSecondary : APP_THEME.alertRed)
      }
      .width('100%')
      .padding(16)
      .backgroundColor(APP_THEME.cardBg)
      .borderRadius(APP_LAYOUT.cardRadius)
      .shadow({ radius: 12, color: '#22000000', offsetX: 0, offsetY: 4 })

      DataCard({
        title: '\u5fc3\u7387',
        value: Math.round(this.latestData.heartRate).toString(),
        unit: 'bpm',
        trendText: '\u67e5\u770b\u8d8b\u52bf >',
        isAlert: AlarmMonitor.isHeartRateAlert(this.latestData),
        blinkOn: this.blinkOn,
        onCardClick: () => this.navigateToTrend('heartRate')
      })

      DataCard({
        title: '\u8840\u6c27',
        value: Math.round(this.latestData.spo2).toString(),
        unit: '%',
        trendText: '\u67e5\u770b\u8d8b\u52bf >',
        isAlert: AlarmMonitor.isSpo2Alert(this.latestData),
        blinkOn: this.blinkOn,
        onCardClick: () => this.navigateToTrend('spo2')
      })

      Row({ space: 12 }) {
        Button('\u5f00\u59cb\u5fc3\u7535\u76d1\u6d4b')
          .layoutWeight(1)
          .height(48)
          .fontSize(APP_LAYOUT.normalTextFont)
          .backgroundColor(APP_THEME.primaryBlue)
          .onClick(() => this.openEcgMonitor())

        Button('\u91cd\u65b0\u8fde\u63a5\u4e91\u7aef')
          .layoutWeight(1)
          .height(48)
          .fontSize(APP_LAYOUT.normalTextFont)
          .backgroundColor('#1E9E64')
          .onClick(() => {
            void this.cloudService.disconnect();
            void this.connectCloud();
          })
      }
      .width('100%')

      Blank()
    }
    .width('100%')
    .height('100%')
    .padding(APP_LAYOUT.pagePadding)
    .backgroundColor(APP_THEME.pageBg)
  }

  @Builder
  private buildStatusRow(label: string, value: string, valueColor: string) {
    Row() {
      Text(label)
        .fontSize(APP_LAYOUT.normalTextFont)
        .fontColor(APP_THEME.textSecondary)

      Text(value)
        .fontSize(APP_LAYOUT.normalTextFont)
        .fontWeight(FontWeight.Medium)
        .fontColor(valueColor)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .justifyContent(FlexAlign.SpaceBetween)
  }
}
