/**
 * ProfilePage — 我的：统计、设置、关于
 */
import { CARD_COLOR, TEXT_PRIMARY, TEXT_SECONDARY, BG_COLOR, THEME_COLOR } from '../common/CubeConstants';
import { AppStore } from '../common/AppStore';

@Component
export struct ProfilePage {
  onOpenAbout: () => void = () => {};
  @State soundOn: boolean = true;

  aboutToAppear(): void {
    this.soundOn = AppStore.soundOn();
  }

  private fmtMs(ms: number): string {
    if (ms <= 0) {
      return '暂无';
    }
    const s = Math.floor(ms / 1000);
    const frac = Math.floor((ms % 1000) / 10);
    return `${s}.${frac}秒`;
  }

  build() {
    Scroll() {
      Column({ space: 14 }) {
        Text('我的')
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor(TEXT_PRIMARY)
          .width('100%')
          .margin({ top: 12 })

        Column({ space: 10 }) {
          Text('我的统计')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(TEXT_PRIMARY)
            .width('100%')
          Row() {
            Text('累计还原').fontSize(14).fontColor(TEXT_SECONDARY).layoutWeight(1)
            Text(`${AppStore.totalSolves()} 次`).fontSize(14).fontColor(TEXT_PRIMARY)
          }
          .width('100%')
          Row() {
            Text('最佳成绩').fontSize(14).fontColor(TEXT_SECONDARY).layoutWeight(1)
            Text(this.fmtMs(AppStore.bestMs())).fontSize(14).fontColor(TEXT_PRIMARY)
          }
          .width('100%')
        }
        .width('100%')
        .padding(16)
        .backgroundColor(CARD_COLOR)
        .borderRadius(14)
        .alignItems(HorizontalAlign.Start)

        Column({ space: 10 }) {
          Text('设置')
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(TEXT_PRIMARY)
            .width('100%')
          Row() {
            Text('转动提示音').fontSize(14).fontColor(TEXT_SECONDARY).layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.soundOn })
              .selectedColor(THEME_COLOR)
              .onChange((on: boolean) => {
                this.soundOn = on;
                AppStore.setSoundOn(on);
              })
          }
          .width('100%')
        }
        .width('100%')
        .padding(16)
        .backgroundColor(CARD_COLOR)
        .borderRadius(14)
        .alignItems(HorizontalAlign.Start)

        Column({ space: 6 }) {
          Row() {
            Column({ space: 4 }) {
              Text('关于与隐私')
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(TEXT_PRIMARY)
                .width('100%')
              Text('开发者信息 · 隐私政策 · 版本说明')
                .fontSize(12)
                .fontColor(TEXT_SECONDARY)
                .width('100%')
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            Text('›')
              .fontSize(22)
              .fontColor(TEXT_SECONDARY)
          }
          .width('100%')
          .onClick(() => this.onOpenAbout())
        }
        .width('100%')
        .padding(16)
        .backgroundColor(CARD_COLOR)
        .borderRadius(14)
        .alignItems(HorizontalAlign.Start)
      }
      .padding(16)
      .width('100%')
    }
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
    .backgroundColor(BG_COLOR)
    .width('100%')
    .height('100%')
    .align(Alignment.Top)
  }
}
