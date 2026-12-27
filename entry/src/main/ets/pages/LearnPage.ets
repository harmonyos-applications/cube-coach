/**
 * LearnPage — 学习：入门课程列表
 */
import { CARD_COLOR, TEXT_PRIMARY, TEXT_SECONDARY, BG_COLOR, THEME_COLOR } from '../common/CubeConstants';
import { LESSONS, Lesson } from '../data/CourseData';

@Component
export struct LearnPage {
  onOpenLesson: (lessonId: number) => void = () => {};

  build() {
    Column({ space: 12 }) {
      Text('入门课程')
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor(TEXT_PRIMARY)
        .width('100%')
        .margin({ top: 12 })

      List({ space: 10 }) {
        ForEach(LESSONS, (lesson: Lesson) => {
          ListItem() {
            Row({ space: 12 }) {
              Text(`${lesson.id}`)
                .fontSize(18)
                .fontWeight(FontWeight.Bold)
                .fontColor(Color.White)
                .width(38)
                .height(38)
                .textAlign(TextAlign.Center)
                .borderRadius(19)
                .backgroundColor(THEME_COLOR)
              Column({ space: 4 }) {
                Text(lesson.title)
                  .fontSize(16)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(TEXT_PRIMARY)
                Text(lesson.goal)
                  .fontSize(12)
                  .fontColor(TEXT_SECONDARY)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)

              Text('›')
                .fontSize(22)
                .fontColor(TEXT_SECONDARY)
            }
            .width('100%')
            .padding(14)
            .backgroundColor(CARD_COLOR)
            .borderRadius(14)
            .onClick(() => this.onOpenLesson(lesson.id))
          }
        }, (lesson: Lesson): string => `lesson-${lesson.id}`)
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .padding(16)
    .width('100%')
    .height('100%')
    .backgroundColor(BG_COLOR)
  }
}
