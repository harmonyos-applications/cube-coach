/**
 * CameraScanPage — F1 拍摄识别：分步拍摄六面 → 取色分类 → 确认修正 → 校验求解
 */
import { camera, cameraPicker } from '@kit.CameraKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { fileIo, fileUri } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { THEME_COLOR, CARD_COLOR, BG_COLOR, TEXT_PRIMARY, TEXT_SECONDARY, CUBE_FACE_COLORS, SolveInput } from '../common/CubeConstants';
import { colorCn, validateFacelets } from '../cube/CubeModel';
import { validateCenterOrientFormat } from '../cube/PictureCube';
import { AppStore } from '../common/AppStore';
import { PageTransitionDriver } from '../common/PageTransition';
import { FACE_SCAN_ORDER, buildFacelets } from '../scan/FaceColorAnalyzer';
import { analyzePhotoUri } from '../scan/FacePhotoService';

const FACE_CN: string[] = ['顶面', '右面', '前面', '底面', '左面', '后面'];

@Builder
export function cameraScanBuilder() {
  CameraScanPage()
}

@Component
export struct CameraScanPage {
  @State step: number = 0;
  @State faceResults: string[] = ['', '', '', '', '', ''];
  @State mode: string = 'capture';
  @State pendingCells: string[] = [];
  @State pendingHint: string = '';
  @State pendingUri: string = '';
  @State busy: boolean = false;
  /** 图案魔方模式（常驻开关，AppStorage 持久） */
  @State pictureMode: boolean = AppStore.pictureMode();
  /** 六面中心朝向汇总（6 位 '0'-'3'，面序 U R F D L B，与 FACE_SCAN_ORDER 一致） */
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

  private faceColorCn(idx: number): string {
    return colorCn(FACE_SCAN_ORDER[idx]);
  }

  private isFaceDone(idx: number): boolean {
    return this.faceResults[idx].length === 9;
  }

  private allDone(): boolean {
    for (let i = 0; i < FACE_SCAN_ORDER.length; i++) {
      if (this.faceResults[i].length !== 9) {
        return false;
      }
    }
    return true;
  }

  private async takePhoto(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.pendingHint = '';
    try {
      const context = this.getUIContext().getHostContext();
      if (context === undefined) {
        return;
      }
      const filePath = context.filesDir + `/${Date.now()}.tmp`;
      fileIo.createRandomAccessFileSync(filePath, fileIo.OpenMode.CREATE);
      const profile: cameraPicker.PickerProfile = {
        cameraPosition: camera.CameraPosition.CAMERA_POSITION_BACK,
        saveUri: fileUri.getUriFromPath(filePath)
      };
      const result = await cameraPicker.pick(context, [cameraPicker.PickerMediaType.PHOTO], profile);
      if (result.resultCode === 0 && result.resultUri.length > 0) {
        await this.handlePhoto(result.resultUri);
      }
    } catch (error) {
      const err = error as BusinessError;
      this.pendingHint = `拍摄失败：${err.message}`;
    } finally {
      this.busy = false;
    }
  }

  private async pickAlbum(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.pendingHint = '';
    try {
      const albumPicker = new photoAccessHelper.PhotoViewPicker();
      const res = await albumPicker.select({
        MIMEType: photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE,
        maxSelectNumber: 1
      });
      if (res.photoUris.length > 0) {
        await this.handlePhoto(res.photoUris[0]);
      }
    } catch (error) {
      const err = error as BusinessError;
      this.pendingHint = `相册读取失败：${err.message}`;
    } finally {
      this.busy = false;
    }
  }

  private async handlePhoto(uri: string): Promise<void> {
    try {
      const outcome = await analyzePhotoUri(uri);
      this.pendingCells = outcome.cells;
      this.pendingHint = outcome.hint;
      this.pendingUri = uri;
      this.mode = 'confirm';
    } catch (error) {
      const err = error as BusinessError;
      this.pendingHint = `识别失败：${err.message}`;
    }
  }

  private cycleCell(idx: number): void {
    const arr = this.pendingCells.slice();
    if (arr.length !== 9) {
      return;
    }
    const cur = FACE_SCAN_ORDER.indexOf(arr[idx]);
    arr[idx] = FACE_SCAN_ORDER[(cur + 1) % FACE_SCAN_ORDER.length];
    this.pendingCells = arr;
  }

  private confirmFace(): void {
    const arr = this.faceResults.slice();
    arr[this.step] = this.pendingCells.join('');
    this.faceResults = arr;
    this.mode = 'capture';
    this.pendingCells = [];
    this.pendingHint = '';
    this.pendingUri = '';
    if (this.step < FACE_SCAN_ORDER.length - 1) {
      this.step = this.step + 1;
    }
  }

  /** 图案模式：当前面（this.step，即 FACE_SCAN_ORDER 下标）中心朝向循环 +1（0°→90°→180°→270°） */
  private cycleCenterOrient(): void {
    if (this.step < 0 || this.step > 5) {
      return;
    }
    const arr: string[] = this.centerOrient.split('');
    const cur = arr[this.step].charCodeAt(0) - 48;
    arr[this.step] = `${(cur + 1) % 4}`;
    this.centerOrient = arr.join('');
  }

  private tryFinish(): void {
    const facelets = buildFacelets(this.faceResults);
    const v = validateFacelets(facelets);
    if (v.ok) {
      let orient = '000000';
      if (this.pictureMode) {
        const f = validateCenterOrientFormat(this.centerOrient);
        if (!f.ok) {
          try {
            this.getUIContext().getPromptAction().showToast({ message: f.error, duration: 2500 });
          } catch (e) {
            // 提示失败可忽略
          }
          return;
        }
        orient = this.centerOrient;
      }
      const input: SolveInput = { facelets: facelets, centerOrient: orient };
      this.navPathStack.pushPathByName('solve', input);
      return;
    }
    try {
      this.getUIContext().getPromptAction().showToast({
        message: `${v.error}。请点击上方色块对对应面重拍或修正`,
        duration: 3000
      });
    } catch (e) {
      // 提示失败可忽略
    }
  }

  private gotoFace(idx: number): void {
    this.step = idx;
    this.mode = 'capture';
    this.pendingCells = [];
    this.pendingHint = '';
    this.pendingUri = '';
  }

  @Builder
  faceChips() {
    Row({ space: 8 }) {
      ForEach(FACE_SCAN_ORDER, (face: string, idx: number) => {
        Column({ space: 2 }) {
          Text(colorCn(face).charAt(0))
            .fontSize(15)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.isFaceDone(idx) ? '#FFFFFF' : TEXT_SECONDARY)
          Text(this.isFaceDone(idx) ? '✓' : FACE_CN[idx])
            .fontSize(9)
            .fontColor(this.isFaceDone(idx) ? '#FFFFFF' : TEXT_SECONDARY)
        }
        .width(44)
        .height(48)
        .borderRadius(10)
        .justifyContent(FlexAlign.Center)
        .backgroundColor(this.isFaceDone(idx) ? CUBE_FACE_COLORS[face] : CARD_COLOR)
        .border({
          width: idx === this.step ? 2 : 1,
          color: idx === this.step ? THEME_COLOR : '#E5E5EA'
        })
        .onClick(() => {
          this.gotoFace(idx);
        })
      }, (face: string, idx: number): string => `chip-${idx}`)
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  captureBody() {
    Column({ space: 16 }) {
      Column({ space: 8 }) {
        Text(`第 ${this.step + 1} / 6 面 · ${FACE_CN[this.step]}`)
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(TEXT_PRIMARY)
        Text(`${FACE_CN[this.step]}中心块应为${this.faceColorCn(this.step)}`)
          .fontSize(14)
          .fontColor(THEME_COLOR)
        Text(`请将魔方${FACE_CN[this.step]}正对镜头并填满屏幕中央，避免阴影与反光`)
          .fontSize(12)
          .fontColor(TEXT_SECONDARY)
          .textAlign(TextAlign.Center)
      }
      .width('100%')
      .padding(20)
      .borderRadius(14)
      .backgroundColor(CARD_COLOR)

      if (this.pictureMode) {
        Text('图案模式：每面识别确认时，点击 3×3 网格中心格循环该面中心图案方向（0°→90°→180°→270°）')
          .fontSize(12)
          .fontColor(THEME_COLOR)
          .width('100%')
          .textAlign(TextAlign.Center)
      }

      if (this.pendingHint.length > 0) {
        Text(this.pendingHint)
          .fontSize(12)
          .fontColor('#E67E22')
          .width('100%')
          .textAlign(TextAlign.Center)
      }

      Button(this.busy ? '处理中…' : `拍摄${FACE_CN[this.step]}`)
        .width('100%')
        .height(48)
        .fontSize(16)
        .backgroundColor(THEME_COLOR)
        .onClick(() => {
          this.takePhoto();
        })

      Button('从相册导入')
        .width('100%')
        .height(44)
        .fontSize(14)
        .fontColor(THEME_COLOR)
        .backgroundColor(CARD_COLOR)
        .border({ width: 1, color: THEME_COLOR })
        .onClick(() => {
          this.pickAlbum();
        })

      if (this.allDone()) {
        Button('校验并求解')
          .width('100%')
          .height(48)
          .fontSize(16)
          .backgroundColor('#34C759')
          .onClick(() => {
            this.tryFinish();
          })
      }

      Text('识别不准？点击识别结果中的色块可手动修正，或改用手动录入')
        .fontSize(11)
        .fontColor(TEXT_SECONDARY)
        .width('100%')
        .textAlign(TextAlign.Center)

      Text('改用手动录入')
        .fontSize(13)
        .fontColor(THEME_COLOR)
        .onClick(() => {
          this.navPathStack.replacePathByName('scan', null);
        })
    }
    .width('100%')
  }

  @Builder
  confirmBody() {
    Column({ space: 16 }) {
      Column({ space: 8 }) {
        Text(`识别结果 · ${FACE_CN[this.step]}`)
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor(TEXT_PRIMARY)
        Text(this.pictureMode ?
          '轻点色块可修正颜色；图案模式点击中心格循环该面中心图案方向（0°→90°→180°→270°）' :
          '轻点色块可修正颜色（白→红→绿→黄→橙→蓝循环）')
          .fontSize(12)
          .fontColor(TEXT_SECONDARY)
      }
      .width('100%')

      Row({ space: 16 }) {
        Column({ space: 4 }) {
          ForEach([0, 1, 2], (row: number) => {
            Row({ space: 4 }) {
              ForEach([0, 1, 2], (col: number) => {
                Stack() {
                  Text('')
                    .width(56)
                    .height(56)
                    .borderRadius(8)
                    .backgroundColor(CUBE_FACE_COLORS[this.pendingCells[row * 3 + col]])
                    .border({ width: 1, color: '#00000020' })
                  if (this.pictureMode && row * 3 + col === 4) {
                    Text(`${(this.centerOrient.charAt(this.step).charCodeAt(0) - 48) * 90}°`)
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
                  if (this.pictureMode && row * 3 + col === 4) {
                    this.cycleCenterOrient();
                    return;
                  }
                  this.cycleCell(row * 3 + col);
                })
              }, (col: number): string => `cell-${row}-${col}`)
            }
          }, (row: number): string => `row-${row}`)
        }

        if (this.pendingUri.length > 0) {
          Image(this.pendingUri)
            .width(120)
            .height(120)
            .borderRadius(10)
            .objectFit(ImageFit.Cover)
        }
      }
      .width('100%')
      .justifyContent(FlexAlign.Center)

      if (this.pendingHint.length > 0) {
        Text(this.pendingHint)
          .fontSize(12)
          .fontColor('#E67E22')
          .width('100%')
          .textAlign(TextAlign.Center)
      }

      Row({ space: 12 }) {
        Button('重拍')
          .layoutWeight(1)
          .height(44)
          .fontSize(14)
          .fontColor(TEXT_PRIMARY)
          .backgroundColor(CARD_COLOR)
          .border({ width: 1, color: '#E5E5EA' })
          .onClick(() => {
            this.mode = 'capture';
          })
        Button('确认本面')
          .layoutWeight(2)
          .height(44)
          .fontSize(14)
          .backgroundColor(THEME_COLOR)
          .onClick(() => {
            this.confirmFace();
          })
      }
      .width('100%')
    }
    .width('100%')
  }

  build() {
    NavDestination() {
      Scroll() {
        Column({ space: 16 }) {
          this.faceChips()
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
          if (this.mode === 'confirm' && this.pendingCells.length === 9) {
            this.confirmBody()
          } else {
            this.captureBody()
          }
        }
        .width('100%')
        .padding(16)
      }
      .width('100%')
      .height('100%')
      .align(Alignment.Top)
      .edgeEffect(EdgeEffect.Spring)
      .backgroundColor(BG_COLOR)
    }
    .hideTitleBar(false)
    .title('拍摄识别')
    .translate({ x: this.pageTranslateX })
    .opacity(this.pageAlpha)
    .onReady((ctx: NavDestinationContext) => {
      this.navPathStack = ctx.pathStack;
      this.pageMotion.attach(ctx.navDestinationId);
    })
  }
}
