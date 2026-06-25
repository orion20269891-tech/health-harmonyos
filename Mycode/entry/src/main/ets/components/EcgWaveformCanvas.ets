@Component
export struct EcgWaveformCanvas {
  @Prop points: number[] = [];
  @Prop zoom: number = 1;

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private context: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);

  build() {
    Canvas(this.context)
      .width('1400vp')
      .height(280)
      .backgroundColor('#0F1A12')
      .onReady(() => {
        this.draw();
      })
      .onAreaChange(() => {
        this.draw();
      })
  }

  private draw(): void {
    const width = 1400;
    const height = 520;
    const left = 60;
    const right = width - 24;
    const top = 24;
    const bottom = height - 58;

    this.context.clearRect(0, 0, width, height);
    this.context.fillStyle = '#0F1A12';
    this.context.fillRect(0, 0, width, height);

    this.context.strokeStyle = '#1F3A27';
    this.context.lineWidth = 1;
    for (let gx = left; gx <= right; gx += 50) {
      this.context.beginPath();
      this.context.moveTo(gx, top);
      this.context.lineTo(gx, bottom);
      this.context.stroke();
    }
    for (let gy = top; gy <= bottom; gy += 45) {
      this.context.beginPath();
      this.context.moveTo(left, gy);
      this.context.lineTo(right, gy);
      this.context.stroke();
    }

    this.context.strokeStyle = '#2BD66A';
    this.context.lineWidth = 2.5;
    this.context.beginPath();

    if (this.points.length === 0) {
      return;
    }

    const visibleCount = Math.max(20, Math.floor(this.points.length / this.zoom));
    const start = Math.max(0, this.points.length - visibleCount);
    const visible = this.points.slice(start);
    const spanX = right - left;

    visible.forEach((v: number, idx: number) => {
      const x = left + (idx / Math.max(visible.length - 1, 1)) * spanX;
      const y = bottom - (Math.max(0, Math.min(3.3, v)) / 3.3) * (bottom - top);
      if (idx === 0) {
        this.context.moveTo(x, y);
      } else {
        this.context.lineTo(x, y);
      }
    });
    this.context.stroke();
  }
}
