// Pure: builds the tray menu template from the timer state. Only type imports from
// electron, so it's unit-tested under Node.
import type { MenuItemConstructorOptions } from "electron";
import type { BlockerStatus } from "./blocker";
import type { DesktopTimerState, TrayCommand } from "./ipc";

export interface TrayMenuActions {
  /** Forwards pause / resume / stop / start to the renderer's timer. */
  command(cmd: TrayCommand): void;
  showWindow(): void;
  quit(): void;
  /**
   * Dev only: deep links can't reach an unpackaged app, so the tray offers to read a
   * copied doros://auth-callback URL from the clipboard instead.
   */
  pasteAuthCallback?: () => void;
  /** Switches between the countdown inside the tomato and the small tomato + text fallback. */
  setCountdownInTomato?: (on: boolean) => void;
  /** Packaged app only: adds or removes Doros from the macOS login items. */
  setLaunchAtLogin?: (on: boolean) => void;
  /** "Block Sites Now" / "Unblock Sites Now": blocks or unblocks right away, doro or not. */
  setBlockedNow?: (on: boolean) => void;
  /** "Block Sites During Focus": whether focus sessions block the sites (saved setting). */
  setBlockDuringFocus?: (on: boolean) => void;
  /** Explains how to install (or update) the root helper. */
  setUpBlocking?: () => void;
}

export interface TrayMenuOptions {
  countdownInTomato: boolean;
  /** Whether macOS opens Doros at login (read from the OS, not saved by Doros). */
  launchAtLogin?: boolean;
  /** The global Show Doros shortcut, if it registered; shown next to the item as a hint. */
  showShortcut?: string;
  /** Whether focus sessions block the sites. Default true. */
  blockDuringFocus?: boolean;
  /** Website blocking state; the section is left out without it. */
  blocking?: BlockerStatus;
}

const MAX_TASK_LABEL = 40;

function truncate(text: string, max: number): string {
  return text.length > max ? `${text.slice(0, max - 1)}…` : text;
}

export function buildTrayMenu(
  state: DesktopTimerState,
  actions: TrayMenuActions,
  options: TrayMenuOptions = { countdownInTomato: true },
): MenuItemConstructorOptions[] {
  const { setCountdownInTomato, setLaunchAtLogin } = actions;
  const launchAtLogin = options.launchAtLogin ?? false;
  const settingsItems: MenuItemConstructorOptions[] = [
    ...(setLaunchAtLogin
      ? [
          {
            label: "Launch at Login",
            type: "checkbox" as const,
            checked: launchAtLogin,
            click: () => setLaunchAtLogin(!launchAtLogin),
          },
        ]
      : []),
    ...(setCountdownInTomato
      ? [
          {
            label: "Countdown Inside Tomato",
            type: "checkbox" as const,
            checked: options.countdownInTomato,
            click: () => setCountdownInTomato(!options.countdownInTomato),
          },
        ]
      : []),
  ];

  const showItem: MenuItemConstructorOptions = { label: "Show Doros", click: () => actions.showWindow() };
  if (options.showShortcut) {
    // Only a hint: the shortcut itself is a globalShortcut registered by main.ts.
    showItem.accelerator = options.showShortcut;
    showItem.registerAccelerator = false;
  }

  const blockingItems = buildBlockingItems(actions, options.blocking, options.blockDuringFocus ?? true);

  const active = state.phase === "focus" || state.phase === "break";
  const task = truncate(state.task.trim() || "Doro", MAX_TASK_LABEL);

  const timerItems: MenuItemConstructorOptions[] = state.phase === "done"
    ? [
        { label: `✓ Done: ${task}`, enabled: false },
        // The new-doro page shows the finished doro's log form.
        { label: "Log Doro…", click: () => actions.command("start") },
      ]
    : active
    ? [
        { label: state.isPaused ? `⏸ Paused: ${task}` : `🍅 Focus: ${task}`, enabled: false },
        state.isPaused
          ? { label: "Resume", click: () => actions.command("resume") }
          : { label: "Pause", click: () => actions.command("pause") },
      ]
    : [{ label: "Start a Doro…", click: () => actions.command("start") }];

  return [
    ...timerItems,
    { label: "Cancel Doro", enabled: active, click: () => actions.command("stop") },
    { type: "separator" },
    showItem,
    ...(actions.pasteAuthCallback
      ? [{ label: "Paste Auth Callback URL (dev)", click: actions.pasteAuthCallback }]
      : []),
    { type: "separator" },
    ...(blockingItems.length ? [...blockingItems, { type: "separator" as const }] : []),
    ...settingsItems,
    { label: "Quit Doros", click: () => actions.quit() },
  ];
}

function buildBlockingItems(
  actions: TrayMenuActions,
  blocking: BlockerStatus | undefined,
  blockDuringFocus: boolean,
): MenuItemConstructorOptions[] {
  const { setBlockedNow, setBlockDuringFocus, setUpBlocking } = actions;
  if (!blocking || !setBlockedNow) return [];
  const usable = blocking.setup === "ready";
  const items: MenuItemConstructorOptions[] = [
    ...(setBlockDuringFocus
      ? [
          {
            label: "Block Sites During Focus",
            type: "checkbox" as const,
            checked: blockDuringFocus,
            enabled: usable,
            click: () => setBlockDuringFocus(!blockDuringFocus),
          },
        ]
      : []),
    // An action that follows the real state, so a doro's block can be lifted from here too.
    usable && blocking.blocked
      ? { label: "Unblock Sites Now", click: () => setBlockedNow(false) }
      : { label: "Block Sites Now", enabled: usable, click: () => setBlockedNow(true) },
  ];
  if (blocking.setup === "checking") {
    items.push({ label: "Sites Blocked: Checking…", enabled: false });
  } else if (usable) {
    const failed = blocking.error ? " (last change failed)" : "";
    items.push({ label: `Sites Blocked: ${blocking.blocked ? "Yes" : "No"}${failed}`, enabled: false });
  }
  if (setUpBlocking && blocking.setup === "missing") {
    items.push({ label: "Set Up Site Blocking…", click: () => setUpBlocking() });
  } else if (setUpBlocking && usable && blocking.outdated) {
    items.push({ label: "Update Site Blocking…", click: () => setUpBlocking() });
  }
  return items;
}
