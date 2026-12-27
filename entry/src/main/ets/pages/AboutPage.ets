import { common, OpenLinkOptions } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { THEME_COLOR, CARD_COLOR, TEXT_PRIMARY, TEXT_SECONDARY, BG_COLOR } from '../common/CubeConstants';
import { PageTransitionDriver } from '../common/PageTransition';

const APP_VERSION: string = '1.0.0';
const BUNDLE_NAME: string = 'io.github.cubecoach.opensource';
const DEVELOPER_NAME: string = 'CubeCoach Contributors';
const CONTACT_EMAIL: string = 'contributors@example.com';
const PRIVACY_URL: string = '';
const ABOUT_DOMAIN: number = 0xFF00;
const ABOUT_TAG: string = 'AboutPage';

interface InfoRow {
  label: string;
  value: string;
}

@Builder
export function aboutBuilder() {
  AboutPage()
}

@Component
export struct AboutPage {
  @State pageTranslateX: string = '0%';
  @State pageAlpha: number = 1;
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

  private appInfo: InfoRow[] = [
    { label: '应用名称', value: 'CubeCoach' },
    { label: '版本', value: `V${APP_VERSION}` },
    { label: '应用包名', value: BUNDLE_NAME },
    { label: '开发者', value: DEVELOPER_NAME },
    { label: '联系邮箱', value: CONTACT_EMAIL }
  ];

  private openPrivacyPolicy(): void {
    if (PRIVACY_URL.length === 0) {
      return;
    }
    const hostContext = this.getUIContext().getHostContext();
    if (!hostContext) {
      return;
    }
    const context = hostContext as common.UIAbilityContext;
    const options: OpenLinkOptions = { appLinkingOnly: false };
    try {
      context.openLink(PRIVACY_URL, options)
        .then(() => {
          hilog.info(ABOUT_DOMAIN, ABOUT_TAG, 'open privacy policy ok');
        })
        .catch((err: BusinessError) => {
          hilog.error(ABOUT_DOMAIN, ABOUT_TAG, 'open privacy policy failed: %{public}d %{public}s', err.code, err.message);
        });
    } catch (e) {
      const err = e as BusinessError;
      hilog.error(ABOUT_DOMAIN, ABOUT_TAG, 'open privacy policy threw: %{public}d %{public}s', err.code, err.message);
    }
  }

  @Builder
  infoRow(item: InfoRow) {
    Row() {
      Text(item.label)
        .fontSize(14)
        .fontColor(TEXT_SECONDARY)
        .width(90)
      Text(item.value)
        .fontSize(14)
        .fontColor(TEXT_PRIMARY)
        .layoutWeight(1)
        .textAlign(TextAlign.End)
        .wordBreak(WordBreak.BREAK_ALL)
    }
    .width('100%')
    .padding({ top: 9, bottom: 9 })
  }

  build() {
    NavDestination() {
      Scroll() {
        Column({ space: 14 }) {
          Column({ space: 10 }) {
            Image($r('app.media.app_icon'))
              .width(72)
              .height(72)
              .borderRadius(16)
            Text('CubeCoach')
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor(TEXT_PRIMARY)
            Text(`版本 V${APP_VERSION}`)
              .fontSize(13)
              .fontColor(TEXT_SECONDARY)
            Text('扫描识别 · 分步引导 · 课程教学 · 计时训练')
              .fontSize(12)
              .fontColor(TEXT_SECONDARY)
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .padding({ top: 20, bottom: 20 })
          .backgroundColor(CARD_COLOR)
          .borderRadius(14)

          Column({ space: 0 }) {
            Text('开发者信息')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(TEXT_PRIMARY)
              .width('100%')
              .margin({ bottom: 6 })
            ForEach(this.appInfo, (item: InfoRow, index: number) => {
              this.infoRow(item)
              if (index < this.appInfo.length - 1) {
                Divider().color('#F0F0F3')
              }
            }, (item: InfoRow): string => item.label)
          }
          .width('100%')
          .padding(16)
          .backgroundColor(CARD_COLOR)
          .borderRadius(14)
          .alignItems(HorizontalAlign.Start)

          if (PRIVACY_URL.length > 0) {
            Row() {
              Column({ space: 4 }) {
                Text('隐私政策')
                  .fontSize(15)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(TEXT_PRIMARY)
                  .width('100%')
                Text('查看在线隐私政策')
                  .fontSize(13)
                  .fontColor(TEXT_SECONDARY)
                  .width('100%')
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              Text('›')
                .fontSize(24)
                .fontColor(TEXT_SECONDARY)
                .margin({ left: 8 })
            }
            .width('100%')
            .padding(16)
            .backgroundColor(CARD_COLOR)
            .borderRadius(14)
            .onClick(() => {
              this.openPrivacyPolicy();
            })
          }

          Text(`© 2026 ${DEVELOPER_NAME} 保留所有权利`)
            .fontSize(12)
            .fontColor(TEXT_SECONDARY)
            .width('100%')
            .textAlign(TextAlign.Center)
            .margin({ top: 6, bottom: 12 })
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
    .hideTitleBar(false)
    .title('关于与隐私')
    .translate({ x: this.pageTranslateX })
    .opacity(this.pageAlpha)
    .onReady((ctx: NavDestinationContext) => {
      this.pageMotion.attach(ctx.navDestinationId);
    })
    .backgroundColor(BG_COLOR)
  }
}
