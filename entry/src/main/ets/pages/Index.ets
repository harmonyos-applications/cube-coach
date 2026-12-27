/**
 * Index — 首页入口：Navigation(Stack) + 底部四 Tab
 */
import { THEME_COLOR, BG_COLOR, TEXT_PRIMARY, TEXT_SECONDARY, TAB_ITEMS } from '../common/CubeConstants';
import { AppStore } from '../common/AppStore';
import { FastSolverClient } from '../cube/FastSolverClient';
import { createNavContentTransition, getPageTransitionDuration } from '../common/PageTransition';
import { HomePage } from './HomePage';
import { LearnPage } from './LearnPage';
import { TrainPage } from './TrainPage';
import { ProfilePage } from './ProfilePage';
import { ScanPage } from './ScanPage';
import { SolvePage } from './SolvePage';
import { LessonPage } from './LessonPage';

@Entry
@Component
struct Index {
  @State currentTab: number = 0;
  @State tabContentAlpha: number = 1;
  private switching: boolean = false;
  navPathStack: NavPathStack = new NavPathStack();

  private switchTab(index: number): void {
    if (index === this.currentTab || this.switching) {
      return;
    }
    const duration = getPageTransitionDuration();
    const half = Math.floor(duration / 2);
    const ui = this.getUIContext();
    this.switching = true;
    ui.animateTo({
      duration: half,
      curve: Curve.EaseIn,
      onFinish: () => {
        this.currentTab = index;
        this.tabContentAlpha = 0;
        ui.animateTo({
          duration: duration - half,
          curve: Curve.EaseOut,
          onFinish: () => {
            this.switching = false;
          }
        }, () => {
          this.tabContentAlpha = 1;
        });
      }
    }, () => {
      this.tabContentAlpha = 0;
    });
  }

  aboutToAppear(): void {
    AppStore.init();
    // 极速模式查找表后台预热：延迟 2s 不占启动关键路径（D2）；
    // prewarm 幂等（已创建/在途/已就绪均 no-op），仅此一处触发点
    setTimeout(() => {
      FastSolverClient.prewarm();
    }, 2000);
  }

  @Builder
  tabBarItem(label: string, index: number) {
    Column({ space: 4 }) {
      Text(label)
        .fontSize(13)
        .fontWeight(this.currentTab === index ? FontWeight.Bold : FontWeight.Normal)
        .fontColor(this.currentTab === index ? THEME_COLOR : TEXT_SECONDARY)
    }
    .layoutWeight(1)
    .height(52)
    .justifyContent(FlexAlign.Center)
    .onClick(() => {
      this.switchTab(index);
    })
  }

  @Builder
  tabBar() {
    Row() {
      this.tabBarItem(TAB_ITEMS[0].label, 0)
      this.tabBarItem(TAB_ITEMS[1].label, 1)
      this.tabBarItem(TAB_ITEMS[2].label, 2)
      this.tabBarItem(TAB_ITEMS[3].label, 3)
    }
    .width('100%')
    .backgroundColor('#FFFFFF')
    .border({ width: { top: 1 }, color: '#E5E5EA' })
  }

  build() {
    Navigation(this.navPathStack) {
      Column() {
        Column() {
          if (this.currentTab === 0) {
            HomePage({
              onScan: () => {
                this.navPathStack.pushPathByName('cameraScan', null);
              },
              onGoLearn: () => {
                this.switchTab(1);
              }
            })
          } else if (this.currentTab === 1) {
            LearnPage({
              onOpenLesson: (lessonId: number) => {
                this.navPathStack.pushPathByName('lesson', lessonId);
              }
            })
          } else if (this.currentTab === 2) {
            TrainPage()
          } else {
            ProfilePage({
              onOpenAbout: () => {
                this.navPathStack.pushPathByName('about', null);
              }
            })
          }
        }
        .layoutWeight(1)
        .width('100%')
        .opacity(this.tabContentAlpha)

        this.tabBar()
      }
      .width('100%')
      .height('100%')
    }
    .mode(NavigationMode.Stack)
    .hideTitleBar(true)
    .customNavContentTransition((from: NavContentInfo, to: NavContentInfo,
      operation: NavigationOperation): NavigationAnimatedTransition | undefined =>
      createNavContentTransition(from, to, operation, this.getUIContext()))
    .backgroundColor(BG_COLOR)
  }
}
