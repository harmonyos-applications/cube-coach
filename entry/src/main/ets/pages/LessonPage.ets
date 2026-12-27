/**
 * LessonPage — 课程详情
 */
import { THEME_COLOR, CARD_COLOR, TEXT_PRIMARY, TEXT_SECONDARY, BG_COLOR } from '../common/CubeConstants';
import { LESSONS, Lesson, LessonSection } from '../data/CourseData';
import { PageTransitionDriver } from '../common/PageTransition';

@Builder
export function lessonBuilder() {
  LessonPage()
}

@Component
export struct LessonPage {
  @State lessonId: number = 1;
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

  private lesson(): Lesson {
    const found = LESSONS.find((l: Lesson): boolean => l.id === this.lessonId);
    return found !== undefined ? found : LESSONS[0];
  }

  build() {
    NavDestination() {
      Scroll() {
        Column({ space: 14 }) {
          Text(this.lesson().title)
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor(TEXT_PRIMARY)
            .width('100%')
            .margin({ top: 8 })

          Column({ space: 6 }) {
            Text('学习目标').fontSize(13).fontColor(TEXT_SECONDARY).width('100%')
            Text(this.lesson().goal)
              .fontSize(15)
              .fontColor(TEXT_PRIMARY)
              .width('100%')
          }
          .width('100%')
          .padding(14)
          .backgroundColor(CARD_COLOR)
          .borderRadius(14)
          .alignItems(HorizontalAlign.Start)

          Column({ space: 6 }) {
            Text('核心公式').fontSize(13).fontColor(TEXT_SECONDARY).width('100%')
            Text(this.lesson().algHint)
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(THEME_COLOR)
              .width('100%')
          }
          .width('100%')
          .padding(14)
          .backgroundColor(CARD_COLOR)
          .borderRadius(14)
          .alignItems(HorizontalAlign.Start)

          ForEach(this.lesson().sections, (sec: LessonSection, idx: number) => {
            Column({ space: 6 }) {
              Text(`${idx + 1}. ${sec.heading}`)
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(TEXT_PRIMARY)
                .width('100%')
              Text(sec.body)
                .fontSize(14)
                .fontColor(TEXT_SECONDARY)
                .lineHeight(22)
                .width('100%')
            }
            .width('100%')
            .padding(14)
            .backgroundColor(CARD_COLOR)
            .borderRadius(14)
            .alignItems(HorizontalAlign.Start)
          }, (sec: LessonSection, idx: number): string => `sec-${idx}`)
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
    .title('课程')
    .translate({ x: this.pageTranslateX })
    .opacity(this.pageAlpha)
    .onReady((ctx: NavDestinationContext) => {
      this.navPathStack = ctx.pathStack;
      this.pageMotion.attach(ctx.navDestinationId);
      const p = ctx.pathInfo.param as number;
      if (typeof p === 'number') {
        this.lessonId = p;
      }
    })
  }
}
