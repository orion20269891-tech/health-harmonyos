import { APP_THEME } from '../common/HealthConstants';
import { MetricPoint } from '../model/HealthData';

@Component
export struct TrendCanvas {
  @Prop points: MetricPoint[] = [];
  @Prop lineColor: string = APP_THEME.primaryBlue;

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private context: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);

  aboutToAppear(): void {
    this.drawChart();
  }

  private drawChart(): void {
    const width = 900;
    const height = 420;
    const left = 70;
    const right = width - 30;
    const top = 30;
    const bottom = height - 55;

    this.context.clearRect(0, 0, width, height);

    this.context.fillStyle = '#FFFFFF';
    this.context.fillRect(0, 0, width, height);

    this.context.strokeStyle = '#D9D9D9';
    this.context.lineWidth = 2;
    this.context.beginPath();
    this.context.moveTo(left, top);
    this.context.lineTo(left, bottom);
    this.context.lineTo(right, bottom);
    this.context.stroke();

    if (this.points.length === 0) {
      this.context.fillStyle = '#999999';
      this.context.font = '28px sans-serif';
      this.context.fillText('暂无趋势数据', left + 40, (top + bottom) / 2);
      return;
    }

    let min = this.points[0].value;
    let max = this.points[0].value;
    this.points.forEach((item: MetricPoint) => {
      if (item.value < min) {
        min = item.value;
      }
      if (item.value > max) {
        max = item.value;
      }
    });

    if (max === min) {
      max += 1;
      min -= 1;
    }

    const spanX = right - left;
    const spanY = bottom - top;

    this.context.strokeStyle = this.lineColor;
    this.context.lineWidth = 4;
    this.context.beginPath();

    this.points.forEach((item: MetricPoint, index: number) => {
      const x = left + (index / Math.max(this.points.length - 1, 1)) * spanX;
      const y = bottom - ((item.value - min) / (max - min)) * spanY;
      if (index === 0) {
        this.context.moveTo(x, y);
      } else {
        this.context.lineTo(x, y);
      }
    });
    this.context.stroke();
  }

  build() {
    Canvas(this.context)
      .width('900vp')
      .height(220)
      .backgroundColor('#FFFFFF')
      .onReady(() => {
        this.drawChart();
      })
      .onAreaChange(() => {
        this.drawChart();
      })
  }
}
