/**
 * FastSolverWorker — 极速模式常驻求解 Worker
 *
 * 消息封套协议见 cube/FastSolverProto.ts；仅 import 协议与算法模块，
 * 不 import 页面/UI 模块。init 与 solve 消息在同一线程 FIFO 串行处理
 * （天然建表互斥）；initFastSolver 幂等（tablesReady 守卫），任意先后均安全。
 */
import { worker, ThreadWorkerGlobalScope, MessageEvents } from '@kit.ArkTS';
import {
  SolveStage,
  WorkerReadyMsg,
  WorkerStageMsg,
  WorkerResultMsg,
  WorkerErrorMsg,
  normalizeMainToWorkerMsg
} from '../cube/FastSolverProto';
import {
  FastSolutionResult,
  initFastSolver,
  isFastSolverReady,
  solveFast
} from '../cube/FastSolver';

const workerPort: ThreadWorkerGlobalScope = worker.workerPort;

function postReady(): void {
  const msg: WorkerReadyMsg = { kind: 'ready' };
  workerPort.postMessage(msg);
}

function postStage(stage: SolveStage): void {
  const msg: WorkerStageMsg = { kind: 'stage', stage: stage };
  workerPort.postMessage(msg);
}

function postResult(reqId: number, result: FastSolutionResult): void {
  const msg: WorkerResultMsg = { kind: 'result', reqId: reqId, result: result };
  workerPort.postMessage(msg);
}

function postWorkerError(reqId: number, message: string): void {
  const msg: WorkerErrorMsg = { kind: 'workerError', reqId: reqId, message: message };
  workerPort.postMessage(msg);
}

/** 预热：幂等建表；失败以 reqId=-1 上报（客户端据此允许重试） */
function handleInit(): void {
  try {
    initFastSolver();
    postReady();
  } catch (error) {
    let message: string = '求解线程内部错误';
    if (error instanceof Error) {
      message = error.message;
    }
    postWorkerError(-1, message);
  }
}

/** 求解：表未就绪先建表（两阶段上报），随后求解并按 reqId 回传结果 */
function handleSolve(reqId: number, facelets: string): void {
  try {
    if (!isFastSolverReady()) {
      postStage(SolveStage.Tables);
      initFastSolver();
      postReady();
    }
    postStage(SolveStage.Solving);
    const result: FastSolutionResult = solveFast(facelets);
    postResult(reqId, result);
  } catch (error) {
    let message: string = '求解线程内部错误';
    if (error instanceof Error) {
      message = error.message;
    }
    postWorkerError(reqId, message);
  }
}

workerPort.onmessage = (e: MessageEvents): void => {
  const msg = normalizeMainToWorkerMsg(e.data);
  if (msg === null) {
    return; // 非法消息丢弃，不中断常驻 Worker
  }
  if (msg.kind === 'init') {
    handleInit();
    return;
  }
  if (msg.kind === 'solve') {
    handleSolve(msg.reqId, msg.facelets);
  }
};
