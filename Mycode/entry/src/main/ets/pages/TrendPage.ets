import { router } from '@kit.ArkUI';
import { APP_LAYOUT, APP_THEME, CHART_WINDOW_MS_1H, CHART_WINDOW_MS_24H } from '../common/HealthConstants';
import { TrendCanvas } from '../components/TrendCanvas';
import { formatMetricValue, getMetricLabel, getMetricUnit, MetricPoint, MetricStats, MetricType } from '../model/HealthData';
import { healthDataRepository } from '../service/HealthDataRepository';

@Entry
@Component
export struct TrendPage {
  @State private metricType: MetricType = 'heartRate';
  @State private points: MetricPoint[] = [];
  @State private stats: MetricStats = { max: 0, min: 0, avg: 0 };
  @State private use24h: boolean = false;

  private refreshTimer: number = -1;
  private chartScroller: Scroller = new Scroller();

  aboutToAppear(): void {
    const params = router.getParams() as Record<string, string>;
    if (params && (params.metricType === 'heartRate' || params.metricType === 'spo2')) {
      this.metricType = params.metricType as MetricType;
    }
    this.refreshData();

    this.refreshTimer = setInterval(() => {
      this.refreshData();
    }, 1000);
  }

  aboutToDisappear(): void {
    if (this.refreshTimer > 0) {
      clearInterval(this.refreshTimer);
      this.refreshTimer = -1;
    }
  }

  private refreshData(): void {
    const windowMs = this.use24h ? CHART_WINDOW_MS_24H : CHART_WINDOW_MS_1H;
    this.points = healthDataRepository.getPoints(this.metricType, windowMs);
    this.stats = healthDataRepository.getStats(this.metricType, windowMs);
  }

  private useWindow(use24h: boolean): void {
    this.use24h = use24h;
    this.refreshData();
  }

  build() {
    Column({ space: APP_LAYOUT.cardGap }) {
      Row() {
        Text('< \u8fd4\u56de')
          .fontSize(APP_LAYOUT.normalTextFont)
          .fontColor(APP_THEME.primaryBlue)
          .onClick(() => router.back())

        Text(`${getMetricLabel(this.metricType)}\u8d8b\u52bf\u5206\u6790`)
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor(APP_THEME.textPrimary)
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)

      Row({ space: 8 }) {
        Button('\u8fc7\u53bb1\u5c0f\u65f6')
          .fontSize(APP_LAYOUT.smallTextFont)
          .backgroundColor(this.use24h ? '#EDEDED' : APP_THEME.primaryBlue)
          .fontColor(this.use24h ? APP_THEME.textPrimary : '#FFFFFF')
          .onClick(() => this.useWindow(false))

        Button('\u8fc7\u53bb24\u5c0f\u65f6')
          .fontSize(APP_LAYOUT.smallTextFont)
          .backgroundColor(this.use24h ? APP_THEME.primaryBlue : '#EDEDED')
          .fontColor(this.use24h ? '#FFFFFF' : APP_THEME.textPrimary)
          .onClick(() => this.useWindow(true))
      }
      .width('100%')
      .justifyContent(FlexAlign.Start)

      Column({ space: 10 }) {
        Scroll(this.chartScroller) {
          TrendCanvas({
            points: this.points,
            lineColor: APP_THEME.primaryBlue
          })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Auto)
      }
      .width('100%')
      .padding(12)
      .backgroundColor(APP_THEME.cardBg)
      .borderRadius(APP_LAYOUT.cardRadius)
      .shadow({ radius: 12, color: '#22000000', offsetX: 0, offsetY: 4 })

      Row() {
        this.StatItem('\u6700\u5927\u503c', `${formatMetricValue(this.metricType, this.stats.max)} ${getMetricUnit(this.metricType)}`)
        this.StatItem('\u6700\u5c0f\u503c', `${formatMetricValue(this.metricType, this.stats.min)} ${getMetricUnit(this.metricType)}`)
        this.StatItem('\u5e73\u5747\u503c', `${formatMetricValue(this.metricType, this.stats.avg)} ${getMetricUnit(this.metricType)}`)
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)

      Blank()
    }
    .width('100%')
    .height('100%')
    .padding(APP_LAYOUT.pagePadding)
    .backgroundColor(APP_THEME.pageBg)
  }

  @Builder
  private StatItem(label: string, value: string) {
    Column({ space: 6 }) {
      Text(label)
        .fontSize(APP_LAYOUT.smallTextFont)
        .fontColor(APP_THEME.textSecondary)
      Text(value)
        .fontSize(APP_LAYOUT.normalTextFont)
        .fontWeight(FontWeight.Bold)
        .fontColor(APP_THEME.textPrimary)
        .textAlign(TextAlign.Center)
    }
    .width('31%')
    .padding({ top: 14, bottom: 14, left: 8, right: 8 })
    .backgroundColor(APP_THEME.cardBg)
    .borderRadius(12)
    .shadow({ radius: 8, color: '#1A000000', offsetX: 0, offsetY: 2 })
  }
}
