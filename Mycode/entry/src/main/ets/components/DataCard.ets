import { APP_LAYOUT, APP_THEME } from '../common/HealthConstants';

@Component
export struct DataCard {
  @Prop title: string = '';
  @Prop value: string = '--';
  @Prop unit: string = '';
  @Prop trendText: string = '查看趋势';
  @Prop isAlert: boolean = false;
  @Prop blinkOn: boolean = false;
  onCardClick: () => void = () => {};

  build() {
    Row({ space: 12 }) {
      Text(this.title)
        .fontSize(APP_LAYOUT.titleFont)
        .fontWeight(FontWeight.Medium)
        .fontColor(APP_THEME.textPrimary)
        .width('26%')

      Row() {
        Text(this.value)
          .fontSize(APP_LAYOUT.metricValueFont)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.isAlert ? APP_THEME.alertRed : APP_THEME.safeGreen)
        Text(` ${this.unit}`)
          .fontSize(APP_LAYOUT.metricUnitFont)
          .fontWeight(FontWeight.Medium)
          .fontColor(APP_THEME.textSecondary)
      }
      .width('50%')
      .justifyContent(FlexAlign.Start)

      Text(this.trendText)
        .fontSize(APP_LAYOUT.normalTextFont)
        .fontColor(APP_THEME.primaryBlue)
        .width('24%')
        .textAlign(TextAlign.End)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 18, bottom: 18 })
    .backgroundColor(APP_THEME.cardBg)
    .borderRadius(APP_LAYOUT.cardRadius)
    .border({
      width: this.isAlert ? 2 : 0,
      color: this.isAlert && this.blinkOn ? APP_THEME.alertRed : APP_THEME.cardBg
    })
    .shadow({ radius: 12, color: '#22000000', offsetX: 0, offsetY: 4 })
    .onClick(() => this.onCardClick())
  }
}
