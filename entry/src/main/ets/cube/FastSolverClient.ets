/**
 * FastSolverClient — 极速模式主线程单例客户端
 *
 * 管理常驻 FastSolverWorker 的生命周期：惰性创建（进程内至多 1 个实例）、
 * reqId → 回调映射、Worker 死亡自愈（在途请求错误回调后下次调用重建）。
 * 所有 Worker→主消息经 FastSolverProto.normalizeWorkerMsg 归一化后消费。
 */
import { worker, MessageEvents, ErrorEvent } from '@kit.ArkTS';
import { FastSolutionResult } from './FastSolver';
import {
  SolveStage,
  MainInitMsg,
  MainSolveMsg,
  WorkerToMainMsg,
  normalizeWorkerMsg
} from './FastSolverProto';

export { SolveStage, STAGE_TEXT_TABLES, STAGE_TEXT_SOLVING } from './FastSolverProto';

/** 在途求解请求 */
interface PendingReq {
  reqId: number;
  onStage: (stage: SolveStage) => void;
  onDone: (result: FastSolutionResult) => void;
}

const WORKER_SCRIPT: string = 'entry/ets/workers/FastSolverWorker.ets';
const WORKER_DEAD_ERROR: string = '求解线程异常，请重试';

export class FastSolverClient {
  private static workerRef: worker.ThreadWorker | null = null;
  private static ready: boolean = false;
  private static initSent: boolean = false;
  private static nextReqId: number = 1;
  private static pending: Map<number, PendingReq> = new Map();

  /** 幂等预热：Worker 未创建则创建并发送 init；已就绪 / init 在途 no-op */
  static prewarm(): void {
    if (FastSolverClient.ready || FastSolverClient.initSent) {
      return;
    }
    const w: worker.ThreadWorker = FastSolverClient.ensureWorker();
    FastSolverClient.initSent = true;
    const msg: MainInitMsg = { kind: 'init' };
    w.postMessage(msg);
  }

  /** 查找表是否就绪（Worker 已上报 ready） */
  static isReady(): boolean {
    return FastSolverClient.ready;
  }

  /**
   * 发起求解：分配递增 reqId 并注册回调映射；阶段与结果经回调异步送达。
   * Worker 死亡时在途请求以错误回调终结并触发下次惰性重建。
   */
  static solve(facelets: string,
    onStage: (stage: SolveStage) => void,
    onDone: (result: FastSolutionResult) => void): void {
    const w: worker.ThreadWorker = FastSolverClient.ensureWorker();
    const reqId: number = FastSolverClient.nextReqId;
    FastSolverClient.nextReqId += 1;
    const req: PendingReq = { reqId: reqId, onStage: onStage, onDone: onDone };
    FastSolverClient.pending.set(reqId, req);
    // 预热建表在途：本请求将在 Worker 侧排队等待建表完成，同步先呈现建表阶段提示
    // （spec US2 场景 2 / US3 场景 1：预热竞速期间用户也应看到阶段性等待提示；
    //   Worker 侧 init 不广播阶段，且其 Tables 阶段早于本请求注册，故由客户端补发）
    if (FastSolverClient.initSent && !FastSolverClient.ready) {
      onStage(SolveStage.Tables);
    }
    const msg: MainSolveMsg = { kind: 'solve', reqId: reqId, facelets: facelets };
    w.postMessage(msg);
  }

  /** 惰性创建常驻 Worker（Worker 死亡后由下次 prewarm/solve 触发重建） */
  private static ensureWorker(): worker.ThreadWorker {
    if (FastSolverClient.workerRef !== null) {
      return FastSolverClient.workerRef;
    }
    const w: worker.ThreadWorker = new worker.ThreadWorker(WORKER_SCRIPT);
    w.onmessage = (e: MessageEvents): void => {
      FastSolverClient.handleWorkerMessage(e.data);
    };
    w.onerror = (e: ErrorEvent): void => {
      FastSolverClient.handleWorkerDeath(w);
    };
    w.onexit = (code: number): void => {
      FastSolverClient.handleWorkerDeath(w);
    };
    FastSolverClient.workerRef = w;
    return w;
  }

  /** Worker→主消息分发：归一化后按 kind 处理，非法消息丢弃 */
  private static handleWorkerMessage(raw: Object): void {
    const msg: WorkerToMainMsg | null = normalizeWorkerMsg(raw);
    if (msg === null) {
      return;
    }
    switch (msg.kind) {
      case 'ready':
        FastSolverClient.ready = true;
        FastSolverClient.initSent = false;
        return;
      case 'stage':
        FastSolverClient.broadcastStage(msg.stage);
        return;
      case 'result': {
        const req = FastSolverClient.pending.get(msg.reqId);
        if (req !== undefined) {
          FastSolverClient.pending.delete(msg.reqId);
          req.onDone(msg.result);
        }
        return;
      }
      case 'workerError': {
        if (msg.reqId < 0) {
          // 预热（init）失败：复位 initSent 允许下次重试
          FastSolverClient.initSent = false;
          return;
        }
        const req = FastSolverClient.pending.get(msg.reqId);
        if (req !== undefined) {
          FastSolverClient.pending.delete(msg.reqId);
          const failure: FastSolutionResult = { ok: false, error: msg.message, moves: [] };
          req.onDone(failure);
        }
        return;
      }
      default:
        return;
    }
  }

  /** stage 消息不携带 reqId：广播至全部在途请求 */
  private static broadcastStage(stage: SolveStage): void {
    FastSolverClient.pending.forEach((req: PendingReq) => {
      req.onStage(stage);
    });
  }

  /** Worker 死亡自愈：快照清空在途请求并逐一错误回调，重置状态待重建 */
  private static handleWorkerDeath(dead: worker.ThreadWorker): void {
    if (FastSolverClient.workerRef !== dead) {
      return; // 陈旧旧实例的迟到事件，忽略
    }
    FastSolverClient.workerRef = null;
    FastSolverClient.ready = false;
    FastSolverClient.initSent = false;
    const snapshot: PendingReq[] = [];
    FastSolverClient.pending.forEach((req: PendingReq) => {
      snapshot.push(req);
    });
    FastSolverClient.pending.clear();
    for (let i = 0; i < snapshot.length; i++) {
      const failure: FastSolutionResult = { ok: false, error: WORKER_DEAD_ERROR, moves: [] };
      snapshot[i].onDone(failure);
    }
  }
}
