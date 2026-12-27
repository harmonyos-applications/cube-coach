/**
 * SolvePage — 分步还原指引：播放求解步骤
 */
import { THEME_COLOR, CARD_COLOR, TEXT_PRIMARY, TEXT_SECONDARY, BG_COLOR, SolveInput } from '../common/CubeConstants';
import { CubeState } from '../cube/CubeModel';
import { PHASE_NAMES, SolutionStep, SolutionResult, solveCube } from '../cube/CubeSolver';
import { FastSolutionResult } from '../cube/FastSolver';
import { FastSolverClient, SolveStage, STAGE_TEXT_TABLES, STAGE_TEXT_SOLVING } from '../cube/FastSolverClient';
import { applyMovesToOrient, validateCenterOrient, buildCenterFix } from '../cube/PictureCube';
import { inverseMove, moveCn, moveSpeech } from '../cube/Cube3DScene';
import { Cube3DView, Cube3DController } from '../components/Cube3DView';
import { TtsSpeaker } from '../common/TtsSpeaker';
import { PageTransitionDriver } from '../common/PageTransition';

const EMPTY_RESULT: SolutionResult = { ok: false, error: '', steps: [] };
const SPEEDS: number[] = [1, 2, 0.5];
const STEP_MS: number = 800;
/** 层先法归正段步骤阶段（PHASE_NAMES 追加索引） */
const FIX_PHASE: number = 8;
/** 非法中心朝向错误的 UI 层退化引导（PictureCube.ts 纯逻辑错误串不含此段，夹具断言不耦合 UI 文案） */
const CENTER_ORIENT_GUIDE: string = '；如需按标准魔方求解，请关闭图案魔方开关';

/** 中心归正段拼接结果 */
interface FixOutcome {
  error: string;
  steps: SolutionStep[];
}

@Builder
export function solveBuilder() {
  SolvePage()
}

@Component
export struct SolvePage {
  @State facelets: string = '';
  @State initialFacelets: string = '';
  @State steps: SolutionStep[] = [];
  @State stepIndex: number = 0;
  @State solving: boolean = false;
  @State busy: boolean = false;
  @State result: SolutionResult = EMPTY_RESULT;
  @State fastMode: boolean = false;
  @State computing: boolean = false;
  /** 极速模式求解阶段提示（Worker stage 驱动；空串时回退通用文案） */
  @State stageHint: string = '';
  @State speedLabel: string = '1x';
  /** 当前 3D 展示状态对应的六面中心朝向（随步进离散更新，驱动中心标记） */
  @State centerOrient: string = '000000';
  @StorageLink('solveVoiceOn') voiceOn: boolean = true;
  /** 路由传入的初始中心朝向（求解与归正段计算的基准，不随播放变化） */
  private routeCenterOrient: string = '000000';
  private ctrl: Cube3DController = new Cube3DController();
  private speaker: TtsSpeaker = new TtsSpeaker();
  private pendingOp: string = '';
  private speedIdx: number = 0;
  private disposed: boolean = false;
  private speechDone: boolean = true;
  private speechGuard: number = -1;
  navPathStack: NavPathStack = new NavPathStack();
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

  aboutToAppear(): void {
    if (this.voiceOn) {
      this.speaker.warmUp();
    }
  }

  /**
   * 图案魔方：颜色解 moves → 残余朝向 → 归正段步骤。
   * 残余 = 初始朝向 + 颜色解每步 delta（可达约束校验以残余为准）；
   * 非法残余（奇和）返回可理解错误文案（US3 拦截）。
   */
  private centerFixSteps(colorMoves: string[], fixPhase: number): FixOutcome {
    if (this.routeCenterOrient === '000000') {
      return { error: '', steps: [] };
    }
    const residual = applyMovesToOrient(this.routeCenterOrient, colorMoves);
    const v = validateCenterOrient(residual);
    if (!v.ok) {
      return { error: v.error, steps: [] };
    }
    const fix = buildCenterFix(residual);
    if (!fix.ok) {
      return { error: fix.error, steps: [] };
    }
    const steps: SolutionStep[] = [];
    for (let i = 0; i < fix.moves.length; i++) {
      steps.push({ move: fix.moves[i], phase: fixPhase });
    }
    return { error: '', steps: steps };
  }

  private runSolve(): void {
    if (this.computing || this.facelets.length !== 54) {
      return;
    }
    this.solving = false;
    this.pendingOp = '';
    this.speaker.stop();
    this.clearSpeechGuard();
    this.speechDone = true;
    this.stepIndex = 0;
    this.computing = true;
    this.stageHint = '';
    if (this.fastMode) {
      FastSolverClient.solve(this.facelets,
        (stage: SolveStage): void => {
          if (this.disposed || !this.computing) {
            return;
          }
          if (stage === SolveStage.Tables) {
            this.stageHint = STAGE_TEXT_TABLES;
          } else if (stage === SolveStage.Solving) {
            this.stageHint = STAGE_TEXT_SOLVING;
          }
        },
        (r: FastSolutionResult): void => {
          if (this.disposed) {
            return;
          }
          if (r.ok) {
            const steps: SolutionStep[] = [];
            for (let i = 0; i < r.moves.length; i++) {
              steps.push({ move: r.moves[i], phase: 0 });
            }
            const fix = this.centerFixSteps(r.moves, 0);
            if (fix.error !== '') {
              this.result = { ok: false, error: fix.error + CENTER_ORIENT_GUIDE, steps: [] };
              this.steps = [];
            } else {
              const all = steps.concat(fix.steps);
              this.result = { ok: true, error: '', steps: all };
              this.steps = all;
              this.applyTo(0);
            }
          } else {
            this.result = { ok: false, error: r.error, steps: [] };
            this.steps = [];
          }
          this.stageHint = '';
          this.computing = false;
        });
    } else {
      setTimeout(() => {
        if (this.disposed) {
          return;
        }
        const r = solveCube(this.facelets);
        if (r.ok) {
          const colorMoves: string[] = [];
          for (let i = 0; i < r.steps.length; i++) {
            colorMoves.push(r.steps[i].move);
          }
          const fix = this.centerFixSteps(colorMoves, FIX_PHASE);
          if (fix.error !== '') {
            this.result = { ok: false, error: fix.error + CENTER_ORIENT_GUIDE, steps: [] };
            this.steps = [];
          } else {
            const all = r.steps.concat(fix.steps);
            this.result = { ok: true, error: '', steps: all };
            this.steps = all;
            this.applyTo(0);
          }
        } else {
          this.result = r;
          this.steps = [];
        }
        this.computing = false;
      }, 50);
    }
  }

  aboutToDisappear(): void {
    this.pageMotion.detach();
    this.disposed = true;
    this.solving = false;
    this.pendingOp = '';
    this.clearSpeechGuard();
  }

  private applyTo(index: number): void {
    const st = new CubeState(this.facelets.split(''));
    const moves = this.movesTo(index);
    st.applyMoves(moves);
    this.initialFacelets = st.facelets();
    // 中心朝向随已执行步离散更新（与 facelets 同步），驱动 3D 中心标记
    this.centerOrient = applyMovesToOrient(this.routeCenterOrient, moves);
  }

  private movesTo(index: number): string[] {
    const out: string[] = [];
    for (let i = 0; i < index && i < this.steps.length; i++) {
      out.push(this.steps[i].move);
    }
    return out;
  }

  private stepDuration(): number {
    return STEP_MS / SPEEDS[this.speedIdx];
  }

  private clearSpeechGuard(): void {
    if (this.speechGuard >= 0) {
      clearTimeout(this.speechGuard);
      this.speechGuard = -1;
    }
  }

  private requestStep(move: string): void {
    this.busy = true;
    this.speaker.stop();
    this.clearSpeechGuard();
    this.speechDone = !this.voiceOn;
    if (this.voiceOn) {
      // 看门狗：TTS 回调异常缺失时兜底推进，避免自动播放卡死
      this.speechGuard = setTimeout(() => {
        this.speechGuard = -1;
        if (!this.speechDone) {
          this.speechDone = true;
          this.tryAutoAdvance();
        }
      }, this.stepDuration() + 2500);
      this.speaker.speak(moveSpeech(move), () => {
        this.clearSpeechGuard();
        this.speechDone = true;
        this.tryAutoAdvance();
      });
    }
    this.ctrl.requestMove(move, this.stepDuration());
  }

  /** 自动播放推进：动画完成且播报完成后才进入下一步，保证播报与动作一致 */
  private tryAutoAdvance(): void {
    if (this.disposed || !this.solving || this.busy || !this.speechDone) {
      return;
    }
    if (this.stepIndex >= this.steps.length) {
      this.solving = false;
      return;
    }
    setTimeout(() => {
      if (!this.disposed && this.solving && !this.busy && this.speechDone) {
        this.autoAdvance();
      }
    }, 150);
  }

  private autoAdvance(): void {
    if (this.stepIndex >= this.steps.length) {
      this.solving = false;
      return;
    }
    this.pendingOp = 'next';
    this.requestStep(this.steps[this.stepIndex].move);
  }

  private goNext(): void {
    if (this.busy || this.stepIndex >= this.steps.length) {
      return;
    }
    this.solving = false;
    this.pendingOp = 'next';
    this.requestStep(this.steps[this.stepIndex].move);
  }

  private goPrev(): void {
    if (this.busy || this.stepIndex <= 0) {
      return;
    }
    this.solving = false;
    this.pendingOp = 'prev';
    this.requestStep(inverseMove(this.steps[this.stepIndex - 1].move));
  }

  private replayStep(): void {
    if (this.busy || this.stepIndex <= 0) {
      return;
    }
    this.solving = false;
    this.pendingOp = 'replayBack';
    this.requestStep(inverseMove(this.steps[this.stepIndex - 1].move));
  }

  private handleMoveDone(): void {
    this.busy = false;
    if (this.pendingOp === 'next') {
      this.stepIndex += 1;
      this.applyTo(this.stepIndex);
      if (this.solving && this.stepIndex < this.steps.length) {
        this.tryAutoAdvance();
      } else if (this.stepIndex >= this.steps.length) {
        this.solving = false;
      }
    } else if (this.pendingOp === 'prev') {
      this.stepIndex -= 1;
      this.applyTo(this.stepIndex);
    } else if (this.pendingOp === 'replayBack') {
      this.stepIndex -= 1;
      this.applyTo(this.stepIndex);
      const mv = this.steps[this.stepIndex].move;
      setTimeout(() => {
        if (this.busy) {
          return;
        }
        this.pendingOp = 'replayFwd';
        this.requestStep(mv);
      }, 120);
    } else if (this.pendingOp === 'replayFwd') {
      this.stepIndex += 1;
      this.applyTo(this.stepIndex);
    }
    this.pendingOp = '';
  }

  private startAuto(): void {
    if (this.solving) {
      this.solving = false;
      this.speaker.stop();
      this.clearSpeechGuard();
      this.speechDone = true;
      return;
    }
    if (this.stepIndex >= this.steps.length) {
      this.stepIndex = 0;
      this.applyTo(0);
    }
    this.solving = true;
    if (!this.busy) {
      this.autoAdvance();
    }
  }

  private cycleSpeed(): void {
    this.speedIdx = (this.speedIdx + 1) % SPEEDS.length;
    this.speedLabel = `${SPEEDS[this.speedIdx]}x`;
  }

  private phaseNameAt(index: number): string {
    if (this.fastMode) {
      return '极速模式（≤22 步）';
    }
    if (index <= 0) {
      return '准备开始';
    }
    const phase = this.steps[index - 1].phase;
    const name = PHASE_NAMES[phase];
    return name !== undefined ? name : '';
  }

  private moveNameAt(index: number): string {
    if (index <= 0) {
      return '—';
    }
    return this.steps[index - 1].move;
  }

  private moveCnAt(index: number): string {
    if (index <= 0) {
      return '准备开始';
    }
    return moveCn(this.steps[index - 1].move);
  }

  build() {
    NavDestination() {
      Column({ space: 14 }) {
        if (this.computing) {
          Column({ space: 12 }) {
            LoadingProgress().width(44).height(44).color(THEME_COLOR)
            // 阶段提示由 Worker stage 驱动（预热命中首阶段即 Solving，不显示建表文案）
            Text(this.stageHint !== '' ? this.stageHint : '正在计算最优解…')
              .fontSize(15)
              .fontColor(TEXT_SECONDARY)
          }
          .justifyContent(FlexAlign.Center)
          .layoutWeight(1)
        } else if (!this.result.ok) {
          Column({ space: 12 }) {
            Text('无法求解').fontSize(20).fontWeight(FontWeight.Bold).fontColor(TEXT_PRIMARY)
            Text(this.result.error === '' ? '页面参数缺失' : this.result.error)
              .fontSize(14)
              .fontColor(TEXT_SECONDARY)
            if (this.facelets.length === 54) {
              Row({ space: 10 }) {
                Button('新手模式')
                  .layoutWeight(1)
                  .height(40)
                  .fontSize(13)
                  .backgroundColor(this.fastMode ? CARD_COLOR : THEME_COLOR)
                  .fontColor(this.fastMode ? TEXT_SECONDARY : Color.White)
                  .borderRadius(10)
                  .onClick(() => {
                    this.fastMode = false;
                    this.runSolve();
                  })
                Button('极速模式')
                  .layoutWeight(1)
                  .height(40)
                  .fontSize(13)
                  .backgroundColor(this.fastMode ? THEME_COLOR : CARD_COLOR)
                  .fontColor(this.fastMode ? Color.White : TEXT_SECONDARY)
                  .borderRadius(10)
                  .onClick(() => {
                    this.fastMode = true;
                    this.runSolve();
                  })
              }
              .width('100%')
            }
            Button('返回')
              .height(44)
              .backgroundColor(THEME_COLOR)
              .borderRadius(12)
              .onClick(() => this.navPathStack.pop())
          }
          .justifyContent(FlexAlign.Center)
          .layoutWeight(1)
        } else {
          Row({ space: 10 }) {
            Button('新手模式')
              .layoutWeight(1)
              .height(36)
              .fontSize(13)
              .backgroundColor(this.fastMode ? CARD_COLOR : THEME_COLOR)
              .fontColor(this.fastMode ? TEXT_SECONDARY : Color.White)
              .borderRadius(10)
              .onClick(() => {
                this.fastMode = false;
                this.runSolve();
              })
            Button('极速模式 ≤22 步')
              .layoutWeight(1)
              .height(36)
              .fontSize(13)
              .backgroundColor(this.fastMode ? THEME_COLOR : CARD_COLOR)
              .fontColor(this.fastMode ? Color.White : TEXT_SECONDARY)
              .borderRadius(10)
              .onClick(() => {
                this.fastMode = true;
                this.runSolve();
              })
          }
          .width('100%')
          .margin({ top: 4 })

          Column({ space: 8 }) {
            Text(this.phaseNameAt(this.stepIndex))
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(THEME_COLOR)
            Text(`${this.stepIndex} / ${this.steps.length} 步 · 本步：${this.moveNameAt(this.stepIndex)}`)
              .fontSize(14)
              .fontColor(TEXT_SECONDARY)
            Text(this.moveCnAt(this.stepIndex))
              .fontSize(14)
              .fontColor(TEXT_PRIMARY)
          }
          .width('100%')
          .margin({ top: 8 })

          Column() {
            Cube3DView({
              facelets: this.initialFacelets,
              centerOrient: this.centerOrient,
              controller: this.ctrl,
              onMoveDone: () => this.handleMoveDone()
            })
          }
          .width('100%')
          .height(260)
          .backgroundColor('#E9ECF5')
          .borderRadius(14)
          .clip(true)

          Progress({ value: this.stepIndex, total: Math.max(1, this.steps.length), type: ProgressType.Linear })
            .width('100%')
            .color(THEME_COLOR)

          Row({ space: 10 }) {
            Button('上一步')
              .layoutWeight(1)
              .height(46)
              .fontSize(15)
              .backgroundColor(CARD_COLOR)
              .fontColor(TEXT_PRIMARY)
              .borderRadius(12)
              .enabled(!this.busy && this.stepIndex > 0)
              .onClick(() => this.goPrev())
            Button('重播')
              .layoutWeight(1)
              .height(46)
              .fontSize(15)
              .backgroundColor(CARD_COLOR)
              .fontColor(TEXT_PRIMARY)
              .borderRadius(12)
              .enabled(!this.busy && this.stepIndex > 0)
              .onClick(() => this.replayStep())
            Button('下一步')
              .layoutWeight(1)
              .height(46)
              .fontSize(15)
              .backgroundColor(THEME_COLOR)
              .fontColor(Color.White)
              .borderRadius(12)
              .enabled(!this.busy && this.stepIndex < this.steps.length)
              .onClick(() => this.goNext())
          }
          .width('100%')

          Row({ space: 10 }) {
            Button(this.solving ? '暂停' : '自动播放')
              .layoutWeight(1)
              .height(44)
              .fontSize(14)
              .backgroundColor(CARD_COLOR)
              .fontColor(THEME_COLOR)
              .borderRadius(12)
              .enabled(!this.busy || this.solving)
              .onClick(() => this.startAuto())
            Button(`速度 ${this.speedLabel}`)
              .layoutWeight(1)
              .height(44)
              .fontSize(14)
              .backgroundColor(CARD_COLOR)
              .fontColor(TEXT_SECONDARY)
              .borderRadius(12)
              .onClick(() => this.cycleSpeed())
          }
          .width('100%')

          Row({ space: 10 }) {
            Button(this.voiceOn ? '语音 开' : '语音 关')
              .layoutWeight(1)
              .height(44)
              .fontSize(14)
              .backgroundColor(CARD_COLOR)
              .fontColor(this.voiceOn ? THEME_COLOR : TEXT_SECONDARY)
              .borderRadius(12)
              .onClick(() => {
                this.voiceOn = !this.voiceOn;
                if (!this.voiceOn) {
                  this.speaker.stop();
                  this.clearSpeechGuard();
                  this.speechDone = true;
                }
              })
            Button('重新开始')
              .layoutWeight(1)
              .height(44)
              .fontSize(14)
              .backgroundColor(CARD_COLOR)
              .fontColor(TEXT_SECONDARY)
              .borderRadius(12)
              .enabled(!this.busy)
              .onClick(() => {
                this.solving = false;
                this.speaker.stop();
                this.clearSpeechGuard();
                this.speechDone = true;
                this.stepIndex = 0;
                this.applyTo(0);
              })
          }
          .width('100%')
          .margin({ bottom: 16 })

          if (this.stepIndex >= this.steps.length && this.steps.length > 0) {
            Text('🎉 还原完成！')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor('#43A047')
              .margin({ bottom: 16 })
          }
        }
      }
      .padding(16)
      .width('100%')
      .height('100%')
      .backgroundColor(BG_COLOR)
      .justifyContent(FlexAlign.Start)
    }
    .hideTitleBar(false)
    .title('分步还原')
    .translate({ x: this.pageTranslateX })
    .opacity(this.pageAlpha)
    .onReady((ctx: NavDestinationContext) => {
      this.navPathStack = ctx.pathStack;
      this.pageMotion.attach(ctx.navDestinationId);
      // 兼容旧参数：54 位 facelets 字符串（等价 centerOrient='000000'）
      const raw = ctx.pathInfo.param as string;
      if (typeof raw === 'string' && raw.length === 54) {
        this.facelets = raw;
        this.routeCenterOrient = '000000';
        this.centerOrient = '000000';
        this.runSolve();
        return;
      }
      // 图案魔方参数：SolveInput { facelets, centerOrient }
      const input = ctx.pathInfo.param as SolveInput;
      if (input === null || input === undefined) {
        return;
      }
      if (typeof input.facelets === 'string' && input.facelets.length === 54) {
        this.facelets = input.facelets;
        this.routeCenterOrient = typeof input.centerOrient === 'string' && input.centerOrient.length === 6 ?
          input.centerOrient : '000000';
        this.centerOrient = this.routeCenterOrient;
        this.runSolve();
      }
    })
  }
}
