// @vitest-environment node
import { afterEach, beforeEach, describe, it, expect, vi } from "vitest";
import { createDoneWatcher, doneNotice } from "../doneNotice";
import type { DesktopTimerState } from "../ipc";

const NOW = 1_700_000_000_000;
const idle: DesktopTimerState = { phase: "idle", isPaused: false, task: "" };
const focus = (msLeft: number, task = "write"): DesktopTimerState => ({
  phase: "focus",
  endTime: Date.now() + msLeft,
  isPaused: false,
  task,
});
const paused = (msLeft: number): DesktopTimerState => ({
  phase: "focus",
  pausedTimeLeft: msLeft,
  isPaused: true,
  task: "write",
});

describe("doneNotice", () => {
  it("names the task and asks to log it", () => {
    expect(doneNotice("write chapter 3")).toEqual({ title: "Doro done 🍅", body: "write chapter 3: log it?" });
  });

  it("works without a task name", () => {
    expect(doneNotice("  ")).toEqual({ title: "Doro done 🍅", body: "Log it?" });
  });
});

describe("createDoneWatcher", () => {
  let done: string[];
  let watcher: ReturnType<typeof createDoneWatcher>;

  beforeEach(() => {
    vi.useFakeTimers();
    vi.setSystemTime(NOW);
    done = [];
    watcher = createDoneWatcher((task) => done.push(task));
  });

  afterEach(() => {
    watcher.dispose();
    vi.useRealTimers();
  });

  it("fires once when a running focus session reaches endTime", () => {
    watcher.setTimer(focus(60_000));
    vi.advanceTimersByTime(59_999);
    expect(done).toEqual([]);
    vi.advanceTimersByTime(1);
    expect(done).toEqual(["write"]);
    vi.advanceTimersByTime(10 * 60_000);
    expect(done).toEqual(["write"]);
  });

  it("fires only once when the renderer then reports idle (the doro waits to be logged)", () => {
    const s = focus(1000);
    watcher.setTimer(s);
    vi.advanceTimersByTime(1000);
    watcher.setTimer(idle);
    expect(done).toEqual(["write"]);
  });

  it("fires once when the renderer reports done after endTime, before its own timer did", () => {
    const s = focus(1000);
    watcher.setTimer(s);
    vi.setSystemTime(s.endTime! + 5);
    watcher.setTimer({ phase: "done", isPaused: false, task: "write" });
    watcher.setTimer({ phase: "done", isPaused: false, task: "write" });
    vi.advanceTimersByTime(5000);
    expect(done).toEqual(["write"]);
  });

  it("fires when idle arrives after endTime before its own timer did", () => {
    const s = focus(1000);
    watcher.setTimer(s);
    // The timer hasn't run yet (e.g. the Mac slept: Node timers don't count sleep).
    vi.setSystemTime(s.endTime! + 5);
    watcher.setTimer(idle);
    expect(done).toEqual(["write"]);
    vi.advanceTimersByTime(5000);
    expect(done).toEqual(["write"]);
  });

  it("doesn't fire for a cancelled doro", () => {
    watcher.setTimer(focus(60_000));
    vi.advanceTimersByTime(30_000);
    watcher.setTimer(idle);
    vi.advanceTimersByTime(60_000);
    expect(done).toEqual([]);
  });

  it("doesn't fire while paused, and counts from the new endTime after resume", () => {
    watcher.setTimer(focus(60_000));
    vi.advanceTimersByTime(10_000);
    watcher.setTimer(paused(50_000));
    vi.advanceTimersByTime(5 * 60_000);
    expect(done).toEqual([]);
    watcher.setTimer(focus(50_000));
    vi.advanceTimersByTime(49_999);
    expect(done).toEqual([]);
    vi.advanceTimersByTime(1);
    expect(done).toEqual(["write"]);
  });

  it("ignores repeats of the same state (the page re-sends it after a reload)", () => {
    const s = focus(60_000);
    watcher.setTimer(s);
    watcher.setTimer(idle); // reload: main resets to idle before endTime…
    watcher.setTimer(s); // …and the new page sends the same session again
    vi.advanceTimersByTime(60_000);
    expect(done).toEqual(["write"]);
    watcher.setTimer(s);
    vi.advanceTimersByTime(1000);
    expect(done).toEqual(["write"]);
  });

  it("fires right away for a session reported after its end", () => {
    const s = focus(1000);
    vi.setSystemTime(s.endTime! + 1);
    watcher.setTimer(s);
    vi.advanceTimersByTime(0);
    expect(done).toEqual(["write"]);
  });

  it("check() catches an end that passed while the Mac slept", () => {
    const s = focus(60_000);
    watcher.setTimer(s);
    vi.setSystemTime(s.endTime! + 60 * 60_000); // wall clock moved, Node's timer didn't
    watcher.check();
    expect(done).toEqual(["write"]);
  });

  it("check() does nothing before the end", () => {
    watcher.setTimer(focus(60_000));
    watcher.check();
    expect(done).toEqual([]);
  });

  it("a new doro after a finished one fires again", () => {
    watcher.setTimer(focus(1000, "one"));
    vi.advanceTimersByTime(1000);
    watcher.setTimer(idle);
    watcher.setTimer(focus(1000, "two"));
    vi.advanceTimersByTime(1000);
    expect(done).toEqual(["one", "two"]);
  });

  it("ignores break sessions and focus without an endTime", () => {
    watcher.setTimer({ ...focus(1000), phase: "break" });
    watcher.setTimer({ phase: "focus", isPaused: false, task: "x" });
    vi.advanceTimersByTime(60_000);
    watcher.setTimer(idle);
    expect(done).toEqual([]);
  });

  it("stops after dispose", () => {
    watcher.setTimer(focus(1000));
    watcher.dispose();
    vi.advanceTimersByTime(5000);
    watcher.setTimer(idle);
    watcher.check();
    expect(done).toEqual([]);
  });
});
