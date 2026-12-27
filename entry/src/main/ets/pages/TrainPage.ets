/**
 * TrainPage — 训练：打乱公式 + 计时器 + 成绩记录
 */
import { THEME_COLOR, CARD_COLOR, TEXT_PRIMARY, TEXT_SECONDARY, BG_COLOR } from '../common/CubeConstants';
import { AppStore } from '../common/AppStore';
import { randomScramble } from '../cube/CubeModel';
import { TrainRecord } from '../common/CubeConstants';

@Component
export struct TrainPage {
  @State scrambleText: string = '';
  @State running: boolean = false;
  @State elapsedMs: number = 0;
  @State records: TrainRecord[] = [];
  private tickerId: number = -1;

  aboutToAppear(): void {
    this.records = AppStore.records();
    this.newScramble();
  }

  aboutToDisappear(): void {
    this.stopTicker();
  }

  private newScramble(): void {
    this.scrambleText = randomScramble(25).join(' ');
  }

  private stopTicker(): void {
    if (this.tickerId >= 0) {
      clearInterval(this.tickerId);
      this.tickerId = -1;
    }
  }

  private start(): void {
    if (this.running) {
      return;
    }
    this.running = true;
    this.elapsedMs = 0;
    const start = Date.now();
    this.tickerId = setInterval(() => {
      this.elapsedMs = Date.now() - start;
    }, 50);
  }

  private stop(): void {
    if (!this.running) {
      return;
    }
    this.stopTicker();
    this.running = false;
    if (this.elapsedMs > 0) {
      const rec: TrainRecord = {
        date: this.fmtDate(new Date().getTime()),
        ms: this.elapsedMs,
        scramble: this.scrambleText
      };
      AppStore.addRecord(rec);
      this.records = AppStore.records();
      this.newScramble();
    }
  }

  private fmtDate(ts: number): string {
    const d = new Date(ts);
    const p = (n: number): string => (n < 10 ? `0${n}` : `${n}`);
    return `${d.getMonth() + 1}-${p(d.getDate())} ${p(d.getHours())}:${p(d.getMinutes())}`;
  }

  private fmtMs(ms: number): string {
    const s = Math.floor(ms / 1000);
    const frac = Math.floor((ms % 1000) / 10);
    const p = (n: number): string => (n < 10 ? `0${n}` : `${n}`);
    return `${p(Math.floor(s / 60))}:${p(s % 60)}.${frac}`;
  }

  build() {
    Column({ space: 14 }) {
      Text('计时训练')
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor(TEXT_PRIMARY)
        .width('100%')
        .margin({ top: 12 })

      Column({ space: 10 }) {
        Text('打乱公式')
          .fontSize(13)
          .fontColor(TEXT_SECONDARY)
        Text(this.scrambleText === '' ? ' ' : this.scrambleText)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(TEXT_PRIMARY)
          .textAlign(TextAlign.Center)
          .width('100%')
        Button('换一个')
          .fontSize(13)
          .height(32)
          .backgroundColor('#EDF0FF')
          .fontColor(THEME_COLOR)
          .onClick(() => this.newScramble())
      }
      .width('100%')
      .padding(14)
      .backgroundColor(CARD_COLOR)
      .borderRadius(14)

      Column({ space: 6 }) {
        Text(this.fmtMs(this.elapsedMs))
          .fontSize(52)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.running ? THEME_COLOR : TEXT_PRIMARY)
        Text(this.running ? '还原完成后点击「停止」' : '打乱魔方后点击「开始」')
          .fontSize(13)
          .fontColor(TEXT_SECONDARY)
      }
      .width('100%')
      .padding(20)
      .backgroundColor(CARD_COLOR)
      .borderRadius(14)

      Row({ space: 12 }) {
        Button(this.running ? '停止' : '开始')
          .layoutWeight(1)
          .height(46)
          .fontSize(16)
          .backgroundColor(this.running ? '#E53935' : THEME_COLOR)
          .borderRadius(14)
          .onClick(() => {
            if (this.running) {
              this.stop();
            } else {
              this.start();
            }
          })
      }
      .width('100%')

      Column({ space: 8 }) {
        Text('最近成绩')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(TEXT_PRIMARY)
          .width('100%')
        if (this.records.length === 0) {
          Text('还没有成绩，完成第一次计时吧')
            .fontSize(13)
            .fontColor(TEXT_SECONDARY)
            .width('100%')
        } else {
          List({ space: 8 }) {
            ForEach(this.records, (rec: TrainRecord, idx: number) => {
              ListItem() {
                Row() {
                  Text(rec.date)
                    .fontSize(13)
                    .fontColor(TEXT_SECONDARY)
                    .layoutWeight(1)
                  Text(this.fmtMs(rec.ms))
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(THEME_COLOR)
                }
                .width('100%')
                .padding({ left: 12, right: 12, top: 8, bottom: 8 })
                .backgroundColor(CARD_COLOR)
                .borderRadius(10)
              }
            }, (rec: TrainRecord, idx: number): string => `rec-${idx}-${rec.ms}`)
          }
          .layoutWeight(1)
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
        }
      }
      .width('100%')
      .layoutWeight(1)
    }
    .padding(16)
    .width('100%')
    .height('100%')
    .backgroundColor(BG_COLOR)
  }
}
