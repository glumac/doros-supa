// "Doro done" notification: decides when a focus session has finished (not been cancelled).
// No electron import, so it's unit-tested under Node; main.ts shows the actual Notification.
import type { DesktopTimerState } from "./ipc";

export interface DoneNotice {
  title: string;
  body: string;
}

export function doneNotice(task: string): DoneNotice {
  const name = task.trim();
  return { title: "Doro done 🍅", body: name ? `${name}: log it?` : "Log it?" };
}

export interface DoneWatcher {
  /** Latest timer state from the renderer (or main's idle reset on navigation). */
  setTimer(state: DesktopTimerState): void;
  /** Fire now if the running session's end has passed (after the Mac wakes up). */
  check(): void;
  dispose(): void;
}

const MAX_TIMEOUT_MS = 2 ** 31 - 1;

/**
 * Calls `onDone(task)` once per finished focus session: when its endTime passes, whether
 * main's own timer sees it first or the renderer reports idle first. A session that goes
 * idle or paused before its end (cancel, pause, page reload) doesn't count. Each endTime
 * fires at most once, so a reloaded page re-sending the same session can't repeat it.
 */
export function createDoneWatcher(onDone: (task: string) => void): DoneWatcher {
  let running: { endTime: number; task: string } | null = null;
  let firedEndTime: number | null = null;
  let timeout: NodeJS.Timeout | null = null;
  let disposed = false;

  const clear = () => {
    if (timeout) clearTimeout(timeout);
    timeout = null;
  };

  const check = () => {
    if (disposed || !running) return;
    const left = running.endTime - Date.now();
    if (left > 0) {
      clear();
      timeout = setTimeout(check, Math.min(left, MAX_TIMEOUT_MS));
      return;
    }
    const { endTime, task } = running;
    running = null;
    clear();
    if (firedEndTime === endTime) return;
    firedEndTime = endTime;
    onDone(task);
  };

  return {
    setTimer(state) {
      if (disposed) return;
      if (state.phase === "focus" && !state.isPaused && state.endTime !== undefined) {
        if (running?.endTime === state.endTime) return;
        if (state.endTime === firedEndTime) return;
        running = { endTime: state.endTime, task: state.task };
        check();
        return;
      }
      // Idle or done after the end means the doro finished; idle before it, it was cancelled or paused.
      if (state.phase === "idle" || state.phase === "done") check();
      running = null;
      clear();
    },
    check,
    dispose() {
      disposed = true;
      running = null;
      clear();
    },
  };
}
