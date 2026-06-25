import { router, promptAction } from '@kit.ArkUI';
import { EcgAnalyzer } from '../analyzer/EcgAnalyzer';
import { APP_LAYOUT, APP_THEME } from '../common/HealthConstants';
import { EcgWaveformCanvas } from '../components/EcgWaveformCanvas';
import { DiagnosisDialogState, EcgAnalysisResult, EcgPacket, EcgStartCommand } from '../ecg/EcgModels';
import { EcgNetworkManager } from '../service/EcgDeviceService';

type EcgPhase = 'ready' | 'countdown' | 'collecting' | 'analyzing' | 'finished' | 'failed' | 'canceled';

@Entry
@Component
export struct EcgMonitorPage {
  @State private phase: EcgPhase = 'ready';
  @State private countdown: number = 15;
  @State private waveform: number[] = [];
  @State private zoom: number = 1;
  @State private resultText: string = '分析中...';
  @State private resultColor: string = '#666666';
  @State private heartRateText: string = '--';
  @State private rrStdText: string = '--';
  @State private disclaimer: string = '本功能仅作健康参考，不具医疗诊断效力。异常结果请以专业医疗机构检测为准。';
  @State private diagnosisDialog: DiagnosisDialogState = {
    show: false,
    title: '',
    message: '',
    isNormal: true
  };

  private countdownTimer: number = -1;

  aboutToAppear(): void {
    this.showGuideIfNeeded();
  }

  aboutToDisappear(): void {
    if (this.countdownTimer > 0) {
      clearInterval(this.countdownTimer);
      this.countdownTimer = -1;
    }
  }

  private showGuideIfNeeded(): void {
    const key = 'ecg_guide_shown';
    const shown = AppStorage.get<boolean>(key);
    if (!shown) {
      AppStorage.setOrCreate<boolean>(key, true);
      AlertDialog.show({
        title: '操作提示',
        message: '请保持手臂静止，电极贴片需紧密接触皮肤。',
        autoCancel: false,
        primaryButton: {
          value: '开始',
          action: () => this.beginMonitorFlow()
        }
      });
      return;
    }
    this.beginMonitorFlow();
  }

  private beginMonitorFlow(): void {
    this.phase = 'countdown';
    this.countdown = 15;

    const command: EcgStartCommand = { cmd: 'ECG_START', duration: 15 };
    EcgNetworkManager.sendCommand(command).then((res) => {
      if (!res.success) {
        this.phase = 'failed';
        this.resultText = '监测已取消';
        this.resultColor = APP_THEME.alertRed;
        return;
      }
      this.startCountdown();
    });
  }

  private startCountdown(): void {
    if (this.countdownTimer > 0) {
      clearInterval(this.countdownTimer);
      this.countdownTimer = -1;
    }

    this.countdownTimer = setInterval(() => {
      this.countdown -= 1;
      if (this.countdown <= 0) {
        clearInterval(this.countdownTimer);
        this.countdownTimer = -1;
        this.collectEcgData();
      }
    }, 1000);
  }

  private collectEcgData(): void {
    this.phase = 'collecting';
    EcgNetworkManager.fetchSingleEcgPacket(15).then((packet: EcgPacket) => {
      this.waveform = packet.points;
      this.phase = 'analyzing';
      this.analyzeAsync(packet);
    }).catch(() => {
      this.phase = 'failed';
      this.resultText = '分析失败，请重试';
      this.resultColor = APP_THEME.alertRed;
    });
  }

  private analyzeAsync(packet: EcgPacket): void {
    setTimeout(() => {
      const result: EcgAnalysisResult = EcgAnalyzer.analyze(packet.points, packet.sampleRate);
      this.onAnalyzeComplete(result);
    }, 0);
  }

  private onAnalyzeComplete(result: EcgAnalysisResult): void {
    if (result.heartRate <= 0) {
      this.phase = 'failed';
      this.resultText = '分析失败，请重试';
      this.resultColor = APP_THEME.alertRed;
      return;
    }

    this.phase = 'finished';
    this.heartRateText = `${result.heartRate} BPM`;
    this.rrStdText = `${result.rrStdDevMs} ms`;
    this.resultText = result.diagnosis;
    this.resultColor = result.isNormal ? APP_THEME.safeGreen : APP_THEME.alertRed;

    const dialogState: DiagnosisDialogState = {
      show: true,
      title: result.isNormal ? '✅ 监测结果' : '⚠️ 监测结果',
      message: result.diagnosis,
      isNormal: result.isNormal
    };
    this.diagnosisDialog = dialogState;

    AlertDialog.show({
      title: dialogState.title,
      message: `${dialogState.message}\n${this.disclaimer}`,
      autoCancel: false,
      primaryButton: {
        value: '返回主页',
        action: () => this.backHome()
      },
      secondaryButton: {
        value: '留在本页',
        action: () => {
          const resetDialog: DiagnosisDialogState = { show: false, title: '', message: '', isNormal: true };
          this.diagnosisDialog = resetDialog;
        }
      }
    });
  }

  private cancelMonitor(): void {
    this.phase = 'canceled';
    if (this.countdownTimer > 0) {
      clearInterval(this.countdownTimer);
      this.countdownTimer = -1;
    }
    promptAction.showToast({ message: '监测已取消' });
  }

  private backHome(): void {
    router.back();
  }

  build() {
    Column({ space: 12 }) {
      Text('心电图非实时监测')
        .fontSize(26)
        .fontWeight(FontWeight.Bold)
        .fontColor(APP_THEME.textPrimary)

      if (this.phase === 'countdown') {
        Text(`正在采集心电，请保持静止：${this.countdown}s`)
          .fontSize(18)
          .fontColor(APP_THEME.primaryBlue)
      }

      if (this.phase === 'collecting' || this.phase === 'analyzing' || this.phase === 'finished') {
        Text('心电波形图（0~3.3V / 0~15秒）')
          .fontSize(16)
          .fontColor(APP_THEME.textSecondary)

        Scroll() {
          EcgWaveformCanvas({ points: this.waveform, zoom: this.zoom })
        }
        .scrollable(ScrollDirection.Horizontal)
        .width('100%')
        .height(290)
        .backgroundColor('#0F1A12')
        .borderRadius(12)

        Row() {
          Text('缩放')
            .fontSize(14)
            .fontColor(APP_THEME.textSecondary)
          Slider({
            value: this.zoom,
            min: 1,
            max: 8,
            step: 1,
            style: SliderStyle.OutSet
          })
            .onChange((value: number) => {
              this.zoom = value;
            })
            .width('78%')
        }
        .width('100%')
        .justifyContent(FlexAlign.SpaceBetween)
      }

      if (this.phase === 'analyzing') {
        LoadingProgress()
          .width(48)
          .height(48)
      }

      if (this.phase === 'finished' || this.phase === 'failed' || this.phase === 'canceled') {
        Text(`心率：${this.heartRateText}`)
          .fontSize(20)
          .fontColor(APP_THEME.textPrimary)
        Text(`RR间期标准差：${this.rrStdText}`)
          .fontSize(18)
          .fontColor(APP_THEME.textPrimary)
        Text(this.resultText)
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.resultColor)
      }

      Text(this.disclaimer)
        .fontSize(12)
        .fontColor(APP_THEME.textSecondary)

      Row({ space: 12 }) {
        Button('取消监测')
          .backgroundColor('#EDEDED')
          .fontColor('#333333')
          .onClick(() => this.cancelMonitor())

        Button('返回主页')
          .backgroundColor(APP_THEME.primaryBlue)
          .fontColor('#FFFFFF')
          .onClick(() => this.backHome())
      }
      .width('100%')
      .justifyContent(FlexAlign.End)

      Blank()
    }
    .width('100%')
    .height('100%')
    .padding(APP_LAYOUT.pagePadding)
    .backgroundColor(APP_THEME.pageBg)
  }
}
