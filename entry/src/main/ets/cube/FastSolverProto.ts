/**
 * FastSolverProto — 主线程 ↔ 求解 Worker 的 typed 消息封套协议
 * 纯逻辑，无 UI/SDK 依赖。
 *
 * 主→Worker：init（预热建表）/ solve（带 reqId 的求解请求）。
 * Worker→主：ready（表就绪）/ stage（阶段推进）/ result（求解结果出队）/
 *           workerError（Worker 内部异常兜底）。
 *
 * 归一化原则：raw 消息视为不可信输入，仅在 normalize* 边界处做一次
 * `as` 收窄到 RawMsgFields，经 typeof/取值范围校验后拷贝进严格模型；
 * 非法消息一律返回 null，绝不抛异常。
 */

import { FastSolutionResult } from './FastSolver';

// ---------- 阶段模型 ----------

/** 求解阶段（跨线程序列化为数值） */
export enum SolveStage {
  Idle = 0,
  Tables = 1,
  Solving = 2,
  Done = 3,
  Error = 4
}

/** FR-FP-5 阶段文案（首建表等待期提示） */
export const STAGE_TEXT_TABLES: string = '正在生成查找表…';
export const STAGE_TEXT_SOLVING: string = '正在求解…';

/** 数值是否为合法 SolveStage（跨线程反序列化守卫） */
export function isSolveStage(v: number): boolean {
  return v >= SolveStage.Idle && v <= SolveStage.Error;
}

// ---------- 消息接口（主 → Worker） ----------

export interface MainInitMsg {
  kind: 'init';
}

export interface MainSolveMsg {
  kind: 'solve';
  reqId: number;
  facelets: string;
}

export type MainToWorkerMsg = MainInitMsg | MainSolveMsg;

// ---------- 消息接口（Worker → 主） ----------

export interface WorkerReadyMsg {
  kind: 'ready';
}

export interface WorkerStageMsg {
  kind: 'stage';
  stage: SolveStage;
}

export interface WorkerResultMsg {
  kind: 'result';
  reqId: number;
  result: FastSolutionResult;
}

export interface WorkerErrorMsg {
  kind: 'workerError';
  reqId: number;
  message: string;
}

export type WorkerToMainMsg =
  WorkerReadyMsg | WorkerStageMsg | WorkerResultMsg | WorkerErrorMsg;

// ---------- 归一化 ----------

/** raw 消息收窄用的内部字段视图（边界 as 的唯一目标） */
interface RawMsgFields {
  kind: string;
  stage?: number;
  reqId?: number;
  facelets?: string;
  message?: string;
  result?: FastSolutionResult;
}

/**
 * 归一化 Worker→主 消息：合法消息拷贝进严格模型，非法输入返回 null。
 * 已知 kind：ready / stage / result / workerError。
 */
export function normalizeWorkerMsg(raw: Object): WorkerToMainMsg | null {
  if (typeof raw !== 'object' || raw === null) {
    return null;
  }
  const candidate = raw as RawMsgFields;
  switch (candidate.kind) {
    case 'ready': {
      const msg: WorkerReadyMsg = { kind: 'ready' };
      return msg;
    }
    case 'stage': {
      if (typeof candidate.stage !== 'number' || !isSolveStage(candidate.stage)) {
        return null;
      }
      const msg: WorkerStageMsg = { kind: 'stage', stage: candidate.stage };
      return msg;
    }
    case 'result': {
      if (typeof candidate.reqId !== 'number') {
        return null;
      }
      if (typeof candidate.result !== 'object' || candidate.result === null) {
        return null;
      }
      if (typeof candidate.result.ok !== 'boolean'
        || typeof candidate.result.error !== 'string'
        || !Array.isArray(candidate.result.moves)) {
        return null;
      }
      const moves: string[] = [];
      for (let i = 0; i < candidate.result.moves.length; i++) {
        const m: string = candidate.result.moves[i];
        if (typeof m !== 'string') {
          return null;
        }
        moves.push(m);
      }
      const resultCopy: FastSolutionResult = {
        ok: candidate.result.ok,
        error: candidate.result.error,
        moves: moves
      };
      const msg: WorkerResultMsg = {
        kind: 'result',
        reqId: candidate.reqId,
        result: resultCopy
      };
      return msg;
    }
    case 'workerError': {
      if (typeof candidate.reqId !== 'number' || typeof candidate.message !== 'string') {
        return null;
      }
      const msg: WorkerErrorMsg = {
        kind: 'workerError',
        reqId: candidate.reqId,
        message: candidate.message
      };
      return msg;
    }
    default:
      return null;
  }
}

/**
 * 归一化 主→Worker 消息：合法消息拷贝进严格模型，非法输入返回 null。
 * 已知 kind：init / solve。
 */
export function normalizeMainToWorkerMsg(raw: Object): MainToWorkerMsg | null {
  if (typeof raw !== 'object' || raw === null) {
    return null;
  }
  const candidate = raw as RawMsgFields;
  switch (candidate.kind) {
    case 'init': {
      const msg: MainInitMsg = { kind: 'init' };
      return msg;
    }
    case 'solve': {
      if (typeof candidate.reqId !== 'number' || typeof candidate.facelets !== 'string') {
        return null;
      }
      const msg: MainSolveMsg = {
        kind: 'solve',
        reqId: candidate.reqId,
        facelets: candidate.facelets
      };
      return msg;
    }
    default:
      return null;
  }
}

// ---------- 阶段状态机 ----------

/**
 * 阶段转移合法性（FR-FP-5 两阶段提示的状态机依据）：
 * 冷启动链 Idle→Tables→Solving→Done；预热命中链 Idle→Solving→Done；
 * 任意建表/求解中可进 Error；Done/Error 经复位回 Idle。
 */
export function isLegalStageTransition(from: SolveStage, to: SolveStage): boolean {
  switch (from) {
    case SolveStage.Idle:
      return to === SolveStage.Tables || to === SolveStage.Solving;
    case SolveStage.Tables:
      return to === SolveStage.Solving || to === SolveStage.Error;
    case SolveStage.Solving:
      return to === SolveStage.Done || to === SolveStage.Error;
    case SolveStage.Done:
      return to === SolveStage.Idle;
    case SolveStage.Error:
      return to === SolveStage.Idle;
    default:
      return false;
  }
}
