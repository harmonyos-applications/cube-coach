/**
 * HomePage — 首页：扫描入口 + 成绩概览
 */
import { THEME_COLOR, CARD_COLOR, TEXT_PRIMARY, TEXT_SECONDARY, BG_COLOR } from '../common/CubeConstants';
import { AppStore } from '../common/AppStore';

@Component
export struct HomePage {
  onScan: () => void = () => {};
  onGoLearn: () => void = () => {};

  private fmtMs(ms: number): string {
    if (ms <= 0) {
      return '暂无';
    }
    const s = Math.floor(ms / 1000);
    const frac = Math.floor((ms % 1000) / 10);
    const m = Math.floor(s / 60);
    const mm = m > 0 ? `${m}分` : '';
    return `${mm}${s % 60}.${frac}秒`;
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        Text('CubeCoach')
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor(TEXT_PRIMARY)
          .width('100%')
          .margin({ top: 12 })

        Row({ space: 12 }) {
          Column({ space: 4 }) {
            Text(`${AppStore.totalSolves()}`)
              .fontSize(26)
              .fontWeight(FontWeight.Bold)
              .fontColor(THEME_COLOR)
            Text('累计还原')
              .fontSize(12)
              .fontColor(TEXT_SECONDARY)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Center)
          .padding(14)
          .backgroundColor(CARD_COLOR)
          .borderRadius(14)

          Column({ space: 4 }) {
            Text(this.fmtMs(AppStore.bestMs()))
              .fontSize(26)
              .fontWeight(FontWeight.Bold)
              .fontColor(THEME_COLOR)
            Text('最佳成绩')
              .fontSize(12)
              .fontColor(TEXT_SECONDARY)
          }
          .layoutWeight(1)
          .alignItems(HorizontalAlign.Center)
          .padding(14)
          .backgroundColor(CARD_COLOR)
          .borderRadius(14)
        }
        .width('100%')

        Column({ space: 10 }) {
          Text('扫描求解')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(Color.White)
          Text('录入六面颜色，生成分步还原指引')
            .fontSize(13)
            .fontColor('#DCDCE6')
        }
        .width('100%')
        .padding(28)
        .borderRadius(18)
        .backgroundColor(THEME_COLOR)
        .alignItems(HorizontalAlign.Center)
        .onClick(() => this.onScan())

        Column({ space: 10 }) {
          Text('三步上手')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(TEXT_PRIMARY)
            .width('100%')
          Text('1. 扫描或手动录入六个面的颜色').fontSize(13).fontColor(TEXT_SECONDARY).width('100%')
          Text('2. 自动生成分步还原方案').fontSize(13).fontColor(TEXT_SECONDARY).width('100%')
          Text('3. 跟随 3D 提示逐步还原').fontSize(13).fontColor(TEXT_SECONDARY).width('100%')
        }
        .width('100%')
        .padding(16)
        .backgroundColor(CARD_COLOR)
        .borderRadius(14)

        Button('先学入门课程')
          .width('100%')
          .height(46)
          .backgroundColor(CARD_COLOR)
          .fontColor(THEME_COLOR)
          .fontSize(15)
          .borderRadius(14)
          .onClick(() => this.onGoLearn())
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
