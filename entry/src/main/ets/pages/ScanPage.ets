/**
 * ScanPage — 扫描/录入：手动录入六面颜色并校验求解（3D 实时展现，单屏不超界）
 */
import { CUBE_FACE_COLORS, CUBE_FACE_COLOR_KEYS, THEME_COLOR, CARD_COLOR, TEXT_PRIMARY, TEXT_SECONDARY, BG_COLOR, SolveInput } from '../common/CubeConstants';
import { colorCn, randomScramble, solvedFacelets, validateFacelets, CubeState } from '../cube/CubeModel';
import { validateCenterOrientFormat } from '../cube/PictureCube';
import { AppStore } from '../common/AppStore';
import { Cube3DView } from '../components/Cube3DView';
import { PageTransitionDriver } from '../common/PageTransition';

const FACES: string[] = ['U', 'R', 'F', 'D', 'L', 'B'];
const FACE_BASES: Record<string, number> = {
  'U': 0, 'R': 9, 'F': 18, 'D': 27, 'L': 36, 'B': 45
};

@Builder
export function scanBuilder() {
  ScanPage()
}

@Component
export struct ScanPage {
  @State facelets: string = solvedFacelets();
  @State curFace: string = 'U';
  @State paintColor: string = 'U';
  /** 图案魔方模式（常驻开关，AppStorage 持久） */
  @State pictureMode: boolean = AppStore.pictureMode();
  /** 六面中心朝向（6 位 '0'-'3'，面序 U R F D L B） */
  @State centerOrient: string = '000000';
  @State pageTranslateX: string = '0%';
  @State pageAlpha: number = 1;
  navPathStack: NavPathStack = new NavPathStack();
  private pageMotion: PageTransitionDriver = new PageTransitionDriver(
    (value: string): void => {
      this.pageTranslateX = value;
    },
    (value: number): void => {
      this.pageAlpha = value;
    }
  );

  aboutToDisappear(): void {
    this.pageMotion.detach();
  }

  private setSlot(slot: number, color: string): void {
    const arr: string[] = this.facelets.split('');
    arr[slot] = color;
    this.facelets = arr.join('');
  }

  /** 图案模式：当前面中心朝向循环 +1（0°→90°→180°→270°，可重复点按修正） */
  private cycleCenterOrient(): void {
    const faceIdx = FACES.indexOf(this.curFace);
    if (faceIdx < 0) {
      return;
    }
    const arr: string[] = this.centerOrient.split('');
    const cur = arr[faceIdx].charCodeAt(0) - 48;
    arr[faceIdx] = `${(cur + 1) % 4}`;
    this.centerOrient = arr.join('');
  }

  private fillExample(): void {
    const st = new CubeState();
    st.applyMoves(randomScramble(25));
    this.facelets = st.facelets();
  }

  private toast(message: string): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message, duration: 2500 });
    } catch (e) {
      // 提示失败可忽略
    }
  }

  private trySolve(): void {
    const v = validateFacelets(this.facelets);
    if (!v.ok) {
      this.toast(v.error);
      return;
    }
    let orient = '000000';
    if (this.pictureMode) {
      const f = validateCenterOrientFormat(this.centerOrient);
      if (!f.ok) {
        this.toast(f.error);
        return;
      }
      orient = this.centerOrient;
    }
    const input: SolveInput = { facelets: this.facelets, centerOrient: orient };
    this.navPathStack.pushPathByName('solve', input);
  }

  build() {
    NavDestination() {
      Scroll() {
        Column({ space: 10 }) {
          Text('录入魔方颜色')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(TEXT_PRIMARY)
            .width('100%')
            .margin({ top: 4 })

          Text('选择颜色后点击对应贴纸；中心块固定不可修改')
            .fontSize(12)
            .fontColor(TEXT_SECONDARY)
            .width('100%')

          Row() {
            Text('图案魔方（中心块带图案的魔方）')
              .fontSize(13)
              .fontColor(TEXT_PRIMARY)
              .layoutWeight(1)
            Toggle({ type: ToggleType.Switch, isOn: this.pictureMode })
              .onChange((on: boolean) => {
                this.pictureMode = on;
                AppStore.setPictureMode(on);
                if (!on) {
                  this.centerOrient = '000000';
                }
              })
          }
          .width('100%')
          .padding({ left: 12, right: 12, top: 8, bottom: 8 })
          .backgroundColor(CARD_COLOR)
          .borderRadius(12)

          if (this.pictureMode) {
            Text('图案模式：点击当前面的中心格循环该面中心图案方向（0°→90°→180°→270°），3D 预览中标记同步旋转')
              .fontSize(12)
              .fontColor(TEXT_SECONDARY)
              .width('100%')
          }

          Column() {
            Cube3DView({ facelets: this.facelets, centerOrient: this.centerOrient })
          }
          .width('100%')
          .height(180)
          .backgroundColor(CARD_COLOR)
          .borderRadius(14)

          Text('3D 实时展现：拖动旋转查看六面，双击复位')
            .fontSize(11)
            .fontColor(TEXT_SECONDARY)
            .width('100%')
            .textAlign(TextAlign.Center)

          Row({ space: 6 }) {
            ForEach(FACES, (face: string) => {
              Text(colorCn(face))
                .fontSize(13)
                .fontColor(this.curFace === face ? Color.White : TEXT_PRIMARY)
                .padding({ left: 12, right: 12, top: 7, bottom: 7 })
                .borderRadius(14)
                .backgroundColor(this.curFace === face ? THEME_COLOR : CARD_COLOR)
                .onClick(() => {
                  this.curFace = face;
                })
            }, (face: string): string => `face-${face}`)
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)

          Column({ space: 5 }) {
            ForEach([0, 1, 2], (row: number) => {
              Row({ space: 5 }) {
                ForEach([0, 1, 2], (col: number) => {
                  Stack() {
                    Text('')
                      .width(56)
                      .height(56)
                      .borderRadius(8)
                      .backgroundColor(CUBE_FACE_COLORS[this.facelets.charAt(FACE_BASES[this.curFace] + row * 3 + col)] ?? BG_COLOR)
                    if (this.pictureMode && row * 3 + col === 4) {
                      Text(`${(this.centerOrient.charAt(FACES.indexOf(this.curFace)).charCodeAt(0) - 48) * 90}°`)
                        .fontSize(12)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(Color.White)
                        .padding({ left: 8, right: 8, top: 3, bottom: 3 })
                        .borderRadius(10)
                        .backgroundColor('rgba(0,0,0,0.45)')
                    }
                  }
                  .width(56)
                  .height(56)
                  .onClick(() => {
                    const idx = row * 3 + col;
                    if (idx === 4) {
                      if (this.pictureMode) {
                        this.cycleCenterOrient();
                      }
                      return;
                    }
                    this.setSlot(FACE_BASES[this.curFace] + idx, this.paintColor);
                  })
                }, (col: number): string => `col-${col}`)
              }
            }, (row: number): string => `row-${row}`)
          }
          .padding(10)
          .backgroundColor(CARD_COLOR)
          .borderRadius(14)

          Row({ space: 10 }) {
            ForEach(CUBE_FACE_COLOR_KEYS, (key: string) => {
              Text('')
                .width(34)
                .height(34)
                .borderRadius(17)
                .border({
                  width: this.paintColor === key ? 3 : 1,
                  color: this.paintColor === key ? TEXT_PRIMARY : TEXT_SECONDARY
                })
                .backgroundColor(CUBE_FACE_COLORS[key] ?? BG_COLOR)
                .onClick(() => {
                  this.paintColor = key;
                })
            }, (key: string): string => `paint-${key}`)
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)

          Row({ space: 12 }) {
            Button('重置')
              .layoutWeight(1)
              .height(42)
              .backgroundColor(CARD_COLOR)
              .fontColor(TEXT_SECONDARY)
              .fontSize(14)
              .borderRadius(12)
              .onClick(() => {
                this.facelets = solvedFacelets();
                this.centerOrient = '000000';
              })
            Button('示例打乱')
              .layoutWeight(1)
              .height(42)
              .backgroundColor(CARD_COLOR)
              .fontColor(TEXT_SECONDARY)
              .fontSize(14)
              .borderRadius(12)
              .onClick(() => this.fillExample())
          }
          .width('100%')

          Button('校验并求解')
            .width('100%')
            .height(46)
            .fontSize(16)
            .backgroundColor(THEME_COLOR)
            .borderRadius(14)
            .onClick(() => this.trySolve())

          Text('改用拍摄识别')
            .fontSize(13)
            .fontColor(THEME_COLOR)
            .margin({ bottom: 10 })
            .onClick(() => this.navPathStack.replacePathByName('cameraScan', null))
        }
        .padding(14)
        .width('100%')
      }
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .backgroundColor(BG_COLOR)
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
    }
    .hideTitleBar(false)
    .title('扫描录入')
    .translate({ x: this.pageTranslateX })
    .opacity(this.pageAlpha)
    .onReady((ctx: NavDestinationContext) => {
      this.navPathStack = ctx.pathStack;
      this.pageMotion.attach(ctx.navDestinationId);
    })
  }
}
