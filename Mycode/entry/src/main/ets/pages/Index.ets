import { MonitorPage } from './MonitorPage';

@Entry
@Component
struct Index {
  build() {
    Column() {
      MonitorPage()
    }
    .width('100%')
    .height('100%')
  }
}
