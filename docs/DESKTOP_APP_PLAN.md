# Doros Desktop: Agentic Build Plan

A macOS desktop version of Doros (Crush Quest). It runs the **same web app, against the same
Supabase database, with the same features**. On top of that, Electron adds:

1. A red tomato in the macOS menu bar with the countdown drawn inside it.
2. Blocking of distracting websites while a focus session runs.

This plan is meant for a coding agent (Claude Code) to carry out phase by phase. Each phase has
tasks, a definition of done, and how to check it. Do the phases in order and commit after each one.
**Stop and hand off to the user** at every step marked 🧑. Those steps need `sudo`, a macOS
permission dialog, or the Supabase dashboard.

### Progress (branch `desktop-app`)
| Phase | Status |
|---|---|
| 1. Electron shell | ✅ done (`aa8cdcc`) |
| 2. Login via system browser + `doros://` | ✅ done (`7fbda77`), user-verified |
| 3. Timer sync + tray Pause/Resume/Cancel/Start | ✅ done (`2f48691`), user-verified |
| 4. Tomato with the countdown inside it | ✅ done (`b7da574`), user-verified |
| 5. Tray menu | ✅ done (`8d6c50e`), user-verified (blocking items belong to Phase 6) |
| 6. Website blocking | ✅ done (6a+6b `63a0a3a`, 6c+6d `210041c`), user-verified; follow-up: tabs open before the block keep working (see 6c+6d notes) |
| 7. Notifications and packaging | ⏳ 7.1 notification ✅ (`dd5ee3c`), user-verified; 7.2 tomato `.icns` ✅ (`5ad1cf8`); 7.3 🧑 install + final check (steps in 7.3 status) |

---

## 0. Decisions (already made, don't revisit)

| Topic | Decision | Why |
|---|---|---|
| Repo | **Inside `doros-supa`**, in a new top-level `electron/` folder. No workspaces and no monorepo. | The desktop window *is* the web app. Keeping both in one repo means one codebase, one feature set, and one set of types and queries. |
| Electron's role | A thin shell. The main process owns the **tray, the site blocker, OAuth deep links, and window lifecycle**. All Doros features stay in the React app. | Nothing gets duplicated, and new web features show up in the desktop app automatically. |
| What the window loads | Dev: `http://localhost:5173` (Vite). Packaged: the **live site `https://crush.quest`**. Both are set by `DOROS_URL`. | Avoids `file://` and `BrowserRouter` routing problems. The desktop app stays in sync with web deploys. Doros needs Supabase anyway, so there's no offline case to support. |
| Timer source of truth | **Stays in the React app** (the existing `CreateDoro` timer). The renderer pushes `{ endTime, pausedTimeLeft, isPaused, task }` to the main process over IPC. The main process draws the tray from that. | Logging a doro (task, image upload, Supabase insert) already works there. The tray is a view of that timer plus remote controls for it. |
| Bridge | A `preload` script exposes a small typed `window.doros` API (`contextIsolation: true`, `nodeIntegration: false`). The web app checks `if (window.doros)`. In a normal browser it's `undefined` and nothing changes. | One build serves the web and the desktop app. |
| Login | Google OAuth opens in the **system browser**, then comes back to the app through the deep link `doros://auth-callback`. The renderer calls `supabase.auth.setSession(...)`. | Google blocks OAuth sign-in inside embedded Electron windows. |
| Tomato and countdown | Render an SVG (round tomato plus minutes left, seconds in the last minute; changed in Phase 4 at the user's request, was `MM:SS` in a wide tomato) to PNG with `@resvg/resvg-js`, then `tray.setImage()` | macOS template images are monochrome, and the tomato must be red. |
| Website blocking | Edit `/etc/hosts` through a root-owned helper script allowed by a `sudoers.d` rule | Works in every browser and needs no extension. Blocking by IP with `pf` fails because these sites sit behind CDNs. |
| When to block | Only while a **focus** timer is running, plus a manual "Block sites now" toggle in the tray | Default Pomodoro behavior. |
| Closing the window | **Hides** it, so the timer keeps running in the hidden renderer. Quit is in the tray menu. | The tray needs the renderer to stay alive. |
| Scope | **Personal use, one Mac.** No Apple certificate, notarization, auto-update, or Windows/Linux support. (Phase 7: the build is **ad-hoc** signed, `identity: "-"`, because macOS won't deliver notifications to an unsigned app.) | That's what was asked for. |

### Block list

```ts
// electron/blocklist.ts
export const BLOCKED_DOMAINS = [
  "insideevs.com", "www.insideevs.com",
  "electrek.co", "www.electrek.co",
  "macrumors.com", "www.macrumors.com", "forums.macrumors.com",
  "reddit.com", "www.reddit.com", "old.reddit.com", "new.reddit.com",
  "np.reddit.com", "i.reddit.com", "m.reddit.com",
  "news.ycombinator.com",
];
```

---

## Architecture

```
doros-supa/
  src/                          # existing React app (web + desktop renderer)
    types/desktop.d.ts          # NEW: `window.doros?: DorosBridge` type
    lib/desktopBridge.ts        # NEW: isDesktop(), getDesktopBridge(), parseAuthCallback()
    hooks/useDesktopAuthCallback.ts # NEW: doros://auth-callback → supabase.auth.setSession
    hooks/useDesktopTimerSync.ts# NEW: pushes timer state to main, handles tray commands
    hooks/useTimerControls.ts   # NEW: pause/resume/stop, moved unchanged out of CreateDoro
    components/DesktopTimerSync.tsx # NEW: renders nothing; mounted in Home (desktop only)
    components/CreateDoro.tsx   # CHANGED: uses useTimerControls()
    components/Login.tsx        # CHANGED: desktop path uses the system browser + deep link
  electron/                     # NEW: main process, compiled with tsc to electron-dist/
    tsconfig.json               # module: commonjs (or ESM), target node, outDir ../electron-dist
    main.ts                     # app lifecycle, window, tray, IPC, deep links
    preload.ts                  # contextBridge.exposeInMainWorld("doros", …)
    ipc.ts                      # channel names + payload types (shared with src/types/desktop.d.ts)
    tray.ts                     # tray image + menu, rebuilt on every state change
    trayMenu.ts                 # pure: buildTrayMenu(state, actions, settings) → menu template
    settings.ts                 # pure: parseSettings() for userData/doros-settings.json (Phase 4)
    deepLink.ts                 # pure: isAuthCallbackUrl(), AuthCallbackRelay (buffers until renderer listens)
    tomatoIcon.ts               # pure: buildSvg(text, variant) → string; renderPng() → PNG (tray.ts → nativeImage)
    countdown.ts                # pure: remainingMs(timerState, now), formatMMSS(ms)
    doneNotice.ts               # pure: createDoneWatcher() + doneNotice(task) for "Doro done 🍅" (Phase 7)
    hostsFile.ts                # pure: addBlock(text, domains) / removeBlock(text)
    blocker.ts                  # shouldBlock() + createBlocker(): sudo -n /Library/PrivilegedHelperTools/doros-block on|off|status
    README.md                   # desktop setup, site blocking, known limitations (Phase 6d)
    blocklist.ts
    helperScript.ts             # pure: buildHelperScript(domains) → doros-block.sh (Phase 6)
  electron/icon/                # build-time, run with tsx (Phase 7)
    appIcon.ts                  # pure: buildAppIconSvg(), ICONSET sizes
    generate.ts                 # `npm run icon:generate` → electron/assets/icon.icns (resvg + iconutil)
    __tests__/                  # vitest: countdown, hostsFile, tomatoIcon
  electron/helper/
    doros-block.sh              # generated from blocklist.ts (`npm run helper:generate`), committed
    generate.ts                 # the generator (run with tsx)
    install-helper.sh           # 🧑 one-time sudo install
    uninstall-helper.sh
  electron-builder.yml          # mac target, appId com.doros.desktop, protocol "doros"
```

### Bridge API (the contract between the two halves)

```ts
// src/types/desktop.d.ts  (and mirrored by electron/ipc.ts)
export interface DesktopTimerState {
  phase: "idle" | "focus" | "break";
  endTime?: number;            // epoch ms while running
  pausedTimeLeft?: number;     // ms while paused
  isPaused: boolean;
  task: string;
}
export type TrayCommand = "pause" | "resume" | "stop" | "show" | "start"; // "start" added in Phase 3

export interface DorosBridge {
  updateTimer(state: DesktopTimerState): void;              // renderer → main
  onTrayCommand(cb: (cmd: TrayCommand) => void): () => void; // main → renderer (returns unsubscribe)
  openExternal(url: string): void;                           // for the OAuth URL
  onAuthCallback(cb: (url: string) => void): () => void;     // deep link → renderer
}
declare global { interface Window { doros?: DorosBridge } }
```

### Data flow

```
React CreateDoro timer ──updateTimer()──▶ main
                                         ├─▶ every 1s: countdown → tomatoIcon → tray.setImage()
                                         ├─▶ phase focus & running → blocker.on()
                                         │   otherwise (and manual toggle off) → blocker.off()
                                         └─▶ Notification when endTime passes (if window hidden)
Tray menu click ──onTrayCommand()──▶ React (pause/resume/stop via existing timer handlers)
Logging the doro: unchanged. The existing React + React Query mutation inserts into Supabase.
```

### Testing notes
- **Doros last 30 seconds against local Vite** (`DEV_SHORT_TIMER_SECONDS` in `CreateDoro`; was 5 s,
  too short to try a blocked site during a doro). `.env` has `VITE_DEV_SHORT_TIMER=true`, and
  `CreateDoro` honours it only when `import.meta.env.DEV`, so `vite build` and crush.quest stay
  at 25 minutes. For 25-minute doros against a local server without touching dev, serve a
  production build: `npm run build && npx vite preview --port 4173` (see 7.3). Handy for a full run (tray countdown, blocking in Phase 6, the "done"
  notification in Phase 7). Seed `localStorage["timerState"]` with a later `endTime` when a
  longer session is needed.
- The packaged app can be pointed at local Vite until desktop changes are deployed:
  `DOROS_URL=http://localhost:5173 env -u ELECTRON_RUN_AS_NODE release/mac-arm64/Doros.app/Contents/MacOS/Doros`.
- Seed a 25-minute doro from DevTools (⌥⌘I) in the logged-in window:
  `localStorage.setItem("timerState", JSON.stringify({ endTime: Date.now() + 25*60*1000, task: "Test", isPaused: false, originalDuration: 25*60*1000, launchAt: new Date().toISOString() })); location.reload();`
- **Agent test instance while the user's app is running:** the agent may not quit the user's app,
  and the single-instance lock would just focus it. Launch a second copy with its own profile:
  add `--user-data-dir=<scratchpad>/profile --remote-debugging-port=9333 --inspect=9334`. That
  profile is logged out, but `window.doros.updateTimer(...)` works on the login page, so the tray
  can be driven over CDP. In main, load modules by absolute path
  (`process.mainModule.require(process.resourcesPath + "/app.asar/electron-dist/x.js")`). Quit it
  with `app.quit()` over the inspector.
- **Blocking probes (no root needed except `sudo -n` on the helper):**
  `sudo -n /Library/PrivilegedHelperTools/doros-block status`, `grep -c DOROS /etc/hosts`,
  `dscacheutil -q host -a name www.reddit.com`, `curl -s -o /dev/null -w '%{http_code}' https://www.reddit.com/`.
  Back up `/etc/hosts` to the scratchpad first and `cmp` at the end; quitting the test copy unblocks.
- **Reading the real tray menu:** over the main inspector, wrap `Menu.buildFromTemplate` to keep the
  templates, then make the menu rebuild with `window.doros.updateTimer(...)`. A kept item's `click()`
  works like a real menu click.
- **Is the tray item there?** On the MacBook the notch can hide it. Without accessibility
  permission, list status item windows with JXA
  (`osascript -l JavaScript`, `ObjC.import("CoreGraphics")`, `CGWindowListCopyWindowInfo`):
  the Doros window at layer 25 with `kCGWindowIsOnscreen` false means hidden by the notch. The
  user fixes it once by making room and ⌘-dragging the tomato right (macOS remembers). (`swift`
  scripts don't work on this Mac: broken Command Line Tools module maps.)

---

## Phase 1: Electron shell that loads Doros ✅ DONE (commit `aa8cdcc`)

**Tasks**
1. Add dev dependencies: `electron`, `electron-builder`, `@resvg/resvg-js`, `concurrently`, `wait-on`.
2. Create `electron/main.ts`, `electron/preload.ts`, and `electron/tsconfig.json`, compiling to `electron-dist/`.
   Set `"main": "electron-dist/main.js"` in `package.json`.
3. `BrowserWindow` loads `process.env.DOROS_URL ?? "https://crush.quest"` with the preload script,
   `contextIsolation: true`, `nodeIntegration: false`, and `sandbox: true`.
   Open any non-Doros link in the system browser (`setWindowOpenHandler` → `shell.openExternal`).
4. Hide the window on close instead of quitting. Keep **both** a Dock icon and the menu bar tray (decided). Do not call `app.dock.hide()` or set `LSUIElement`. Clicking the Dock icon (`app.on("activate")`) shows the window.
   Use `app.requestSingleInstanceLock()`.
5. Add a static tomato tray icon with a menu: **Show Doros**, **Quit**.
6. Add scripts:
   - `desktop:dev`: `concurrently "vite" "tsc -p electron -w" "wait-on http://localhost:5173 && DOROS_URL=http://localhost:5173 electron ."`
   - `desktop:build`: `tsc -p electron && electron-builder --mac`
7. **Keep the Netlify web build unaffected:** add `ELECTRON_SKIP_BINARY_DOWNLOAD = "1"` to `netlify.toml`
   build environment. Add `electron-dist/` and `release/` to `.gitignore`. Exclude `electron/` from
   the root `tsconfig.json` and give it its own.
8. Add an "Electron" section to `AGENTS.md`. `electron/` is Node main-process code, so the React
   Query and Tailwind rules don't apply there. Renderer-side desktop code in `src/` still follows them.

**Done when:** `npm run desktop:dev` opens a window running Doros from Vite (you may not be able
to log in yet), the tray shows a tomato, and `npm run build`, `npm test` and `npx tsc --noEmit` still pass.

**Status / deviations from the plan (Phase 1):**
- ✅ Verified: dev window loads Vite, packaged `.app` loads https://crush.quest, `window.doros` has
  all 4 methods, no `require`/`process` in the page, close hides, Dock click re-shows, second
  launch focuses the first, tomato visible in the menu bar (hidden behind the MacBook notch when
  that menu bar is crowded).
- `electron-dist/package.json` (`"type": "commonjs"`) is committed (gitignore exception), because
  the repo root is `"type": "module"` and the main process compiles to CommonJS.
- `desktop:dev` runs Electron with `env -u ELECTRON_RUN_AS_NODE` (VS Code sets it) and also waits
  for `electron-dist/main.js`.
- `backgroundThrottling: false` so the hidden renderer's timer isn't throttled.
- Static tray icon is committed PNGs (`electron/assets/trayTomato{,@2x}.png`), generated once from
  `trayTomato.svg` with resvg.
- `electron-builder.yml` already exists (`mac.target: dir`, `identity: null`) and **excludes
  `node_modules/**`** (402 MB → 271 MB). Phase 4 must add `@resvg/resvg-js` +
  `@resvg/resvg-js-darwin-arm64` back to `files` (and `asarUnpack` the `.node` binary), and move
  `@resvg/resvg-js` to `dependencies`. (✅ Done in Phase 4.)
- Pre-existing on `dev` before this work: 20 failing tests (7 files) and 175 `tsc --noEmit` errors.
  Each phase is checked for **no new** failures/errors rather than all-green.

---

## Phase 2: Login inside the desktop app ✅ DONE (commit `7fbda77`)

Google refuses OAuth inside an embedded Electron window, so desktop login goes through the system browser.

**Tasks**
1. Register the `doros` protocol: `app.setAsDefaultProtocolClient("doros")`, and declare it in
   `electron-builder.yml` (`protocols`). Handle `app.on("open-url")`: forward the URL to the renderer
   (`onAuthCallback`) and show the window.
2. In `Login.tsx`, if `isDesktop()`:
   ```ts
   const { data } = await supabase.auth.signInWithOAuth({
     provider: "google",
     options: { redirectTo: "doros://auth-callback", skipBrowserRedirect: true,
                queryParams: { access_type: "offline" } },
   });
   window.doros!.openExternal(data.url);
   ```
   Otherwise keep the current web flow untouched.
3. Add `src/hooks/useDesktopAuthCallback.ts`, mounted once near `AuthProvider`. On a callback URL,
   parse `access_token` and `refresh_token` from the hash, then call `supabase.auth.setSession(...)`.
   The existing `AuthContext` takes it from there.
   (The client uses the default implicit flow. Don't switch the shared client to PKCE, because that
   changes the live web login.)
4. ✅ DONE by the user. `doros://auth-callback` is already in **Supabase → Authentication → URL Configuration → Redirect URLs**. Don't ask again.
5. Tests: `Login` renders the desktop branch when `window.doros` is mocked and calls `openExternal`
   with the OAuth URL. The web branch is unchanged. `useDesktopAuthCallback` calls `setSession` with
   the parsed tokens.

**Note:** macOS deep links only work reliably from a packaged `.app`. Test this phase with
`npm run desktop:build` and open `release/mac*/Doros.app`. In dev, a fallback is acceptable:
paste the callback URL into a hidden menu item.

**Done when:** in the packaged app, you click Sign in with Google, the system browser opens, you
return to the app logged in as the same user as on the web, and the feed and leaderboard load from Supabase.

**Status / deviations from the plan (Phase 2):**
- ✅ Verified by the agent: dev window over CDP (Sign in calls `openExternal` with the Supabase
  `/authorize` URL, `provider=google`, `redirect_to=doros://auth-callback`; a fake callback reaches
  `setSession`; other `doros://` URLs are ignored; a link that arrives mid-reload is held and
  delivered once the new page subscribes). Packaged app: Info.plist has `CFBundleURLSchemes: doros`,
  `isDefaultProtocolClient("doros")` is true, and a real `open "doros://auth-callback#…"` reaches
  the hidden window, shows it, and runs `setSession`.
- ✅ Verified by the user (2026-11-21): real Google sign-in in the packaged app (pointed at local
  Vite) opened the system browser and came back logged in.
- **The packaged app loads https://crush.quest, which won't have the desktop `Login` branch until
  this is merged and deployed.** Until then, test the packaged app against local Vite:
  `DOROS_URL=http://localhost:5173 release/mac-arm64/Doros.app/Contents/MacOS/Doros`.
  On crush.quest today, Sign in inside the desktop window still runs the web flow (Google blocks it).
- Deep links can arrive before the page is listening (cold start, reload). `electron/deepLink.ts`
  `AuthCallbackRelay` holds the latest URL until the preload says the page subscribed. That is a new
  internal IPC channel `doros:auth-callback-ready` (preload → main). The `DorosBridge` API is unchanged.
- `setAsDefaultProtocolClient("doros")` runs **only when packaged**. Unpackaged, it would register the
  generic Electron.app as the `doros://` handler. Dev fallback: the tray menu shows
  **Paste Auth Callback URL (dev)**, which reads a copied `doros://auth-callback#…` URL from the clipboard.
  (In Electron 45 `clipboard.readText()` returns a Promise.)
- `isDesktop()`, `getDesktopBridge()` and `parseAuthCallback()` live in `src/lib/desktopBridge.ts`
  now (Phase 3 extends it). `src/types/desktop.d.ts` mirrors `electron/ipc.ts`.
- `useDesktopAuthCallback()` is called at the top of `App` (outside `AuthProvider`, since it only
  needs the Supabase client). Errors use the same `alert("Failed to login. Please try again.")`
  as the web login.
- `src/__tests__/setup.ts` now guards its `window` mocks, so `// @vitest-environment node` tests
  in `electron/__tests__/` can load (before this they crashed on `window`).
- Checks: 20 failing tests / 175 `tsc` errors, the same as the baseline (24 new tests pass);
  `tsc -p electron` clean; `npm run build` OK.

---

## Phase 3: Timer sync (renderer → tray) ✅ DONE (commit `2f48691`)

**Tasks**
1. Read `CreateDoro.tsx` first. Find where `TimerState` (`endTime`, `pausedTimeLeft`, `isPaused`,
   `task`) lives, and the existing pause, resume and stop handlers. Don't restructure the timer.
2. Write `src/lib/desktopBridge.ts` and `src/hooks/useDesktopTimerSync.ts` (TDD):
   - On every timer state change, call `window.doros?.updateTimer(mapped)`.
   - Subscribe to `onTrayCommand` and call the existing handlers. Unsubscribe on unmount.
   - In a browser (`window.doros` undefined) it does nothing.
3. Also send break state if the web app has a break timer. If it doesn't, desktop phases are
   `idle` and `focus` only. Don't invent a break feature in this plan.
4. In `electron/countdown.ts` (pure, TDD), write `remainingMs(state, now)` and `formatMMSS(ms)`.
   Tests: a running session, a paused session, a session past its end (clamp to 0), and a large
   time jump (Mac asleep). It computes from `endTime`, never from counting ticks.
5. The main process stores the last state and re-renders the tray every second while running.
   On `powerMonitor` `resume`, it renders right away.

**Done when:** starting a doro in the window shows the countdown in the tray. Pause, resume and stop
from the tray change the timer in the window. The browser web app behaves exactly as before.

**Status / deviations from the plan (Phase 3):**
- **The timer doesn't live in `CreateDoro`.** State and the 1 s tick are in `Home` (the `DoroContext`
  provider, mounted on every logged-in page), saved in `localStorage["timerState"]`. Only the
  pause/resume/stop handlers were in `CreateDoro`, which is mounted on `/create-doro` alone. So:
  the three handlers moved **unchanged** into `hooks/useTimerControls.ts` (CreateDoro uses it), and
  `components/DesktopTimerSync.tsx` (renders nothing) is mounted inside `DoroProvider` in `Home`
  as `{isDesktop() && <DesktopTimerSync />}`. Tray commands work on any page, window hidden or not,
  and the web app renders nothing new.
- `toDesktopTimerState()` / `readSavedTimerTimes()` (in `lib/desktopBridge.ts`) map context +
  saved timer to the bridge state. No break timer in the web app, so phases are `idle`/`focus`.
  A finished doro waiting to be logged is `idle`. The hook only sends when the state changes
  (not every tick) and sends `idle` on unmount.
- **Tray menu items pulled forward from Phase 5 (user request):** `Start a Doro…` (idle) /
  `Pause` / `Resume`, `Cancel Doro` (disabled when idle), and a disabled `🍅 Focus: <task>` /
  `⏸ Paused: <task>` status line. Built by pure `electron/trayMenu.ts`. The menu is rebuilt only
  when phase/paused/task change.
- New `TrayCommand` `"start"`: main shows the window and the renderer navigates to
  `/create-doro` (a doro needs a task name, so it can't start from the tray). Pause/resume/cancel
  don't show the window.
- Countdown is `tray.setTitle("24:13", { fontType: "monospacedDigit" })` next to the static
  tomato (`⏸ 24:13` while paused) until Phase 4 draws it inside the tomato. Ticks every 1 s only
  while running; redraws on `powerMonitor` `resume`.
- Main validates `updateTimer` payloads (`parseTimerState`, task capped at 200 chars) and resets
  the tray to idle on a main-frame navigation (the new page re-sends its state).
- ✅ Verified (packaged app → local Vite, over CDP): a running doro shows `24:55` in the menu bar
  (screenshot); with the window hidden on the feed page, `pause` → banner "Pomodoro Paused" and
  saved `pausedTimeLeft`; `resume` → new `endTime`; `cancel` → timer cleared, tray idle, window
  stays hidden; `start` → `/create-doro`. Commands were sent over the same IPC channel the menu
  uses; the native menu clicks themselves were left for the user (menu template is unit-tested).
- ✅ Verified by the user (2026-11-21): Start a Doro…, Pause/Resume and Cancel from the real tray
  menu work (with the 5 s dev timer, see Testing notes).
- Checks: 20 failing tests / 175 `tsc` errors (identical set) as the baseline, +40 new passing
  tests; `tsc -p electron` clean; `npm run build` OK.

---

## Phase 4: Tomato with the countdown inside it ✅ DONE (commit `b7da574`)

**Tasks**
1. Write `tomatoIcon.ts → buildSvg(text, variant)`. Draw a wide red tomato (`#E53935` body,
   green `#43A047` leaf) about **44×22 pt**, with bold white centered text (about 11 pt, thin dark stroke).
   Variants: `focus` (red), `paused` (dimmed, `⏸`), `idle` (plain tomato, no text).
2. Write `render(text, variant) → nativeImage`. Rasterize at 2× (88×44 px) with resvg
   (`font: { loadSystemFonts: true }`), then `nativeImage.createFromBuffer(png, { scaleFactor: 2 })`.
   Do **not** use template images. Cache the results by `text + variant`.
3. Fallback setting: a small tomato plus `tray.setTitle("24:13")` if text inside the tomato is
   unreadable on non-Retina screens.
4. Tests: the SVG contains the text and the correct fills for each variant. Add snapshot tests.

**Done when:** 🧑 the user confirms the tomato countdown looks crisp in light and dark menu bars.

**Status / deviations from the plan (Phase 4):**
- **resvg loads only Helvetica Neue, not every system font.** `loadSystemFonts: true` took ~1.8 s
  per render (it scans every font on the Mac), far too slow for a 1 s tick on the main thread.
  `fontFiles: ["/System/Library/Fonts/HelveticaNeue.ttc"]` renders in ~3 ms. Helvetica Neue Bold
  ships with macOS and has tabular digits, so the text doesn't jiggle. (The SF system font didn't
  match by family name, and SF Rounded is a variable font that resvg draws only at regular weight.)
- **Round tomato with minutes, not a wide one with `MM:SS` (user's call after seeing it).** The
  44×22 pt tomato read as an oval in the menu bar. It's now a round **22×22 pt** tomato showing
  `trayLabel(ms)` (pure, in `countdown.ts`): whole minutes left rounded up (`25` at the start, `1`
  at 01:00), then seconds in the last minute (`59` … `0`), from the same floored seconds as
  `formatMMSS` so it never disagrees with the window. No colon and no pause bars: paused is the
  same tomato at 55% opacity (number stays opaque). The tooltip shows the exact time
  (`Doros: 24:13 left`, `… (paused)`). Three digits (100+ min) shrink to fit.
- `tomatoIcon.ts` stays pure Node (no `electron` import, so it's tested under Vitest):
  `buildSvg(text, variant)`, `renderPng(text, variant, scale)` and a small LRU `createImageCache`.
  `tray.ts` turns the PNGs into a `nativeImage` with **both 2× (44×44 px) and 1× (22×22 px)
  representations**, so non-Retina screens get a real 1× render instead of a downscale. Images are
  cached by `variant:text` (200 entries: every label of a doro) and `tray.setImage`/`setTitle` only run when they change.
- Variants: `focus` red tomato, bold white 12 pt number with a thin `#7A1512` stroke; `paused`
  dimmed; `idle` the original 18×18 pt tomato (same art as Phase 1), so idle looks as before.
- **Fallback setting** is a tray checkbox **Countdown Inside Tomato** (on by default, just above
  Quit). Off: the small tomato plus `tray.setTitle("24:13")` / `⏸ 24:13`, exactly the Phase 3 look.
  Saved to `userData/doros-settings.json` (pure `electron/settings.ts` validates it). If resvg
  ever fails to load, the tray logs once and uses that fallback with the static PNG.
- Packaging: `@resvg/resvg-js` moved to `dependencies`; `electron-builder.yml` lists
  `node_modules/@resvg/resvg-js/**` and `…-darwin-arm64/**` in `files` and
  `asarUnpack: "**/*.node"`. The `.app` contains only those two packages from `node_modules`
  (267 MB), with the `.node` file in `app.asar.unpacked`.
- ✅ Verified by the agent, first (wide `MM:SS`) version (packaged app → local Vite, with a separate
  `--user-data-dir` profile and states sent through `window.doros.updateTimer` over CDP): main
  loaded resvg from the packaged app, the tray image had scale factors 2 and 1; menu bar
  screenshots showed the countdown ticking inside the tomato, the paused and idle tomatoes, and the
  fallback text. The round version was checked in rendered light/dark previews and its packaged
  `tomatoIcon.js` confirmed.
- ✅ Verified by the user (2026-11-22): the round tomato with the minutes left looks good in the
  real menu bar.
- **MacBook notch:** new menu bar items go leftmost, next to the notch, and macOS hides whatever
  doesn't fit. The user's crowded bar hid the tomato (the window list showed the Doros status item
  off-screen at x 966). Fix: make room once, then ⌘-drag the tomato to the right; macOS saves the
  spot (`NSStatusItem Preferred Position Item-0` in `com.doros.desktop` defaults).
- Tests: `tomatoIcon` (SVG text and fills per variant, 3 snapshots, PNG sizes at 1×/2×, digits
  really drawn, < 50 ms per render, LRU cache), `trayLabel`, `settings`, and the menu checkbox.
- Checks: 20 failing tests / 175 `tsc` errors, the same as the baseline (+25 new passing tests);
  `tsc -p electron` clean; `npm run build` OK.

---

## Phase 5: Tray menu ✅ DONE (commit `8d6c50e`; most items were built in Phases 3–4)

```
✅ 🍅 Focus: write chapter 3   (disabled label; ⏸ Paused: … while paused)
   ✅ dropped ", 24:13 left": the tray tooltip shows the exact time left (Phase 4)
✅ Start a Doro…                 (idle only → shows window on /create-doro)
✅ Pause / Resume                (→ renderer)
✅ Cancel Doro                   (→ renderer; disabled when idle; the plan called it "Stop")
───────────────
✅ Show Doros                    (shows and focuses the window)
✅ Paste Auth Callback URL (dev) (unpackaged only, from Phase 2)
───────────────
✅ Block Sites Now        ☐/☑    (manual override)          ← Phase 6
✅ Sites Blocked: Yes/No         (disabled status)          ← Phase 6
✅ Set Up Site Blocking…         (only shown if the helper is missing; Update… if outdated) ← Phase 6
───────────────
✅ Launch at Login        ☐      (app.setLoginItemSettings; packaged app only)
✅ Countdown Inside Tomato ☑    (Phase 4 fallback setting: off = small tomato + text)
✅ Quit Doros
```

The menu template comes from pure `electron/trayMenu.ts` (unit-tested). Add new items there.

Starting a new doro needs a task name, so the start action opens the form (**Start a Doro…**). The React UI stays
the only place you create a doro. Optionally add a global shortcut `⌥⌘D` for Show Doros.

**Done when:** every menu item works by hand.

**Status / deviations from the plan (Phase 5 leftovers):**
- **Launch at Login** checkbox (pure `trayMenu.ts`, just above Countdown Inside Tomato). Only the
  packaged app gets it: unpackaged, `setLoginItemSettings` would add the generic Electron.app.
  macOS owns the setting, so it isn't in `doros-settings.json`. `tray.ts` reads
  `app.getLoginItemSettings().openAtLogin` whenever it rebuilds the menu and again after a click, so
  the checkbox shows what macOS actually did (a refusal is logged with its `status`). At login the
  window opens as on any launch (`openAsHidden` doesn't work on macOS 13+).
  The login item points at wherever the `.app` is when you tick it. After moving it to
  `/Applications` (Phase 7), untick and tick it again.
- **⌥⌘D shows Doros** (`globalShortcut`, `SHOW_SHORTCUT` in `main.ts`, unregistered on
  `will-quit`). If registering fails it's logged and the hint is left off. Show Doros shows `⌥⌘D` as
  a hint (`registerAccelerator: false`). **Note:** ⌥⌘D is also macOS's default "Turn Dock Hiding
  On/Off" (System Settings → Keyboard → Keyboard Shortcuts → Launchpad & Dock), and it's at its
  default on this Mac. Electron registered it fine (`globalShortcut.isRegistered` true), but which
  one wins on a real key press is part of the 🧑 hand check.
- ✅ Verified by the agent (packaged copy built into the scratchpad, separate `--user-data-dir`,
  menu template captured by wrapping `Menu.buildFromTemplate` over the inspector): the menu has
  `Launch at Login` (unchecked) above `Countdown Inside Tomato`, and `Show Doros` carries the
  `Alt+Command+D` hint. Login item status `not-found` / `openAtLogin: false`, left untouched (the agent
  never ticks it, so no test login item gets registered).
- **Don't rebuild `release/` while the user's Doros runs from it.** Agent builds go elsewhere:
  `npx electron-builder --mac -c.directories.output=<scratchpad>/release`.
- Checks: 20 failing tests / 175 `tsc` errors (identical set) as the baseline, +4 new passing
  tests; `tsc -p electron` clean; `npm run build` OK.
- ✅ Verified by the user (2026-11-22): ⌥⌘D shows the window (it beat macOS's Dock-hiding
  shortcut), and Launch at Login adds Doros to and removes it from Login Items.

---

## Phase 6: Website blocking ✅ DONE (commits `63a0a3a`, `210041c`)

### 6a. Pure hosts-file transform (TDD)
`electron/hostsFile.ts`:
- `addBlock(text, domains)`: removes any existing Doros section, then appends
  `# BEGIN DOROS BLOCK` … `0.0.0.0 d` and `:: d` for each domain … `# END DOROS BLOCK`.
- `removeBlock(text)`: removes only that section and leaves every other line byte-for-byte unchanged.
- Tests: idempotent, preserves existing entries, handles trailing newlines.

### 6b. Privileged helper
`electron/helper/doros-block.sh` is generated from `blocklist.ts`. It's installed to
`/Library/PrivilegedHelperTools/doros-block` (the plan said `/usr/local/bin`, see the 6a+6b status
note), owned by `root:wheel`, mode `755`.
- `on` / `off` / `status`. The domains are **hard-coded in the script**, so the app can't pass arbitrary hosts to root.
- Writes atomically (temp file, then `mv`), then runs `dscacheutil -flushcache; killall -HUP mDNSResponder`.

`install-helper.sh` 🧑 (the **user** runs it once with `sudo`; the agent never does):
copies the helper, sets ownership and permissions, writes
`/etc/sudoers.d/doros` → `<username> ALL=(root) NOPASSWD: <helper> on, <helper> off, <helper> status`, and checks it with `visudo -cf` first.

### 6c. Blocker in the main process
- `execFile("sudo", ["-n", HELPER_INSTALL_PATH, "on"])`. Never prompt for or store a password.
- Block while `phase === "focus" && !isPaused`, or while the manual toggle is on. Otherwise unblock.
  Only call the helper when the desired state actually changes.
- On launch, call `off` unless a focus session is running (this cleans up after a crash).
  On `before-quit`, call `off`.

### 6d. Known limitations (put these in the README → `electron/README.md`, the repo has no README)
- Tabs already open on a blocked site keep working, **even after a reload** (see the 6c+6d notes).
  Chrome reuses its open connections and caches DNS for about a minute.
- A VPN or custom DNS-over-HTTPS profile can bypass `/etc/hosts`.
- Blocking only happens while the desktop app is running. The web app alone can't block sites.

**Done when:** you start a doro, and `https://www.reddit.com` in a fresh tab fails to load.
Stop or finish the doro and it loads again. `cat /etc/hosts` shows the section only during focus.

**Status / deviations from the plan (6c + 6d):**
- `electron/blocker.ts` (no `electron` import; Vitest with a fake helper and fake timers):
  `shouldBlock(timer, manual, now)` = manual, or focus and not paused **and `endTime` still ahead**.
  So blocking also ends on its own if the renderer stops reporting (crash, logout); a timer fires
  at `endTime`. `createBlocker()` runs helper calls one at a time, only when the wanted
  state differs from what the helper last reported, and keeps the `status` it reports
  (`setup: checking|missing|ready`, `outdated`, `blocked`, `manual`, `error`) for the menu.
- **Blocking is immediate, unblocking waits 3 s.** A page reload resets the timer to idle (the
  `did-start-navigation` reset), and the page re-sends focus about a second later. Without the
  wait, every reload would unblock and block again, with two DNS flushes. Unticking Block Sites
  Now unblocks right away.
- **Crash cleanup waits 15 s.** On launch it reads `status`. If the sites are still blocked, it
  calls `off` only if no running focus session arrives from the renderer within 15 s, so
  restarting mid-doro doesn't unblock. Plan: "call `off` unless a focus session is running".
- **Quit:** `will-quit` runs `sudo -n … off` synchronously (`execFileSync`, 5 s timeout), so this
  also clears a manual block. Two Doros instances (only when testing) would fight over this.
- **Helper missing / refused:** if `/Library/PrivilegedHelperTools/doros-block` doesn't exist, or
  `sudo -n … status` fails, setup is `missing`. Block Sites Now is then disabled and **Set Up Site
  Blocking…** shows a dialog with the install command (Copy Command / Check Again / Close). The
  app never runs sudo with a password. A focus session starting while setup is `missing` checks
  again, so after installing, the next doro just works. After waking from sleep it checks again too.
- **Outdated helper:** the installed helper is compared with the bundled `doros-block.sh`
  (both world-readable). If they differ, the old one keeps working and the menu adds **Update Site
  Blocking…**. To make this work, and so the install command works without the repo,
  `electron/helper/*.sh` is packaged and `asarUnpack`ed. The packaged app's command points
  inside `Doros.app/Contents/Resources/app.asar.unpacked/electron/helper/`.
- Menu (pure `trayMenu.ts`): `Block Sites Now` (checkbox) and `Sites Blocked: Yes/No` (disabled;
  `… (last change failed)` after an error, `Checking…` at start), between Show Doros and the
  settings, each group with its own separator.
- 6d: the repo has no README, so the notes are in **`electron/README.md`**, along with setup,
  changing the block list and uninstalling.
- ✅ Verified by the agent against the real `/etc/hosts` (packaged copy built into the
  scratchpad, separate profile, states sent through `window.doros.updateTimer`, menu clicks
  through the captured template): a 20 s focus session blocked within about 1 s
  (`dscacheutil` → `0.0.0.0`, `curl https://www.reddit.com` failed to connect). After `endTime`
  it unblocked by itself (no idle sent) and curl got 200. Pause unblocked after the 3 s wait.
  Block Sites Now on → `Sites Blocked: Yes`. `kill -9` while blocked → still blocked at +8 s after
  relaunch, unblocked at +18 s. Quit with Block Sites Now on → unblocked. `/etc/hosts` ended
  byte-identical to before.
- Checks: 20 failing tests / 175 `tsc` errors (identical set) as the baseline, +25 new passing
  tests; `tsc -p electron` clean; `npm run build` OK.
- **Already-open tabs aren't blocked (found in the user's first check).** With the section in
  `/etc/hosts` and the system resolver returning `::`, refreshing an open reddit tab in the user's
  Chrome still worked. A fresh headless Chrome (own profile) got `ERR_CONNECTION_REFUSED`, and
  `lsof` showed the user's Chrome holding a TCP connection to `151.101.45.140:443` and a QUIC one to
  `[2a04:4e42:b::396]:443` (reddit's Fastly addresses). Chrome reuses an open HTTP/2 or QUIC
  connection without a new DNS lookup, so neither a reload nor a new tab hits `/etc/hosts`
  while that connection is alive, and an open reddit tab keeps it alive. Nothing outside Chrome can
  drop one site's connections (no `tcpdrop` on macOS, and `pf` by IP would hit everything else on
  Fastly). Workaround: `chrome://net-internals/#sockets` → Flush socket pools, or quit Chrome.
  Possible fix (not built): close the Chrome and Safari tabs on blocked sites when blocking starts
  (AppleScript; 🧑 Automation permission), after measuring how long Chrome keeps an idle
  connection once its tab is closed.
- ✅ Verified by the user (2026-11-22): with no reddit connection left over (sockets flushed),
  reddit is blocked while a doro runs and loads again after it ends.
- The dev short timer is now 30 s (`fd3a079`), long enough to try a blocked site during a doro.

**Status / deviations from the plan (6a + 6b):**
- **Installed to `/Library/PrivilegedHelperTools/doros-block`, not `/usr/local/bin`.** On this Mac
  `/usr/local/bin` is owned by the user (Homebrew). Any process running as the user could rename
  or replace a root-owned file in that folder, then run it with root and no password. That is a
  local privilege escalation. `/Library/PrivilegedHelperTools` is root:wheel (sticky) and is where
  macOS keeps root helpers. `install-helper.sh` refuses to install unless `/`, `/Library` and that
  folder are root-owned and not writable by group or others. The path is `HELPER_INSTALL_PATH` in
  `electron/helperScript.ts`.
- **The sudoers rule names the three exact commands:** `<user> ALL=(root) NOPASSWD: <helper> on,
  <helper> off, <helper> status`, instead of the helper with any arguments. The helper also rejects
  anything but one of those words (exit 2).
- **Generated, then committed instead of generated at build time.** `buildHelperScript()` (pure,
  `electron/helperScript.ts`) puts `blockSection(BLOCKED_DOMAINS)` in a quoted heredoc.
  `npm run helper:generate` (tsx, `electron/helper/generate.ts`) writes `electron/helper/doros-block.sh`.
  A test fails if the committed script differs from the generator output, so it can't drift from
  `blocklist.ts`, and you can read exactly what root will run. Building the `.app` doesn't change the
  installed copy anyway; after editing the block list, regenerate and re-run the installer.
- **The awk in the helper is tested against `hostsFile.ts`.** The tests generate an unprivileged
  variant (`privileged: false`: no root check, `chown` or DNS flush) aimed at a temp file and
  run it with `/bin/sh` on fixtures (CRLF, a missing final newline, empty files, an old block
  list, two sections). `on`/`off` must produce exactly `addBlock`/`removeBlock`. It also checks the
  atomic swap (new inode, mode 644, no temp files left), no rewrite or DNS flush when the file is
  already in that state, and bad arguments. A real `sh electron/helper/doros-block.sh on` without
  root stops at the root check. Also checked by hand on a copy of the real `/etc/hosts`: `on`
  then `off` restored it byte for byte.
- **A hand-broken section** (`# BEGIN DOROS BLOCK` with no END) makes `removeBlock` throw
  `MalformedHostsError`. The helper exits 1 ("fix it by hand") and leaves the file as it was,
  instead of guessing what to delete. Domains must be plain lowercase hostnames (`isValidDomain`),
  so nothing odd can be written into a root-owned file.
- `install-helper.sh` also checks that `SUDO_USER` is a real non-root user, that `/etc/sudoers`
  includes `sudoers.d`, `visudo -cf` on the new rule, then `visudo -c` on the whole config (if that
  fails it removes the file again). `uninstall-helper.sh` runs `off`, then removes both files.
- Checks: 20 failing tests / 175 `tsc` errors (identical set) as the baseline, +38 new passing
  tests; `tsc -p electron` clean; `npm run build` OK.
- ✅ 🧑 Installed by the user (2026-11-22) with `sudo sh electron/helper/install-helper.sh`.
  `sudo -n /Library/PrivilegedHelperTools/doros-block status` prints `off` without a password
  (checked by the user and the agent). The installed copy is byte-identical to the committed
  script; it's root:wheel 755, and `/etc/sudoers.d/doros` is 440.

---

## Phase 7: Notifications and packaging

1. ✅ (7.1, user-verified) When the countdown hits 0 and the window is hidden, show a `Notification` ("Doro done 🍅,
   log it?"). Clicking it shows the window, where the existing completion flow (log, upload image) runs.
   🧑 The user allows notifications.
2. `electron-builder.yml`: ✅ `mac.identity: "-"` (ad-hoc signed since 7.1; was `null`, unsigned), ✅ Dock icon stays visible (no
   `LSUIElement`), ✅ tomato `.icns` (7.2, `electron/assets/icon.icns`), ✅ the `doros`
   protocol (Phase 2), ✅ resvg packaged with its `.node` unpacked (Phase 4).
3. ✅ `npm run desktop:build` produces `release/mac-arm64/Doros.app`. ⏳ 🧑 The user drags it to
   `/Applications` (see the 7.3 status; right-click → Open is likely not needed for a local build).

**Done when:** in the installed app you can log in, do a full doro with sites blocked, see it logged
to Supabase, and find it in the feed on the **website** too.

**Status / deviations from the plan (7.1 notification):**
- **The build is ad-hoc signed now (`mac.identity: "-"`, `hardenedRuntime: false`), not unsigned.**
  Electron 45 posts notifications through `UNUserNotificationCenter`, and its docs say macOS
  notification APIs need a code-signed app; with `identity: null` the bundle is only
  linker-signed (`Info.plist=not bound`, `Sealed Resources=none`), so notifications would never
  arrive. Ad-hoc still needs no Apple certificate or notarization. Hardened runtime is off because
  with an ad-hoc signature it rejects Electron's pre-signed frameworks (electron-builder docs).
  Checked on a scratchpad build: `codesign -dv` → `Identifier=com.doros.desktop`, `flags=0x2(adhoc)`,
  Info.plist bound, sealed resources; `codesign --verify --deep --strict` passes. The bundle id is
  unchanged, so the permission the user grants carries over to the installed app.
- `electron/doneNotice.ts` (pure, 14 Vitest tests): `createDoneWatcher(onDone)` fires once per
  focus session whose `endTime` passes, from main's own timeout **or** when the renderer reports
  `idle` after `endTime` (whichever comes first). Idle or paused **before** the end (cancel,
  pause, the navigation reset on reload) doesn't count. Each `endTime` fires at most once, so a
  reloaded page re-sending the session can't repeat it. Node timers don't count sleep, so main
  also calls `check()` on `powerMonitor` `resume`.
- **Shown unless the window is visible and focused** (plan: "if the window is hidden"). A window
  that's open behind another app is just as unseen. Title `Doro done 🍅`, body `<task>: log it?`
  (`Log it?` without a task), default sound.
- **Clicking it sends the existing `start` tray command:** main shows the window, and the
  renderer (idle, since the doro is waiting to be logged) navigates to `/create-doro`, which shows
  the completion form (log, image). If a new doro is already running, it just shows the window.
  No bridge change. The notification object is kept in main so its click handler isn't
  garbage-collected; a newer one replaces (closes) the older one.
- The renderer is unchanged, so the web app is unaffected. Like the tray, this needs the desktop
  renderer code, so until it's deployed the check runs against local Vite.
- **Not launched by the agent:** the first notification from `com.doros.desktop` asks the user to
  allow notifications, and so might any copy with the new code. That check is 🧑.
- Checks: 20 failing tests / 175 `tsc` errors (identical set) as the baseline, +14 new passing
  tests; `tsc -p electron` clean; `npm run build` OK.
- ✅ Verified by the user (2026-11-22) with the scratchpad build against local Vite: notifications
  allowed, **Doro done 🍅** appeared at the end of a doro while the window was open behind other
  apps (as designed: not in front counts). Clicking it brought the window to the front.

**Status / deviations from the plan (7.2 tomato `.icns`):**
- `electron/icon/appIcon.ts` (pure) draws the icon as an SVG on Apple's 1024 px grid: an 824 px
  rounded cream tile with a shadow, and a big glossy tomato in the tray's colors
  (`TOMATO_COLORS`: `#E53935` body, `#43A047` calyx and stem). `npm run icon:generate`
  (`electron/icon/generate.ts`, tsx) renders the 10 iconset PNGs (16–1024 px) with resvg and packs
  **`electron/assets/icon.icns`** with `/usr/bin/iconutil`. The `.icns` is committed (like
  `doros-block.sh`), so building doesn't need the generator. `--png <file>` also writes a 1024 px preview.
- `electron-builder.yml`: `mac.icon: electron/assets/icon.icns` (it goes to
  `Contents/Resources/icon.icns`, `CFBundleIconFile`), and the `.icns` is excluded from
  `app.asar`. `electron/tsconfig.json` excludes `icon/` (build-time script, uses `import.meta`).
- resvg runs with `loadSystemFonts: false` here: the icon has no text, and the font scan took ~2 s
  per render.
- Tests (5): the iconset names and pixel sizes iconutil expects, the colors, the grid (transparent
  corner, opaque tile, red tomato at the centre at 1024 px), a 16 px render, and that the committed
  `.icns` holds all 10 images (`ic04`, `ic05`, `ic07`–`ic14`, as iconutil writes them).
- Checked on a scratchpad build: `CFBundleIconFile` = `icon.icns`, byte-identical to the committed
  one, not in `app.asar`; electron-builder no longer warns "default Electron icon is used";
  `codesign --verify --deep --strict` passes.
- Dev (`npm run desktop:dev`) still shows Electron's icon in the Dock: it runs the generic Electron.app.
- Shown to the user as a light/dark preview at 256–16 px.

**Status (7.3 install, 🧑 the user's final check; not merged or deployed):**
The user builds and installs; the agent doesn't rebuild `release/` or quit the user's Doros.
1. Quit Doros from the tray (Quit Doros), then `npm run desktop:build` (rebuilds `release/`).
2. Drag `release/mac-arm64/Doros.app` to `/Applications` (replace the old one if asked).
   A locally built app has no quarantine flag, so Gatekeeper shouldn't ask; if macOS says it
   can't be opened, right-click → Open once. If the Dock still shows the old icon, `killall Dock`.
3. **Until this branch is deployed, crush.quest has no desktop renderer code** (no desktop login,
   tray sync, blocking or notification). The user wants a real 25-minute doro **and** to keep the
   30 s short timer on the dev server, so the check runs against a local **production build**
   (`import.meta.env.DEV` is false, so 25 minutes, like crush.quest) on port 4173, next to Vite on 5173:
   `npm run build && npx vite preview --port 4173 --strictPort`, then
   `DOROS_URL=http://localhost:4173 env -u ELECTRON_RUN_AS_NODE /Applications/Doros.app/Contents/MacOS/Doros`.
   (Checked: preview serves `/create-doro`, the bundle has the desktop bridge and "25 minutes", no
   short timer.) A new origin has its own localStorage, so **sign in once** (Google in the system
   browser, back through `doros://`). Same bundle id, so notifications stay allowed; the installed
   site-blocking helper still matches.
4. If Launch at Login was on, untick and tick it again so it points at `/Applications`.
5. Done when: logged in, a full doro with reddit blocked in a fresh tab (`Sites Blocked: Yes`),
   the notification at the end, click → log it, then the doro shows in the feed on
   https://crush.quest in a browser (same Supabase).
6. Afterwards `release/mac-arm64/Doros.app` can stay (it's a build output), but launch Doros from
   `/Applications` from now on.
- Checks: 20 failing tests / 175 `tsc` errors (identical set) as the baseline, +5 new passing
  tests; `tsc -p electron` clean; `npm run build` OK.

---

## Stretch ideas
- Start a doro from the tray with the last-used task name.
- Edit the block list from the menu (regenerates the helper, 🧑 needs sudo).
- Close or reload open tabs on blocked sites when focus starts (AppleScript for Safari and Chrome).
- Load the bundled `dist/` through a custom `app://` protocol instead of the live URL, if offline startup ever matters.

---

## Agent checklist per phase
- [ ] Tests first for pure modules and new hooks (✅ done: `countdown`, `deepLink`, `trayMenu`,
      `useDesktopTimerSync`, `useTimerControls`, `useDesktopAuthCallback`, the `Login` desktop branch,
      `tomatoIcon`, `settings`, `hostsFile`, `helperScript`, `blocker`, `doneNotice`, `appIcon`)
- [ ] `npm test`, `npx tsc --noEmit`, `npx tsc -p electron --noEmit`, and `npm run build` (web) all pass
      (no **new** failures: the baseline from `dev` is 20 failing tests in 7 files and 175 `tsc` errors)
- [ ] Web behavior unchanged when `window.doros` is undefined
- [ ] Run `npm run desktop:dev` (or the packaged app for Phases 2 and 7) and describe what you saw
- [ ] Work on a branch (`desktop-app`), one commit per phase
- [ ] Stop at 🧑 steps and give the user the exact command or dashboard step

## Agent guardrails
- Never edit `/etc/hosts` or `/etc/sudoers.d` directly. Only the user does, through `install-helper.sh`.
- Never `sudo` without `-n`, and never store or ask for a password.
- Never change Supabase schema, RLS, or auth settings. Dashboard changes are 🧑 steps.
- Don't change the shared Supabase client's auth flow (stay on implicit). The web login must keep working.
- Renderer code in `src/` follows `AGENTS.md` (React Query, Tailwind, `cq-` classnames). No Supabase calls from `electron/`.
