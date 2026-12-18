# Doros for macOS · Electron to Electrobun

**Status — proposed.** Build a small, signed Electrobun prototype first. Keep shipping Electron until the prototype proves that the live site can use the desktop bridge safely and that the installed app is meaningfully smaller.

## Why try Electrobun first?

Only three files import Electron at runtime. They are [main.ts](../electron/main.ts), [preload.ts](../electron/preload.ts) and [tray.ts](../electron/tray.ts). The menu builder has one Electron type import. Most of the work in [the original desktop plan](DESKTOP_APP_PLAN.md) is already implemented, including site blocking, the completion notification and the app icon. Keeping TypeScript lets us carry those behaviors and their Vitest tests forward.

Use [Electrobun with Bun](https://docs.electrobun.dev/electrobun/guides/native-main-process/) and the macOS system WebKit view. Leave bundled Chromium (CEF) out. Keep npm, Vite, React and Supabase as they are. Consider [Tauri v2](https://v2.tauri.app/security/capabilities/) if the remote bridge cannot be isolated, the size savings are small, or matching macOS behavior requires extensive native code. Tauri provides explicit remote capabilities and would require a Rust implementation of the native shell.

**Size is an open question.** At commit `6dac818`, the local Electron build measured 268,624 KiB (about 262 MiB) with `du -sk release/mac-arm64/Doros.app`. The suggested 12–15 MB Electrobun figure is unverified for an installed Doros bundle. Compare unpacked arm64 apps on the same Mac. Report compressed download size separately.

## 1. Prove the risky parts before moving files

- [ ] Pin the Electrobun SDK, build tool and Bun versions. Create a separate `desktop/electrobun/` project with its own strict TypeScript config and proposed root scripts `desktop:eb:dev` and `desktop:eb:build`. Leave `desktop:dev` and `desktop:build` pointing at Electron.
- [ ] Build a personal-use, ad-hoc signed arm64 test app with a distinct bundle ID, data directory and test URL scheme. Use fake timer snapshots, synthetic callbacks and a fake helper. Keep the test build from registering for `doros://`, changing login items or modifying site blocking.
- [ ] Load the unchanged Vite app on `http://localhost:5173` in development and `https://crush.quest` in the packaged app. Test an actual React mount, page reload, external link and sign-in button. Verify the bridge exists before React reads it.
- [ ] Show a red tomato, change the image every second through the last minute, hide the window, pause and resume from the menu, then reopen from the Dock. Confirm the same document and timer survive. Test notification delivery **and click handling** in the signed build.
- [ ] Record the installed size, cold launch to usable UI, idle memory, and memory and CPU during a hidden countdown. Include the associated WebKit or Chromium processes. Repeat the same workload with Electron. Recheck with all assets bundled in step 5.

### The bridge is the first decision point

Electrobun's [BrowserWindow guidance](https://docs.electrobun.dev/electrobun/apis/browser-window/) recommends sandboxing remote pages. Its sandbox disables typed RPC. [BrowserView](https://docs.electrobun.dev/electrobun/apis/browser-view/) documents main-frame preloads and navigation controls. Verify what the pinned release supports before assuming Electron's preload can be translated directly.

1. Start sandboxed. Test whether the supported preload and event interfaces can implement the four methods below with a verifiable sender. Enforce the allowed origin in the native navigation policy from the first load. Restrict development overrides to explicitly configured local origins.
2. Accept messages only from the current main document of the Doros window. Validate inputs in the main process. Reject unexpected origins, subframes, stale documents, redirects to other sites and arbitrary URL schemes. Route approved external HTTP(S) links to the system browser. Exercise these cases with local test pages and dummy values.
3. Expose only the [existing renderer contract](../src/types/desktop.d.ts). Keep filesystem, process execution, clipboard, arbitrary RPC and helper commands inaccessible to page code. Never log or persist callback URLs or tokens.
4. If the framework cannot enforce that boundary, stop the Electrobun trial and evaluate Tauri's scoped remote permissions against the same tests. Do not disable sandboxing just to get RPC working.

| Existing method | Required behavior |
| --- | --- |
| `updateTimer(state)` | Validate with `parseTimerState`. Send the same snapshot to the tray, blocker and completion watcher. |
| `onTrayCommand(cb)` | Return an unsubscribe function. Forward pause, resume, stop and start once. Show and focus the window for start. Handle show locally. |
| `openExternal(url)` | Validate the URL in the main process and open the browser for OAuth. |
| `onAuthCallback(cb)` | Subscribe before signaling readiness. Deliver the latest pending callback once. Return an unsubscribe function and clear readiness on document replacement. |

**Proceed when** the signed prototype passes the bridge checks, preserves hidden timer control, and shows enough measured savings to justify the port. Record any missing native features and the cost of a workaround before committing to the switch.

## 2. Reuse the existing TypeScript

Keep the current files in place during the trial. Import reusable modules directly where practical. After the trial, move shared code and tests together, keeping Electron buildable until cutover. Update its TypeScript `rootDir`, output paths and packaging together if shared imports cross the existing `electron/` boundary.

| Current path under `electron/` | Destination and work |
| --- | --- |
| `main.ts` | `desktop/electrobun/main.ts` wires window lifecycle, login, notifications, settings and helper adapters. |
| `preload.ts`, `ipc.ts` | Replace Electron transport in `desktop/electrobun/bridge.ts`. Reuse the types in `src/types/desktop.d.ts` through type-only imports. Keep Electron channel names private to the old adapter. |
| `tray.ts`, `trayMenu.ts` | Adapt the native tray in `desktop/electrobun/tray.ts`. Make `desktop/shared/trayMenu.ts` return plain menu descriptions with stable action IDs. Test conversion to native checkboxes, separators and enabled states. |
| `countdown.ts`, `deepLink.ts`, `doneNotice.ts`, `settings.ts` | Move to `desktop/shared/` with existing tests. Preserve timestamp math, pending callbacks, completion deduplication and JSON defaults. |
| `tomatoIcon.ts` | Keep SVG generation and snapshots. Test PNG rendering in the packaged Bun runtime or generate PNGs at build time. |
| `blocker.ts` | Reuse the state machine and fake-runner tests. Isolate process execution and file inspection in a Bun-compatible adapter. |
| `blocklist.ts`, `hostsFile.ts`, `helperScript.ts`, `helper/generate.ts`, `helper/*.sh` | Keep the existing generator, shell scripts and tests together under `desktop/`. Preserve relative paths and compare generated helper bytes before and after the move. |
| `icon/appIcon.ts`, `icon/generate.ts`, `assets/` | Retain build-time artwork, the tomato app icon and static tray fallback. Adapt resource paths and both npm generator scripts. |
| `__tests__/`, `tsconfig.json`, `README.md` | Keep Vitest and Node for shared tests. Add adapter tests, a separate desktop type check and updated macOS setup instructions. |

## 3. Match the macOS behavior

- [ ] **Window and login.** Preserve the 1200 × 860 window, 380 × 500 minimum, hide on close, single instance, Dock reopen and explicit Quit. Use [application events](https://docs.electrobun.dev/electrobun/apis/events/) for reopen and URL delivery. Test warm launch, cold launch, reload during login and cancelled login. Preserve the dev-only paste fallback. Keep the existing Supabase implicit flow and all session handling in React.
- [ ] **Tray.** Use [Tray](https://docs.electrobun.dev/electrobun/apis/tray/) with `template: false`. Its image setter takes a path. Try pre-rendering numbered PNGs with the existing generator to avoid a native runtime dependency. Cover long sessions, Retina scaling, idle, dimmed pause, green done badge, exact-time tooltip and the static tomato with `MM:SS`. Bound the cache and avoid rewriting files every tick.
- [ ] **Timer.** React owns the session. Derive time left from `endTime` or `pausedTimeLeft`. Refresh after wake. Test the 1:00 → 59 transition, sleep past zero, reload, pause, cancel, log and discard. A correct native countdown alone does not prove that a hidden WebKit page processed a command. Check the React state on reopen.
- [ ] **Notifications.** Reuse the completion watcher. Show one “Doro done 🍅” notice when the window is out of focus. Suppress it on cancellation, pause and foreground completion. Verify clicking opens `/create-doro` with the finished task. The [notification API](https://docs.electrobun.dev/electrobun/apis/utils/) documents display. Treat click routing as unproven until tested.
- [ ] **Preferences.** Import only validated `countdownInTomato` and `blockDuringFocus` values from Electron's `doros-settings.json` on first run. Leave the original file intact. Test the ⌥⌘D shortcut, registration conflicts and packaged-only Launch at Login. Read back the OS state and avoid duplicate login items.

## 4. Preserve site blocking

- [ ] Bundle the three existing helper scripts as readable resources. Verify the installed helper against the bundled copy. A matching installation with working permissions should need no reinstall. Preserve setup, update, Copy Command and Check Again.
- [ ] Keep a fixed executable and arguments. Only the desktop adapter may invoke `/usr/bin/sudo -n /Library/PrivilegedHelperTools/doros-block` with one of `status`, `on` or `off`. No shell interpolation, password prompts or direct edits to `/etc/hosts` or `/etc/sudoers.d`. Installation remains a manual user action.
- [ ] Test serialized calls, missing and outdated helpers, failures, timeouts, automatic blocking during running focus, manual overrides, the 3-second unblock delay and 15-second startup cleanup window. Recheck after sleep. Keep the [existing limitations](../electron/README.md#known-limitations) documented.
- [ ] On quit, stop new work, settle in-flight changes and attempt a bounded final unblock. Electrobun's [quit event](https://docs.electrobun.dev/electrobun/apis/events/) does not await promises. Cancel quit synchronously if cleanup is pending, then retry once cleanup finishes. Test quitting during a pending block and recovering after a crash with a fake helper.

## 5. Verify, switch and keep a rollback

At `6dac818`, all **207 tests in 15 files** passed in the focused baseline below. Write failing tests for new adapter behavior first. Run the equivalent suite after moving files, then run the full suite, both desktop type checks, the web type check and the Vite build. Compare unrelated failures with a fresh baseline.

```sh
npm test -- --run electron/__tests__ \
  src/lib/__tests__/desktopBridge.test.ts \
  src/hooks/__tests__/useDesktopTimerSync.test.tsx \
  src/hooks/__tests__/useDesktopAuthCallback.test.tsx \
  src/components/__tests__/Login.test.tsx \
  src/components/__tests__/DesktopTimerSync.test.tsx
```

- [ ] Verify the production bundle signature, icon and helper resources. Repeat the size and memory comparison. Test the live site in WebKit, including Google login, image upload, logging a doro and signing out. Confirm the ordinary browser still works with `window.doros` undefined.
- [ ] Finish or discard any active or unlogged doro before switching. Expect a fresh sign-in because WebKit has a separate profile. Leave Electron's profile untouched. Keep the previous signed app archived and retain the last working Electron commit.
- [ ] Quit Electron and verify sites are unblocked before testing the replacement. Only one installed build should own `com.doros.desktop`, `doros://`, the shortcut and the real helper. Test actual callback routing, login items, notifications and blocking with the production identity.
- [ ] Once verified, redirect `desktop:dev` and `desktop:build`, update `AGENTS.md` and desktop documentation, and remove Electron-only dependencies, build files and Netlify settings in a separate cleanup commit. Keep the original desktop plan as implementation history.

**Rollback** — Quit the replacement, confirm blocking is off, disable its login item and restore the archived Electron app. Recheck callback routing, the shortcut and login at launch. Restore the previous desktop scripts from the last working commit if needed. The web deployment, database and installed helper remain unchanged.
