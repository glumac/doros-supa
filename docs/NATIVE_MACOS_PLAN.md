# Doros for Mac · Native menu bar app

Build the daily focus workflow in Swift and keep the React site for browsing. A signed-in user can start a doro, close every window, finish, attach a photo and share it without opening a browser. The app uses no embedded web view, Electron, Bun or JavaScript runtime.

### Resume here · Claude handoff · 2026-12-19

Read `AGENTS.md` and this plan. Continue on local branch `native-macos` based on `desktop-app` at `28dad1f`. The user chose Swift and ruled out Electrobun. Nothing has been pushed. Phase 5 code is in `9ae5f8e`, with verification results in `f46d590`.

**Paused at handoff 3 of 3.** The user already received the switch checklist below. Resume with their report on the switch or help with the specific step they are on. Build 8 was the last confirmed installed version. Signed build 9 is ready locally at `release/native/installed/Doros Native.app` in ignored build output. The user has not confirmed installing it, enabling the blocker, testing a real session or accepting the switch. The verified Electron rollback app is `/Applications/Doros.app`.

- The user chose to move on with partial signed-in memory results and waived Launch at Login verification. Do not ask again for missing readings. The Phase 5 Status section records the full simulated scorecard, existing web failures and signatures. No repeat build or benchmark is needed for the unchanged candidate.
- Leave installation, Electron shutdown and settings, real helper checks, helper setup and live submissions to the user. Never modify production Supabase, hosts or sudoers. Use isolated fakes for automation. Keep the website and Electron intact. Do not push without a request.
- After explicit acceptance, record the outcome here and update the desktop script aliases and setup docs in a separate local commit. If the user rolls back, record why and leave defaults unchanged. Electron retirement is separate.

### Progress

| Phase | Status | Commit | Verified-by |
| --- | --- | --- | --- |
| 1. Timer and memory baseline | Passed · 19.4 MiB | `8abbc03` | Codex · 9 Swift tests, 3 sampler tests, packaging smoke test and release compilation |
| 2. Sign-in and drafts | Passed | `dc7e1ef`, `0c9d884`, `6184210` | User confirmed Google sign-in on build 5, session persistence and paused draft recovery on build 8 |
| 3. Photo submission | Accepted with partial verification | `9bbe416` | User confirmed text-only posts, photo display and leaderboard credit. Post counts and start times remain unconfirmed |
| 4. Desktop features and memory decision | User chose to proceed | `9206a18`, `cabe4c2`, `829e574`, `8ffa1f8`, `0c9d884`, `6184210` | User verified notifications. Signed-in build 8 medians were 16.8 MiB idle and 23.5 MiB in the last minute. Hidden focus unavailable |
| 5. Verification and switch | Awaiting user switch | `9ae5f8e` | Codex verified build 9, 41 Swift tests and the unchanged web baseline. User acceptance pending |

**Stop and hand off to the user at every step marked 🧑**

Group the marked steps into three checklists. Send each checklist once with the build path, actions and results needed. The user performs the marked actions. Wait for their report before continuing past that handoff. Never infer success from silence.

1. **Signing** in Phase 1, once the build script is ready.
2. **Bundled checks** at the end of Phase 4, covering sign-in, production posts and OS integration together. Implement and test Phases 2–4 in order with fakes first. Leave their status at **Awaiting user** until the corresponding checks pass.
3. **Switch and acceptance** in Phase 5, including conditional rollback instructions. Keep all switch actions with the user.

Write failing tests before each behavior. Commit each phase separately. Update the progress table and each phase's **Status** with the implementation commit, commands, results, measurements and verifier. Record the hash after committing the implementation, in the next documentation update. Mark incomplete or blocked checks explicitly. Never put credentials, callbacks or personal data in the evidence.

### Protect the running app

- The agent never quits, restarts, reconfigures or drives the user's Electron app. Leave its profile, timer, login item and shortcut alone. Use only the native bundle ID `com.doros.native` and `~/Library/Application Support/com.doros.native/`. Give automated runs separate temporary data directories and simulated accounts.
- Automated runs never call the installed helper, register the global shortcut, claim `doros://`, modify login items or write to production Supabase. Inject fakes before startup, including cleanup and wake handling. Do not use real credentials or personal photos in automated tests.
- Both apps control the same machine-wide helper. Whichever calls `off` last wins, even if the other app is focusing. Keep the native helper disabled through handoff 2. Only the user enables it after quitting Electron in handoff 3.

## What the user sees

| Moment | Native behavior |
| --- | --- |
| First launch | Sign in with Google through the system authentication session. Close the sign-in window and show the account in the tomato menu. Wait for the user to open a doro. |
| Idle | Click the red tomato, choose **Start a Doro…**, type a task and press Return to start 25 minutes. |
| Focusing | Show minutes inside the tomato, then seconds in the last minute. Offer Pause, Resume, Cancel and the existing site blocking controls. Closing the window leaves the timer running. |
| Finished | Unblock sites according to the current override. Show a green check until the doro is shared or discarded. When the app is in the background, send one notification. Clicking it or **Log Doro…** opens the same draft. |
| Sharing | Show original start time, editable task, **Notes (public)**, one optional photo, account, **Discard** and **Share**. Closing the form keeps the draft. Sharing returns the tomato to idle. |
| Browsing | Open [crush.quest](https://crush.quest/) for the feed and sidebar leaderboard, `/user/<userId>` for a profile and `/stats` for statistics in the default browser. Browser sign-in is independent. |

Swift owns the Mac timer and local drafts. Electron currently mirrors the web timer through [useDesktopTimerSync](../src/hooks/useDesktopTimerSync.ts). That mirroring goes away. **A doro started in the browser will not appear in the menu bar.** Only submitted doros are shared through Supabase. Live timer handoff, a native feed, a new backend and changes to the React site's behavior are out of scope.

## Implementation approach

Create a Swift package at `desktop/macos/` alongside [the current app](DESKTOP_APP_PLAN.md). Pin **Swift 6.1.2** in `.swift-version` and check `swift --version` before building. Set `swift-tools-version: 6.1` and minimum **macOS 13** for `SMAppService` in the package and bundle. Pin [supabase-swift 2.41.0](https://github.com/supabase/supabase-swift/releases/tag/v2.41.0) with `exact: "2.41.0"` in Phase 2 and commit `Package.resolved`. If a pin cannot resolve, report the exact failure and continue independent work with fakes. Do not silently float versions.

Use AppKit for the [menu bar item](https://developer.apple.com/documentation/appkit/nsstatusitem), menus and window lifecycle. Start with small SwiftUI forms hosted on demand. If the memory measurements point to the forms, compare an AppKit version before rewriting them.

| Location under `desktop/macos/` | Responsibility |
| --- | --- |
| `Sources/DorosCore/` | Timer transitions, draft model, submission rules, blocker decisions and injectable clock. Keep these testable without a UI, network or helper. |
| `Sources/DorosApp/` | App delegate, status item, tomato artwork, start and completion windows, settings, notifications, login item and shortcut. |
| `Sources/DorosServices/` | Authentication, Supabase storage and database adapters, photo preparation, local persistence and helper execution. |
| `Tests/` | Swift unit tests, fake services, synthetic images and integration fixtures. |
| `Resources/`, `scripts/` | Info.plist, app icon, packaged helper resources and a reproducible script to assemble and sign an arm64 app for personal use. |

If SwiftPM cannot infer this layout, specify explicit target paths and copy bundle resources in the packaging script. Keep the three source directories stable for the sync rule.

## Phase 1 · Measure a working timer

- [x] Apply the **desktop/macos (Swift)** section in [repository instructions](../AGENTS.md) from the first change. Keep Core, App and Services separate. Mirror changes to `useCreatePomodoroMutation`, `src/lib/imageValidation.ts` and `src/lib/storage.ts` in `desktop/macos/Sources/DorosServices/`. Add the shared fixture in Phase 3.
- [x] Add `Package.swift`, an app entry point, tests and three root npm scripts. Keep existing Electron scripts intact. Implement each wrapper with a script under `desktop/macos/scripts/` so it can be run directly if npm fails.
  - `desktop:native:test` runs plain `swift test --package-path desktop/macos` with no network, Keychain or helper access.
  - `desktop:native:build` runs `swift build -c release --package-path desktop/macos`, assembles `release/native/Doros Native.app` with its resources and Info.plist, signs it and runs `codesign --verify --strict --verbose=2` on the bundle.
  - `desktop:native:dev` builds and signs the development **.app**, then launches it with `open` in isolated mode. Never launch the executable with `swift run`. UserNotifications needs a bundle. Use the same bundle-only launch path for release measurements.

### 🧑 Handoff 1 of 3 · Signing

- [x] 🧑 In Keychain Access, use [Certificate Assistant](https://support.apple.com/guide/keychain-access/create-self-signed-certificates-kyca8916/mac) to create a stable self-signed **Code Signing** identity named `Doros Local Development` once. Confirm it is available for signing. Supply only the identity name to the build script. Keep the private key in Keychain.
- [x] Use that identity for every rebuild with the same bundle ID. Ad-hoc signatures can change between builds, disrupting Keychain access, notifications and login items. Fail visibly if the chosen identity disappears. **If the user declines** the certificate, use ad-hoc signing and store the session in an owner-only `0600` file in a `0700` native Application Support directory. Apply the permissions on every atomic replacement and delete the file on sign-out. Explain that the file lacks Keychain protection and record the selected mode.

### Timer and baseline

- [x] Start with a local task field and a fake signed-in account. Use a 25-minute production timer and a short debug-only duration. Keep the prototype away from the real helper, login items, global shortcut and production URL scheme.
- [x] Model `idle → running → finished draft → idle` with a separate `running ⇄ paused` transition. Only running sessions finish at zero. Cancel returns to idle. Hold the original UTC start time across pauses. Persist the deadline when running and the remaining duration when paused. Recompute from the deadline after wake or relaunch.
- [x] Match [countdown.ts](../electron/countdown.ts) and [tray.ts](../electron/tray.ts). Render a red, full-color tomato, dim it on pause, support the optional `MM:SS` title and display exact time on hover. Test 25:00, 1:00, 0:59, zero, cancel, sleep past zero and relaunch. Stop ticking while idle or paused. Cache only a bounded set of images.
- [x] Measure the release build with the start window closed. Repeat after opening and closing the form several times. Record a baseline before adding the Supabase SDK and photo pipeline.

### Memory scorecard

On the 16 GB Mac, use signed release builds without a debugger. Run `vmmap --summary <pid>` for the app and each of its own child processes. Sum **Physical footprint** in MiB at each sample, excluding unrelated processes and the system browser. Record CPU alongside it with `ps -p <pid> -o %cpu=`. Perform three independent runs per scenario and enter the median of the three totals. For peak photo use, sample once a second during preparation and take the median of the three run maxima. Record raw readings and the build in Status.

Measure idle 60 seconds after launch with windows closed, focus after five minutes hidden, and the last minute at 30 seconds remaining. For row 6 sample 60 seconds after the tenth cycle. Leave unsupported scenarios blank with a reason. Historical Electron readings of about 310 MB at launch and 232 MB after a minute used a different method. Use only matching user-supplied Electron measurements for numerical comparisons. Never restart Electron to fill this table.

Add a read-only sampler under `desktop/macos/scripts/` for the native process tree. Reuse it during handoff 2 so the user can collect the signed-in medians without manually timing each sample. If sampling fails, report the command and error. Never weaken signing or permissions to obtain a reading.

| Scenario | Electron | Native prototype | Native build 4 (simulated) | Native build 8 (signed in) | Native build 9 (simulated) |
| --- | ---: | ---: | ---: | ---: | ---: |
| Idle, 60 seconds after launch | | 11.0 MiB | 11.0 MiB | 16.8 MiB | 10.8 MiB |
| Focusing, windows closed for 5 minutes | | 19.4 MiB | 19.9 MiB | Unreported | 19.1 MiB |
| Last minute of countdown | | 20.0 MiB | 20.3 MiB | 23.5 MiB | 19.8 MiB |
| Peak while preparing the same large HEIC | | | 52.1 MiB | Unreported | 66.1 MiB |
| 60 seconds after closing the photo form | | | 29.4 MiB | 33.1 MiB | 30.9 MiB |
| After 10 simulated share or discard cycles | | | 29.7 MiB | 37.5 MiB | 32.5 MiB |

**Decision defaults the user can change** — Use the higher of the idle and five-minute hidden-focus medians. Report photo peaks separately.

| Background footprint | Action |
| --- | --- |
| ≤ 30 MiB | Pass. |
| > 30 through 60 MiB | Continue and report the overage. |
| > 60 MiB | Profile the prototype and repeat the measurements. If the full build exceeds 60 MiB, stop and report to the user before Phase 5. |

Check retained windows, decoded images, graphics caches and background work using [Apple's memory guidance](https://developer.apple.com/documentation/xcode/gathering-information-about-memory-use). Never count a missing measurement as a pass.

### Done when

The signed packaged app launches, the listed timer cases pass in tests, and the native prototype has measurements in rows 1–3. Record the signing choice and memory decision.

### Status

**Passed.** Codex implemented the prototype in `8abbc03` on `native-macos` from `desktop-app` at `28dad1f`. The user created the stable self-signed identity. The initial identity lookup reported `CSSMERR_TP_NOT_TRUSTED`, but two successive `npm run desktop:native:build` runs signed successfully and passed `codesign --verify --strict --verbose=2`. Codex checked the second bundle with `codesign -dv --verbose=4` and confirmed `Doros Local Development` and `com.doros.native`. Keychain storage selected. Three signed instances launched via `open` on the 16 GiB Mac.

- `swift --version` reported Apple Swift 6.1.2 on arm64. On this Mac, plain SwiftPM picked up a leftover Swift 5.10 manifest interface and duplicate `SwiftBridging` module maps. The wrappers detect these files and use the matching interface and a compiler overlay under `.build/`. System files are unchanged.
- `npm run desktop:native:test` passed 9 of 9 tests for launch isolation, metadata, the countdown, pause, cancel, completion, wake and persisted timer recovery. `npm test -- --run electron/__tests__/countdown.test.ts electron/__tests__/tomatoIcon.test.ts` passed 37 of 37 comparison tests.
- `swift build -c release --package-path desktop/macos` with the wrapper’s local toolchain flags passed. `lipo -archs` showed arm64 and `otool -l` showed a 13.0 deployment target. `plutil -lint desktop/macos/Resources/Info.plist` passed.
- `desktop/macos/Tests/packaging.sh` passed with fake build, signing and launch commands. It checked both bundle layouts, strict verification, isolated launch and refusal to launch on signing failure. The signed release target is `release/native/Doros Native.app`.
- `python3 -B desktop/macos/Tests/test_sampler.py` passed footprint, process tree and delayed exit tests. `desktop/macos/scripts/baseline.py` starts three staggered isolated processes, measures idle, repeats 60 seconds after five form cycles, then restores a simulated 25-minute doro with six minutes left. It samples that session after five minutes hidden and at 30 seconds remaining. Photo and sharing rows are unavailable on the prototype.

Codex measured the signed release from `8abbc03` without a debugger. Each pair is MiB / % CPU from `vmmap --summary` and `ps`. No comparable Electron measurements supplied.

| Scenario | Run 1 | Run 2 | Run 3 | Median |
| --- | ---: | ---: | ---: | ---: |
| Idle | 10.5 / 0.0 | 11.0 / 0.0 | 11.1 / 0.0 | 11.0 / 0.0 |
| Five form cycles, closed for 60 s | 19.0 / 0.0 | 19.1 / 0.0 | 19.3 / 0.0 | 19.1 / 0.0 |
| Hidden focus | 19.4 / 0.1 | 19.4 / 0.1 | 19.5 / 0.5 | 19.4 / 0.1 |
| Last minute | 19.9 / 3.6 | 20.0 / 0.6 | 20.1 / 3.0 | 20.0 / 3.0 |

The larger background median was 19.4 MiB, 10.6 MiB below target. After all samples printed, `open -W` timed out during cleanup. Codex verified that all probe processes exited and computed medians from the printed samples. The launcher now checks each probe PID directly and preserves results on delayed exit.

## Phase 2 · Sign in and recover drafts

- [x] Add the pinned [Supabase Swift client](https://supabase.com/docs/reference/swift/auth-signinwithoauth) and lockfile. Supply the same project URL and public client key used by [the web client](../src/lib/supabaseClient.ts) through local build configuration. Never bundle a privileged key. Keep existing access policies in effect.
- [x] Use Google via [ASWebAuthenticationSession](https://developer.apple.com/documentation/authenticationservices/aswebauthenticationsession) and [PKCE](https://supabase.com/docs/guides/auth/sessions/pkce-flow). Reuse `doros://auth-callback`, already allowed in Supabase Redirect URLs per [the desktop plan](DESKTOP_APP_PLAN.md). The authentication session intercepts the `doros` callback itself. Validate the callback host. No Launch Services registration, Electron shutdown, web OAuth edit or dashboard change is needed. Simulate callbacks in tests. Start the session at `https://crush.quest/auth/v1/authorize`, which [public/_redirects](../public/_redirects) forwards to Supabase with the query intact, so the macOS sign-in prompt names crush.quest rather than the project host. Deploy that rule before shipping a build that uses it.
- [x] Use the session store selected in Phase 1. Test cancellation, renewal, offline launch, expired login and sign-out with fakes. Keep callback URLs and credentials out of logs. Follow [the account restore flow](../src/App.tsx) for a deleted profile and prevent submission while account status is unresolved.
- [x] Store one atomic, account-scoped draft in Application Support. Include a stable UUID, owner, task, notes, start time, timer state, attachment reference and submission progress. Keep credentials separate. Restore after a crash, including when the timer expired while the app was closed.
- [x] Preserve unfinished work through connection loss and reauthentication. Never show or submit one account's draft under another account. Resolve a finished draft before starting the next doro. Test that closing the form, quitting and explicitly discarding have distinct results.

### Done when

Relaunch during focus, while paused or after completion restores the correct task and time. An expired session allows the same user to sign back in without losing the draft. The user confirms real sign-in and persistence across rebuilds in handoff 2.

### Status

**Passed.** Codex verified `dc7e1ef` with the exact Supabase Swift 2.41.0 pin and committed dependency graph. The first resolution hit the duplicate SwiftBridging definition when compiling a dependency manifest. Applying the local overlay to build tools resolved it.
- `npm run desktop:native:test` passed 13 of 13 tests including simulated sign-in cancellation, invalid callbacks, offline and expired sessions, renewal, deleted profile, sign-out, account isolation, atomic recovery after edits, pause, expiry and explicit discard.
- `python3 -B desktop/macos/Tests/test_config.py` and `desktop/macos/Tests/packaging.sh` passed. Only the public URL and a validated anon or publishable key are packaged. No auth service or Keychain was used by tests.
- Release compilation with the wrapper flags passed. Codex verified that builds 5 and 8 ran in turn from `/Applications/Doros Native.app`. The user confirmed staying signed in after the replacement and recovering the task and paused countdown after quitting and reopening build 8.

**Sign-in crash during handoff 2 (`0c9d884`).** The user completed the browser step in build 3. The crash report showed a Swift executor assertion in `BrowserSignIn.authenticate` on the SafariLaunchAgent background queue. The app stopped before it could process the result. Builds 3 and 4 shared this code. The browser now delivers one result through a sendable closure and the main actor validates it. A late callback after a failed launch cannot complete sign-in.

Codex ran `npm run desktop:native:test` and `npm run desktop:native:test -- -c release`. Each passed 39 of 39 tests, including background success, cancellation, error and wrong-host handling, failed start and duplicate delivery. Signed bundle checks used a simulated account.

**Successful sign-in and idle behavior (`6184210`).** The user confirmed Google sign-in on build 5 and reported that the Start a Doro form opened immediately. The sign-in action now closes its window without requesting a new form. An explicit Dock reopen or a matching notification can still open the relevant controls. The isolated menu test now uses the app's sign-in action. It failed before the change and passed twice on the corrected debug bundle.

## Phase 3 · Share a doro with an optional photo

Use [CreateDoro.tsx](../src/components/CreateDoro.tsx), [imageValidation.ts](../src/lib/imageValidation.ts) and [storage.ts](../src/lib/storage.ts) as the compatibility references. The native form previews locally and defers upload until **Share** so replacing a photo before sharing creates no remote files.

### Photo input and memory

- [x] Accept one image from a file picker, Finder drag and drop, or ⌘V for a copied image or screenshot. Preserve ordinary text paste in the task and notes fields. Show a thumbnail with Replace and Remove actions. Keep sharing without a photo available.
- [x] Validate the actual image format. Support PNG, JPEG, GIF and WebP. Convert HEIC or HEIF to an orientation-correct JPEG and pasted bitmap data to PNG or JPEG. Match the type, extension and encoded bytes. Keep valid images at or below **5,242,880 bytes**, including animated GIFs.
- [x] For larger files, downsample proportionally to a long edge of at most 2400 px, then try JPEG quality 0.90, 0.80, 0.70 and 0.60. If necessary repeat at 1800 and 1200 px without upscaling. Check the bytes after every encode and keep the first result that fits. Preview the actual output and flag conversion to a still image for oversized animations. The feed and detail views request 630 and 1200 px heights. Give an actionable size error only after conversion fails. Report corrupt or unsupported input separately.
- [x] Copy the prepared attachment into the draft directory so it survives relaunch. Use [Image I/O thumbnails](https://developer.apple.com/documentation/imageio/cgimagesourcecreatethumbnailatindex(_:_:_:)) for previews. Process images off the main thread, limit decoded dimensions, and release full-size buffers after conversion. Delete unneeded local copies on replacement, removal, confirmed share or discard.
- [x] Test all input methods, a rotated phone photo, animated GIF, a large Retina screenshot that shrinks successfully, exactly 5 MiB unchanged, one byte over triggering conversion, exhausted conversion attempts, bad data, repeated replacement and reopening a draft after the source file moves.

### Supabase contract and retry behavior

Match [the web mutation](../src/hooks/useMutations.ts) and [generated database types](../src/types/supabase.ts). Use the draft UUID as the row ID. The user verifies the live contract in handoff 2.

- [x] Add one shared `desktop/macos/Tests/Fixtures/pomodoro.json` with synthetic inputs, expected insert payloads with and without a photo, and the relative storage path format. Load that same file from Vitest and Swift tests. Assert common values, nulls, UTC and `<user-id>/<filename>.<ext>`. Cover the web timestamp filename and omitted ID alongside the native stable attachment name and explicit UUID. Keep the web behavior unchanged.

| `pomodoros` column | Value |
| --- | --- |
| `id` | Stable draft UUID reused on retries |
| `user_id` | Signed-in owner, verified against the draft |
| `launch_at` | Original start instant in UTC, including across midnight or a long pause |
| `task` | Final edited task, required after trimming |
| `notes` | Public notes or `null` |
| `completed` | `true` |
| `image_url` | Relative object path in `pomodoro-images` or `null`. The existing feed creates signed display URLs. |

1. Disable duplicate submissions while preparing or sharing. Verify the owner, refresh authentication if needed and persist the pending operation before network work.
2. If a photo exists, [upload it](https://supabase.com/docs/reference/swift/storage-from-upload) to the existing private bucket under `<user-id>/<stable-attachment-id>.<ext>` with upsert disabled. Treat HTTP 409 on this user's exact pending path as already uploaded. Record success locally. Reuse that path on retry. A replacement gets a new ID. Never overwrite a file.
3. [Insert the row](https://supabase.com/docs/reference/swift/insert) with the draft UUID. On PostgreSQL `23505` during retry, fetch that ID and confirm its `user_id` matches the signed-in owner. Treat a confirmed match as committed. Otherwise keep the draft and report the conflict.
4. **UUID fallback** — Only if the deployed table rejects client-supplied IDs, omit `id` and let the server generate it. Before retrying, look for a previous insert by owner + original `launch_at` + final `task`. A single confirmed match succeeds. Retry only after a successful lookup finds no match. Preserve the draft on ambiguous results.
5. On failure, preserve task, notes and photo, explain the error and offer Retry. Accept orphaned uploads as the web app does. Do no remote cleanup. Clear the draft and green badge only after confirmed success or explicit discard.

### Done when

Both fixture suites and the photo tests pass. Cover an expired session, interrupted upload, insert failure after upload, lost success response, double click, own-path 409, matching and mismatched 23505 owners and the UUID fallback. Handoff 2 confirms both submissions and their web display. Native submissions cannot invalidate a browser's React Query cache directly.

### Status

**User chose to proceed with the reported checks.** Codex verified `9bbe416` with `npm run desktop:native:test` (23 passed) and `npm test -- --run src/hooks/__tests__/nativeContract.test.tsx` (1 passed). Both read the same fixture. The fixture caught a missing UTC suffix during development. `npx tsc --noEmit` reports 175 errors identical to the output of an isolated archive of `28dad1f`.
- Synthetic 4032 × 3024 HEIC went from 17,523,987 to 2,811,879 bytes, PNG from 33,972,686 to 3,915,956. A padded 5,242,880-byte PNG stayed unchanged. One byte over became 52,445 bytes. Image I/O tests also covered orientation, animation, failed encodes, corruption, dropped or picked files, bitmap conversions, paste routing, replacement, removal and reopening after source deletion. Finder and keyboard interaction need manual confirmation.
- Fakes covered missing or mismatched sessions, double submission, interrupted upload, same-path 409, lost insert response, 23505 owner checks and lookup before server-generated ID retries. Codex made no live posts, uploads or cleanup attempts.
- The user confirmed image upload on build 8, photo display in the feed and detail view, successful text-only submissions and leaderboard credit. No client UUID rejection was reported. The server's chosen ID, post counts and original start times were not independently verified.

## Phase 4 · Restore the desktop conveniences

- [x] Use [UserNotifications](https://developer.apple.com/documentation/usernotifications/unusernotificationcenter) for a single completion notice per session. Suppress it when the completion window is already in front. Test denied permission, click routing, sleep, relaunch and stale clicks. Keep the check badge and **Log Doro…** usable without permission.
- [x] **Show Doros** opens [https://crush.quest](https://crush.quest) in the default browser. Map ⌥⌘D to it with graceful conflict handling. Keep Dock reopen, explicit Quit and [Launch at Login](https://developer.apple.com/documentation/servicemanagement/smappservice) for the installed build. Import only validated `countdownInTomato` and `blockDuringFocus` preferences from Electron once at cutover. Preserve its original files.
- [x] Port the decisions in [blocker.ts](../electron/blocker.ts) using [the existing tests](../electron/__tests__/blocker.test.ts) as examples. Cover active focus, pause, resume, cancel, expiry, persistent manual block, session-only unblock, the focus preference, 3-second unblock delay and 15-second startup cleanup. Reconcile after wake.
- [x] Reuse [the helper and installer](../electron/helper/) unchanged with their existing generator and tests. Package the scripts together. Implement comparison with the installed copy and preserve setup, update and recheck actions. Exercise the path only through a fake runner and fake filesystem in this phase. A working matching installation needs no reinstall.
- [x] Serialize helper calls with timeouts. The only permitted invocation is `/usr/bin/sudo -n /Library/PrivilegedHelperTools/doros-block` with a single fixed argument drawn from `status`, `on` or `off`. Never request a password, run the installer automatically or edit system files directly. Capture the exact executable and argument array in fake-runner assertions.
- [x] On quit, stop new work, finish pending changes and attempt a bounded final unblock only when the blocker is enabled. Test a missing helper, rejected request, quit during blocking and crash recovery with fakes. Keep the timer usable when blocking is unavailable. Preserve the [known limitations](../electron/README.md#known-limitations).
- [x] Complete all six scorecard rows for the full signed build using synthetic data and fake services. Use the same release code paths for timer, image preparation and serialization. Prepare two successive signed builds with the same identity and native bundle ID for the persistence check. Keep shortcut registration and real helper access disabled in both.

### 🧑 Handoff 2 of 3 · One bundled verification session

Leave Electron running. Give the user both bundle paths, the account and post visibility reminders, and these checks together. **Every production write belongs to the user**, including any repeat or fallback attempt.

- [x] 🧑 **Phase 2** — Sign in with Google in the first bundle. The user confirmed success on build 5.
- [x] 🧑 **Phase 2** — Verify Keychain session access without signing in again after replacing build 5 with build 8 at the same path.
- [x] 🧑 **Phase 2** — Check that the task and remaining time survive quitting and reopening Doros Native while paused.
- [x] 🧑 **Phase 3** — Share a doro **without a photo**. The user reported multiple successful submissions and no explicit UUID rejection.
- [x] 🧑 **Phase 3** — Verify native image upload with a photo.
- [x] 🧑 **Phase 3** — Verify the uploaded photo appears in the feed and detail view.
- [x] 🧑 **Phase 3** — Verify leaderboard credit.
- 🧑 **Phase 3 · Unconfirmed** — One feed entry per submission and original start times. The user asked to move on.
- [x] 🧑 **Phase 4** — Verify notification permission and delivery when the timer finishes. Click the notification to confirm it opens the matching submission form.
- 🧑 **Phase 4 · Waived by user** — Launch at Login is assumed to work. Registration and OS state were not verified. Leave Electron's login item alone.
- 🧑 **Phase 4 · Partial** — The user ran the signed-in scorecard and chose to proceed with four of six rows supplied.

### Done when

The ported blocker decisions pass with fakes, the helper path has only been exercised through a fake runner, and notification and login-item behavior is verified in a bundle. Update the Phase 2 and 3 statuses from this session. Apply the memory rule to the full build, including the signed-in readings. **Stop and report before Phase 5 if either background median exceeds 60 MiB.**

### Status

**User chose to proceed to Phase 5.** Codex implemented the desktop features in `9206a18` and fixed asynchronous termination in `cabe4c2`. After enabling notifications for Doros Native in macOS, the user confirmed that build 8 delivered the timer completion notification and clicking it opened the submission form. The user waived the login item check. No login settings were changed by Codex.

**Build 8 signed-in snapshot.** Codex ran `python3 -B desktop/macos/scripts/sample.py <native-pid>` once on the already-running app. Physical footprint was 46.6 MiB at 0.0% CPU. This was 16.6 MiB above target under uncontrolled conditions. The app's timer state and time since window or photo use were unknown.

**Build 8 signed-in measurements.** The user ran `desktop/macos/scripts/scorecard.py --signed-in --app "/Applications/Doros Native.app"` and supplied the following physical footprint in MiB / CPU percent. The signed-in background score remains undetermined because the five-minute hidden-focus samples were not supplied. The user accepted these readings and explicitly requested moving on. The last-minute median is a separate measurement. After closing the photo form and after ten cycles the medians exceeded 30 MiB by 3.1 and 7.5 MiB respectively.

| Scenario | Run 1 | Run 2 | Run 3 | Median |
| --- | ---: | ---: | ---: | ---: |
| Idle | 16.6 / 0.0 | 16.8 / 0.1 | 17.0 / 0.0 | 16.8 / 0.0 |
| Hidden focus | — | — | — | Unreported |
| Last minute | 24.4 / 0.0 | 23.5 / 0.0 | 23.4 / 0.0 | 23.5 / 0.0 |
| Photo peak | — | — | — | Unreported |
| Photo form closed for 60 s | 31.6 / 0.0 | 33.1 / 0.0 | 35.2 / 0.0 | 33.1 / 0.0 |
| After 10 cycles | 35.6 / 0.0 | 37.5 / 0.0 | 39.8 / 0.0 | 37.5 / 0.0 |

**Earlier desktop verification.**

- Codex ran `npm run desktop:native:test` (31 passed), `desktop/macos/Tests/packaging.sh`, `python3 -B desktop/macos/Tests/test_sampler.py` (3 passed) and `npm test -- --run electron/__tests__/blocker.test.ts electron/__tests__/helperScript.test.ts` (49 passed).
- Fakes captured exactly `/usr/bin/sudo` with `["-n", "/Library/PrivilegedHelperTools/doros-block", action]` for status, on and final off, in that order. Fake filesystem and runner tests covered missing, outdated, matching, rejected, disabled and in-flight quit cases. The unchanged scripts are packaged beside one another. See [known limitations](../electron/README.md#known-limitations) for open connections, DNS caching and VPNs.
- Verified a single notice decision across wake and relaunch, denied permission, a foreground form, stale clicks, and one-time boolean import using isolated preferences. Standard and verification packages omit the cutover flag. Only the installed build exposes shortcut and helper controls, initially off.
- `desktop/macos/scripts/scorecard.py` uses signed bundles, simulated accounts, synthetic HEIC input, fake posts and an isolated fake helper. Only the user runs `--signed-in` during handoff 2. It still uses isolated drafts and simulated submissions.

Codex ran `npm run desktop:native:build` and `desktop/macos/scripts/build.sh --verification`. The original builds passed strict signature verification with authority `Doros Local Development` and identifier `com.doros.native`. The icon and all three helper scripts matched their sources byte for byte. The verification build differs in its signed bundle version.

| Build | Path | CDHash |
| --- | --- | --- |
| 1 (superseded) | `release/native/Doros Native.app` | `9dfe374c275ae74286dd6fc022594ea76cd42f8d` |
| 2 (superseded) | `release/native/verification/Doros Native.app` | `02eb027a1c46f0681d99cba90cee9e0d099e6daf` |
| 3 (superseded) | `release/native/Doros Native.app` | `e0170f2e142649f7b0e6caf9c971188a877b5f3a` |
| 4 (superseded) | `release/native/verification/Doros Native.app` | `5038c707408357a7ef997ae0d09879de0dce1b0f` |
| 5 (superseded) | `release/native/Doros Native.app` | `d5b58dd5d085e055763d520a39d7446d3645be0c` |
| 6 (superseded) | `release/native/verification/Doros Native.app` | `85b95a2a5f809e53b5df0cd1c339d8ccfaefd7fd` |
| 7 | `release/native/Doros Native.app` | `9cfb02b62102be428e2af7221f3a7eb16ef07bb3` |
| 8 | `release/native/verification/Doros Native.app` | `b42db9656c58d6721e0bfcddb2787d3fd87b2c81` |

**Idle after sign-in (`6184210`).** Codex ran `npm run desktop:native:test` (39 passed), the packaging test, Python test discovery (6 passed), both signing commands and `python3 -B desktop/macos/Tests/menu.py "<bundle>"` on builds 7 and 8. Both signatures verified under the original identity. All four isolated release launches returned from simulated login with no open window or draft and Start a Doro available in the tomato, Doro and Dock menus. The probes exited normally. The signed-in build 8 results are recorded above.

**Replacement builds after the sign-in crash (`0c9d884`).** Codex ran both signing commands above and verified both signatures with `codesign --verify --strict --verbose=2` under the original identifier and authority. The packaging test and all six Python tests passed. Test launchers now reject builds before 5. On both builds, `python3 -B desktop/macos/Tests/menu.py "<bundle>"` verified the tomato, sign-in window and menus, then simulated a background sign-in through the updated callback. All four isolated launches exited normally. The notification and file-drop callbacks also accept background delivery. Builds 7 and 8 superseded this pair.

**Handoff 2 correction (`829e574`).** The user reported a single tomato and a Dock reopen that went to the browser. The native app had persisted a hidden status item on quit. It now restores visibility on launch, separates the measurement preference from the daily timer and keeps probes out of the Dock. A signed-out launch presents Google sign-in. Dock reopen shows native controls. The Doro menu and Dock context menu also provide access. Show Doros still opens the browser.

Codex ran `npm run desktop:native:test` (34 passed), `desktop/macos/Tests/packaging.sh`, both signing commands above, and `python3 -B desktop/macos/Tests/menu.py "<bundle>"` on builds 3 and 4. On each of four isolated launches, the signed bundle verified the tomato window, image, sign-in form and menu actions and quit normally. Both signatures verified with the original identity and identifier. These earlier checks stopped at the sign-in form. Repeat the scorecard on any changed release candidate before switching.

**Build 4 measurements.** Codex repeated `desktop/macos/scripts/scorecard.py --app 'release/native/verification/Doros Native.app'` on the signed release from `829e574` without a debugger. The input was the same synthetic 17,523,987-byte HEIC. Each pair is physical footprint in MiB / CPU percent. Photo maxima use one-second sampling, which can miss shorter spikes. All six isolated processes ran in accessory mode and exited normally.

| Scenario | Run 1 | Run 2 | Run 3 | Median |
| --- | ---: | ---: | ---: | ---: |
| Idle | 11.0 / 0.0 | 10.8 / 0.0 | 11.0 / 0.0 | 11.0 / 0.0 |
| Hidden focus | 20.0 / 3.2 | 19.9 / 1.3 | 19.9 / 0.0 | 19.9 / 1.3 |
| Last minute | 20.4 / 0.0 | 20.3 / 0.1 | 20.3 / 1.8 | 20.3 / 0.1 |
| Photo peak | 51.5 / 0.0 | 52.1 / 0.7 | 53.4 / 5.5 | 52.1 / 0.7 |
| Photo form closed for 60 s | 29.4 / 0.0 | 30.8 / 0.0 | 28.5 / 0.0 | 29.4 / 0.0 |
| After 10 cycles | 29.7 / 0.0 | 30.9 / 0.0 | 29.1 / 0.0 | 29.7 / 0.0 |

The higher background median was 19.9 MiB, 10.1 MiB below target. Signed-in measurements still require the user's handoff 2 report. The installed copy was still build 1 at the time of measurement.

Codex updated the test launchers in `8ffa1f8` to check the native identifier, executable, minimum probe-compatible version and signature before launching. `python3 -B -m unittest discover -s desktop/macos/Tests -p 'test_*.py'` passed all six tests. Strict verification passed for builds 3 and 4 with the Mac's signing trust settings. The check refused the installed build 1 without launching it.

**Build 2 measurements (superseded).** Codex ran `desktop/macos/scripts/scorecard.py --app 'release/native/verification/Doros Native.app'` on build 2 without a debugger. Three independent launches per scenario used the same synthetic 17,523,987-byte HEIC. Values are physical footprint in MiB / CPU percent. Photo readings are maxima sampled at one-second intervals. Short conversions can peak between samples.

| Scenario | Run 1 | Run 2 | Run 3 | Median |
| --- | ---: | ---: | ---: | ---: |
| Idle | 11.1 / 0.0 | 11.2 / 0.0 | 10.9 / 0.0 | 11.1 / 0.0 |
| Hidden focus | 19.5 / 1.2 | 19.8 / 0.5 | 19.1 / 0.0 | 19.5 / 0.5 |
| Last minute | 19.5 / 1.1 | 19.8 / 0.0 | 19.1 / 0.5 | 19.5 / 0.5 |
| Photo peak | 44.2 / 20.2 | 49.9 / 14.9 | 57.8 / 5.9 | 49.9 / 14.9 |
| Photo form closed for 60 s | 27.7 / 0.0 | 30.8 / 0.0 | 31.3 / 0.0 | 30.8 / 0.0 |
| After 10 cycles | 35.8 / 0.0 | 31.0 / 0.0 | 30.5 / 0.0 | 31.0 / 0.0 |

The simulated background score passed at 19.5 MiB, 10.5 MiB below target. Both post-photo medians were slightly above 30 MiB. No comparable Electron measurements were supplied. The user later supplied partial signed-in measurements on build 8. During the first run the probes hung in AppKit's termination loop. Codex stopped only the verified synthetic probes and corrected the quit path. The complete rerun above exited normally for all six processes. No live helper, shortcut, login item, OAuth callback or production posting was exercised by the agent.

For the user-run check, quit the native app after confirming the signed-in session in the second build. Leave Electron alone. From the repository root run `desktop/macos/scripts/scorecard.py --signed-in --app "/Applications/Doros Native.app"` using the path of the replaced bundle. Keep the Mac awake until the six medians print. This reads the signed-in account and never sends a post.

## Phase 5 · Verify the packaged app and switch

- [x] Run `swift test --package-path desktop/macos`, `swift build -c release --package-path desktop/macos` and `npm run desktop:native:build`. Verify the packaged signature, tomato icon and helper resources. Review handoff 2 evidence for session persistence, notification delivery and the memory decision. Run `npm test -- --run`, `npx tsc --noEmit`, `npx tsc -p electron --noEmit` and `npm run build` against the existing baseline while Electron remains supported.
- [x] Prepare the final bundle with system integrations initially disabled. Repeat the full scorecard for any changed release candidate before switching. Report remaining differences, comparable RAM savings where available and the rollback build.

### 🧑 Handoff 3 of 3 · Switch, verify and accept or roll back

- [ ] 🧑 **Prepare** — Finish or discard any pending Electron doro. Archive the working signed Electron app, record its settings, disable its login item, quit it and verify sites are unblocked.
- [ ] 🧑 **Install** — Quit build 8 and replace only `/Applications/Doros Native.app` with the entire app from `release/native/installed/`. Open it, confirm the account and enable the native shortcut and desired login item. Verify Show Doros opens the default browser. Choose **Check Again** in the tomato menu before enabling blocking.
- [ ] 🧑 **Helper setup, only if needed** — Personally install or update the packaged helper using its setup instructions, then choose Check Again. This installation requires interactive administrator privileges. The agent must never perform it. After Electron has quit and the helper check succeeds, choose **Enable Site Blocking** and check **Block Sites During Focus**.
- [ ] 🧑 **Real session** — Run a real 25-minute doro with all windows closed. Pause, resume, sleep and wake. Check actual blocking and unblocking, notification delivery and menu responsiveness. Share a phone photo and verify the post on crush.quest. Report the result and accept the build or roll back.
- [ ] 🧑 **Rollback if needed** — Resolve any pending native submission first. Disable the native login item, quit the native app and verify blocking is off. Restore the archived Electron build and its previous login setting. Recheck URL handling, login and the shortcut. Keep native drafts available to their owner.
- [ ] 🧑 **After acceptance only** — Confirm the switch to native desktop defaults. On that confirmation, the agent updates the desktop script aliases and setup docs. Keep Electron retirement a separate change that preserves helper generation, scripts, assets and tests. Keep the original plans as history.

### Done when

The release checks and memory decision are recorded, the user confirms the real session, phone photo, blocking and switch, and the rollback build is identified. If rolled back, record **Rolled back** and the reason. Leave the desktop defaults unchanged in that case. No database migration or web deployment is planned.

### Status

**Awaiting user at handoff 3.** Codex built the release candidate from `9ae5f8e` on `native-macos`. The initial blocker check now respects the 15-second startup delay even when it finishes before the account and saved timer load. Restoring a running timer with automatic blocking enabled cancels the pending unblock. Isolated probes cannot activate real blocking or shortcut registration, even in the installed package.

**Release checks.** Codex ran the SwiftPM wrappers with the compiler overlay documented in Phase 1. Both `npm run desktop:native:test` and `npm run desktop:native:test -- -c release` passed 41 of 41 tests. The packaging test passed in a disposable directory, including the expected signing failure, installed build metadata, helper and icon comparisons. All 6 Python tests passed. `npm run desktop:native:build` and `desktop/macos/scripts/build.sh --installed` compiled and signed the releases. `python3 -B desktop/macos/Tests/menu.py 'release/native/installed/Doros Native.app'` passed both isolated launches. Each verified the tomato and menus, simulated sign-in and idle state, then exited.

- **Build 9** is `release/native/installed/Doros Native.app`, identifier `com.doros.native`, signature `Doros Local Development`, CDHash `181293261574250f84dcdacbd186fa356599bf48`. Strict signature verification passed. Both tomato images, the app icon and all three packaged helper scripts matched their sources byte for byte. The public client configuration matched the signed-in build 8 bundle. Blocking and the shortcut require user activation. Codex did not install this bundle.
- **Rollback** is the existing `/Applications/Doros.app` version 1.0.0, identifier `com.doros.desktop`, ad-hoc CDHash `cf535c73d9ff78dcc3e99d247f44cd71e76aa567`. Codex verified the signature with `codesign --verify --strict --verbose=2`. The user handles archiving, quitting and switching. No comparable Electron footprint was collected. Script defaults remain unchanged until explicit acceptance.

**Baseline comparison.** Codex used an isolated archive of `desktop-app` at `28dad1f` with the same dependencies. The full Vitest runs used a dummy local endpoint and fake key. Both had the same 20 failing tests by name across seven existing React suites. The added shared native contract test passed. The TypeScript diagnostics matched byte for byte. No React or Electron runtime source changed.

| Command | desktop-app | native-macos |
| --- | --- | --- |
| `npm test -- --run` | 912 passed, 20 failed, 15 skipped | 913 passed, 20 failed, 15 skipped |
| `npx tsc --noEmit` | 175 existing errors | Same 175 errors |
| `npx tsc -p electron --noEmit` | Passed | Passed |
| `npm run build` | Passed with chunk size warning | Passed with same warning |

**Build 9 simulated memory.** Codex ran `desktop/macos/scripts/scorecard.py --app 'release/native/installed/Doros Native.app'` on the signed candidate without a debugger. All six isolated runs exited normally. Measurements show physical footprint in MiB / CPU percent. The input was a 17,523,987-byte synthetic HEIC. One-second photo sampling can miss brief peaks.

| Scenario | Run 1 | Run 2 | Run 3 | Median |
| --- | ---: | ---: | ---: | ---: |
| Idle | 10.7 / 0.0 | 10.8 / 0.0 | 11.0 / 0.0 | 10.8 / 0.0 |
| Hidden focus | 19.0 / 2.2 | 19.1 / 0.1 | 19.7 / 0.0 | 19.1 / 0.1 |
| Last minute | 19.5 / 0.0 | 19.8 / 1.9 | 20.3 / 0.0 | 19.8 / 0.0 |
| Photo peak | 66.2 / 0.0 | 54.6 / 0.8 | 66.1 / 2.2 | 66.1 / 0.8 |
| Photo form closed for 60 s | 30.9 / 0.0 | 31.2 / 0.0 | 28.5 / 0.0 | 30.9 / 0.0 |
| After 10 cycles | 33.5 / 0.0 | 32.5 / 0.0 | 30.4 / 0.0 | 32.5 / 0.0 |

The higher simulated background median was 19.1 MiB, 10.9 MiB below target. The two post-photo medians were 0.9 and 2.5 MiB above 30 MiB. The photo peak is separate from the background threshold. The user chose to proceed with partial signed-in data from build 8. No signed-in pass is claimed. Real blocking, the final session, photo verification and acceptance or rollback remain with the user.
