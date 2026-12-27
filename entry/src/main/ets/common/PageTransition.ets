/**
 * PageTransition — 全屏页面转场动效：按设备屏幕对角线尺寸确定转场时长，
 * 并通过 Navigation.customNavContentTransition 统一驱动 NavDestination 平移+淡入。
 */
import { display } from '@kit.ArkUI';

export interface PageTransitionCallbacks {
  prepare: (isPush: boolean, isEnter: boolean) => void;
  animate: (isPush: boolean, isEnter: boolean) => void;
  reset: () => void;
}

class PageTransitionRegistry {
  private static callbacks: Map<string, PageTransitionCallbacks> = new Map<string, PageTransitionCallbacks>();

  static register(id: string, cb: PageTransitionCallbacks): void {
    PageTransitionRegistry.callbacks.set(id, cb);
  }

  static unregister(id: string): void {
    PageTransitionRegistry.callbacks.delete(id);
  }

  static get(id: string | undefined): PageTransitionCallbacks | undefined {
    if (id === undefined) {
      return undefined;
    }
    return PageTransitionRegistry.callbacks.get(id);
  }
}

export function getScreenDiagonalInches(): number {
  try {
    const info = display.getDefaultDisplaySync();
    if (info.densityDPI > 0 && info.width > 0 && info.height > 0) {
      return Math.sqrt(info.width * info.width + info.height * info.height) / info.densityDPI;
    }
  } catch (error) {
    return 0;
  }
  return 0;
}

/**
 * 转场时长下限：<8.5 英寸 ≥200ms，8.5~12 英寸 ≥250ms，>12 英寸 ≥300ms。
 * 返回值为留有余量的安全值。
 */
export function getPageTransitionDuration(): number {
  const diagonal = getScreenDiagonalInches();
  if (diagonal <= 0) {
    return 290;
  }
  if (diagonal < 8.5) {
    return 240;
  }
  if (diagonal <= 12) {
    return 290;
  }
  return 340;
}

export class PageTransitionDriver implements PageTransitionCallbacks {
  private pageId: string = '';
  private applyTranslateX: (value: string) => void;
  private applyAlpha: (value: number) => void;

  constructor(applyTranslateX: (value: string) => void, applyAlpha: (value: number) => void) {
    this.applyTranslateX = applyTranslateX;
    this.applyAlpha = applyAlpha;
  }

  attach(id: string | undefined): void {
    if (id === undefined || id === '') {
      return;
    }
    this.pageId = id;
    PageTransitionRegistry.register(id, this);
  }

  detach(): void {
    if (this.pageId !== '') {
      PageTransitionRegistry.unregister(this.pageId);
      this.pageId = '';
    }
  }

  prepare(isPush: boolean, isEnter: boolean): void {
    if (isPush) {
      if (isEnter) {
        this.applyTranslateX('100%');
        this.applyAlpha(1);
      } else {
        this.applyTranslateX('0%');
        this.applyAlpha(1);
      }
    } else {
      if (isEnter) {
        this.applyTranslateX('-25%');
        this.applyAlpha(0.9);
      } else {
        this.applyTranslateX('0%');
        this.applyAlpha(1);
      }
    }
  }

  animate(isPush: boolean, isEnter: boolean): void {
    if (isPush) {
      if (isEnter) {
        this.applyTranslateX('0%');
        this.applyAlpha(1);
      } else {
        this.applyTranslateX('-25%');
        this.applyAlpha(0.9);
      }
    } else {
      if (isEnter) {
        this.applyTranslateX('0%');
        this.applyAlpha(1);
      } else {
        this.applyTranslateX('100%');
        this.applyAlpha(1);
      }
    }
  }

  reset(): void {
    this.applyTranslateX('0%');
    this.applyAlpha(1);
  }
}

export function createNavContentTransition(from: NavContentInfo, to: NavContentInfo,
  operation: NavigationOperation, uiContext: UIContext): NavigationAnimatedTransition {
  const isPush = operation === NavigationOperation.PUSH;
  const fromCb = PageTransitionRegistry.get(from.navDestinationId);
  const toCb = PageTransitionRegistry.get(to.navDestinationId);
  if (fromCb !== undefined) {
    fromCb.prepare(isPush, false);
  }
  if (toCb !== undefined) {
    toCb.prepare(isPush, true);
  }
  const duration = getPageTransitionDuration();
  const animated: NavigationAnimatedTransition = {
    timeout: duration + 200,
    transition: (proxy: NavigationTransitionProxy): void => {
      uiContext.animateTo({
        duration: duration,
        curve: Curve.EaseInOut,
        onFinish: (): void => {
          proxy.finishTransition();
        }
      }, (): void => {
        if (fromCb !== undefined) {
          fromCb.animate(isPush, false);
        }
        if (toCb !== undefined) {
          toCb.animate(isPush, true);
        }
      });
    },
    onTransitionEnd: (success: boolean): void => {
      if (fromCb !== undefined) {
        fromCb.reset();
      }
      if (toCb !== undefined) {
        toCb.reset();
      }
    }
  };
  return animated;
}
