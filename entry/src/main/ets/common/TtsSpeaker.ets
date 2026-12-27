/**
 * TtsSpeaker — CoreSpeechKit 文本转语音封装（F3 语音播报）
 *
 * 引擎懒创建、进程内单例语义（由持有方保持实例，不在页面销毁时 shutdown，
 * 避免「引擎未初始化」复用问题）。模拟器/无 TTS 服务环境下创建失败则静默禁用。
 *
 * 一致性契约：
 * - speak(text, onDone)：onDone 在该条播报「自然播完」（CompleteResponse.type===1）
 *   或出错时回调一次；TTS 不可用时立即回调（不阻塞流程）。
 * - stop() 主动打断后 onDone 不回调（视为取消），由调用方自行推进。
 */
import { textToSpeech } from '@kit.CoreSpeechKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const TTS_DOMAIN = 0xC0AC;
const TTS_TAG = 'CubeTTS';

export class TtsSpeaker {
  private engine: textToSpeech.TextToSpeechEngine | null = null;
  private creating: boolean = false;
  private failed: boolean = false;
  private seq: number = 0;
  private pending: string = '';
  private pendingDone: (() => void) | null = null;
  private activeId: string = '';
  private cancelled: boolean = false;
  private doneCb: (() => void) | null = null;

  /** 提前创建引擎，避免首次播报被懒初始化延迟吞掉 */
  warmUp(): void {
    this.ensureEngine();
  }

  private ensureEngine(): void {
    if (this.engine !== null || this.creating || this.failed) {
      return;
    }
    this.creating = true;
    const extraParam: Record<string, Object> = {
      'style': 'interaction-broadcast',
      'locate': 'CN',
      'name': 'EngineName'
    };
    const initParams: textToSpeech.CreateEngineParams = {
      language: 'zh-CN',
      person: 0,
      online: 1,
      extraParams: extraParam
    };
    textToSpeech.createEngine(initParams)
      .then((res: textToSpeech.TextToSpeechEngine) => {
        this.engine = res;
        this.creating = false;
        this.attachListener(res);
        hilog.info(TTS_DOMAIN, TTS_TAG, 'tts engine created');
        if (this.pending.length > 0) {
          const text = this.pending;
          const done = this.pendingDone;
          this.pending = '';
          this.pendingDone = null;
          this.doSpeak(text, done);
        }
      })
      .catch((err: BusinessError) => {
        this.creating = false;
        this.failed = true;
        hilog.error(TTS_DOMAIN, TTS_TAG, 'tts createEngine failed: %{public}d %{public}s',
          err.code, err.message);
      });
  }

  private attachListener(engine: textToSpeech.TextToSpeechEngine): void {
    const listener: textToSpeech.SpeakListener = {
      onStart: (requestId: string, response: textToSpeech.StartResponse) => {
        hilog.info(TTS_DOMAIN, TTS_TAG, 'tts onStart: %{public}s', requestId);
      },
      onComplete: (requestId: string, response: textToSpeech.CompleteResponse) => {
        hilog.info(TTS_DOMAIN, TTS_TAG, 'tts onComplete: %{public}s type=%{public}d',
          requestId, response.type);
        if (response.type === 1) {
          this.fireDone(requestId);
        }
      },
      onStop: (requestId: string, response: textToSpeech.StopResponse) => {
        hilog.info(TTS_DOMAIN, TTS_TAG, 'tts onStop: %{public}s type=%{public}d',
          requestId, response.type);
      },
      onError: (requestId: string, errorCode: number, errorMessage: string) => {
        hilog.error(TTS_DOMAIN, TTS_TAG, 'tts onError: %{public}s %{public}d %{public}s',
          requestId, errorCode, errorMessage);
        this.fireDone(requestId);
      }
    };
    engine.setListener(listener);
  }

  /** 播报完成/出错回调（仅对当前活跃且未被 stop 取消的请求触发一次） */
  private fireDone(requestId: string): void {
    if (requestId !== this.activeId || this.cancelled) {
      return;
    }
    const cb = this.doneCb;
    this.doneCb = null;
    this.activeId = '';
    if (cb !== null) {
      cb();
    }
  }

  /** 停止当前播报并丢弃待播文本；被停止的请求不再回调 onDone */
  stop(): void {
    this.pending = '';
    this.pendingDone = null;
    this.cancelled = true;
    this.activeId = '';
    this.doneCb = null;
    const engine = this.engine;
    if (engine === null) {
      return;
    }
    try {
      engine.stop();
      hilog.info(TTS_DOMAIN, TTS_TAG, 'tts stop');
    } catch (e) {
      hilog.error(TTS_DOMAIN, TTS_TAG, 'tts stop threw');
    }
  }

  /**
   * 播报文本；onDone 在自然播完或出错时回调一次。
   * 引擎未就绪时暂存最新一条，就绪后补播；TTS 不可用时立即回调 onDone（不阻塞流程）。
   */
  speak(text: string, onDone?: () => void): void {
    this.ensureEngine();
    const done: (() => void) | null = onDone !== undefined ? onDone : null;
    if (text.length === 0) {
      if (done !== null) {
        done();
      }
      return;
    }
    if (this.engine === null) {
      if (!this.failed) {
        this.pending = text;
        this.pendingDone = done;
      } else if (done !== null) {
        done();
      }
      return;
    }
    this.doSpeak(text, done);
  }

  private doSpeak(text: string, done: (() => void) | null): void {
    const engine = this.engine;
    if (engine === null) {
      if (done !== null) {
        done();
      }
      return;
    }
    this.seq += 1;
    this.activeId = `solve-${this.seq}`;
    this.cancelled = false;
    this.doneCb = done;
    const extraParam: Record<string, Object> = {
      'speed': 1,
      'volume': 2,
      'pitch': 1,
      'languageContext': 'zh-CN',
      'audioType': 'pcm'
    };
    const params: textToSpeech.SpeakParams = {
      requestId: this.activeId,
      extraParams: extraParam
    };
    try {
      hilog.info(TTS_DOMAIN, TTS_TAG, 'tts speak: %{public}s', text);
      engine.speak(text, params);
    } catch (e) {
      // 播报失败可忽略（不影响引导主流程），但需放行等待方
      hilog.error(TTS_DOMAIN, TTS_TAG, 'tts speak threw');
      this.doneCb = null;
      this.activeId = '';
      if (done !== null) {
        done();
      }
    }
  }
}
