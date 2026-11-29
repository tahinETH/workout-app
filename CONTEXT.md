# Workout Posture Coach — CONTEXT

## Quick Summary
Personal (never released) iOS app "Form Coach". Watches you exercise (live camera or an uploaded video), tracks joints on-device with Apple Vision, draws angles on the video (green = good, red = fix), counts and times reps, and speaks one cue per rep through headphones. 15 exercises across legs, push, pull, arms/shoulders. After each set, **Gemini 3.8 Flash** reviews the measurements + keyframes and gives written + spoken coaching. No Claude anywhere in the app. Camera sessions use a preview and a 10-second start countdown. Completed sets and reviews are saved locally.

## File Map
| File | Description | Status |
|---|---|---|
| CONTEXT.md | This file | active |
| FormCoach.xcodeproj/project.pbxproj | Hand-written project, synchronized `FormCoach/` folder (new .swift files need no project edits). iOS 18+, Swift 5 mode, signing team empty | done |
| FormCoach/FormCoachApp.swift | App entry, system/light/dark appearance | done |
| FormCoach/HomeView.swift | Selected exercise, searchable catalog sheet, favorites, camera/video actions, recent sets | done |
| FormCoach/SettingsView.swift | Keychain key, connection check, automatic review, photo-sharing and voice controls | done |
| FormCoach/SessionHistory.swift | Atomic local history writes, reload, deletion, Undo, and set statistics | done |
| FormCoach/HistoryView.swift | Searchable saved sets by day, set overview, expandable rep details, saved Gemini reviews | done |
| FormCoach/Pose.swift | `Joint`/`Part`/`BodySide`, `Pose` (pixel coords, top-left origin, smoothing), `Frame`, `FrameProcessor` (Vision body pose + CGImage) | done |
| FormCoach/FrameSources.swift | `CameraSource` (AVCapture 720p, upright, unmirrored) and `VideoFileSource` (AVAssetReader, real-time paced) | done |
| FormCoach/Exercise.swift | Engine: `FrameMetrics` + `Measure.frame` (all angles for every frame), `Rule` (metric, phase, aggregate, limits, cue, red segments), `Exercise` (rep signal, thresholds, rules, overlay labels), live flags, per-rep evaluation | done |
| FormCoach/ExerciseCatalog.swift | The 15 exercises as data: signal, thresholds, rules + spoken cues, labels | done |
| FormCoach/FormAnalyzer.swift | View auto-detect, progress signal, rep state machine (arming, rest buffer for lockout checks, timing) | done |
| FormCoach/GeminiCoach.swift | `gemini-3.8-flash` generateContent call (JSON schema output, thinking low, inline JPEG keyframes) + Keychain helper | done |
| FormCoach/Speaker.swift | AVSpeechSynthesizer, ducks music only while talking | done |
| FormCoach/SessionModel.swift | Session state, source → analyzer → UI, one spoken line per rep, keyframe capture (deepest point per rep), Gemini review state | done |
| FormCoach/SessionView.swift | Video + Canvas skeleton overlay with per-exercise labels, plumb line / bar-path trail, range bar, rep HUD, summary with Gemini coach section | done |
| build/ | Local xcodebuild output (safe to delete) | generated |

## Exercises
Legs: Squat, Romanian Deadlift, Deadlift, Lunge/Split Squat, Hip Thrust/Glute Bridge.
Push: Bench Press, Push-up, Dip, Overhead Press.
Pull: Pull-up/Chin-up, Lat Pulldown, Barbell/Dumbbell Row.
Arms & shoulders: Biceps Curl, Lateral Raise, Triceps Pushdown/Extension.
Not covered (machines / poor pose visibility): leg press, leg extension/curl, cable fly, calf raise.

## Decisions Made
1. **Hybrid pipeline.** On-device Vision pose (~30 fps) does all live work. No LLM in the real-time loop.
2. **Voice cues come from rules on angles**, one line per rep: first failing rule (rules are ordered by importance), not repeated within 3 reps unless it changes; otherwise the rep count.
3. **Gemini 3.8 Flash (`gemini-3.8-flash`) is the coaching layer** — user explicitly said no Claude. After a set: per-rep checks + up to 6 keyframes (deepest point, faulty reps first, 768 px JPEG) → `{summary, wentWell[], fixes[{issue, how}], spoken}`. REST: `generationConfig.responseFormat.text {mimeType: APPLICATION_JSON, schema}`, `thinkingConfig.thinkingLevel: low` (3.8 Flash supports low/medium/high, not minimal).
4. **No backend.** App calls Gemini directly; key in Keychain (this-device-only).
5. Native SwiftUI, sideloaded from Xcode. No test files (user rule) — verification drivers live in the scratchpad only.
6. **Same pipeline for camera and video**; overlay drawn in one Canvas. Front camera mirrored only on screen, never for Vision.
7. **Exercises are data, not code.** Two rep signals: `.drop(height)` for squat-like moves (height in shin lengths vs recent standing max → camera-distance invariant) and `.angle(metric, rest, work)` for joint-driven moves (elbow, hip, arm raise, wrist lift for OHP).
8. **Arming:** a rep can only start after ≥ 0.3 s at rest, so walking in / setting up doesn't count. Rest-phase rules (lockout, full hang, full extension) use the ~1 s of rest before each rep.
9. View (side vs front) auto-detected from shoulder width ÷ trunk length (> 0.45 = front).

## Current State
- Builds for simulator and device (unsigned check). Home, settings render correctly in simulator.
- **Vision body pose does not run in the iOS Simulator** (VNError 9). Camera + pose must be tested on the iPhone.
- Mac verification (scratchpad drivers compiling the app's real engine files):
  - Vision on the reference RDL clip: angles matched that overlay within ~3°.
  - Synthetic sets, 32 cases covering all 15 exercises (side view for all; front view for squat, OHP, pull-up, lateral raise): every clean set counts its reps, passes all checks and shows **zero red frames on the live overlay**; each injected fault fires its cue (half bench reps, sagging push-up, shallow dip, OHP lean-back + uneven arms, pull-up chin short + kipping, row heaving, pulldown swinging, curl swinging, uneven lateral raise, pushdown elbow drift, hip-thrust short of lockout, deadlift bar drift, RDL squatting, lunge leaning). Walking in with arms hanging → 0 curl reps. Zoom-out → 0 squat/RDL reps. Front-view left/right shift sign correct.
  - Found and fixed: lunge counted 0 reps (back shin foreshortens) → heights now use the longer shin; target rules (depth/lockout/chin) no longer colour the live overlay.
- Gemini request fields checked against Google's docs (thinkingConfig.thinkingLevel "low"; responseFormat.text schema).
- **Gemini call not tested live** (no API key available on this Mac). Request shape follows Google's current docs.
- Not yet verified on device: live camera, real reps, speech via AirPods, front-camera mirroring, Vision on lying (bench) and hanging (pull-up) poses, left/right labels on a real person.
- Known limits: setup movement after the countdown can still count as rep 1. Setup movements in imported videos can also count. The countdown excludes camera setup before counting starts. 2D only (can't see knee flare toward camera or spinal rounding — Gemini keyframes partly cover that); a pushdown whose resting elbow angle is > ~105° won't arm.
- Simulator state: test clip in iPhone 17 Pro simulator Photos; camera permission denied there.

## What's Next
- Run on iPhone (set Signing team), add Gemini key in Settings, do a set of each exercise; tune thresholds in ExerciseCatalog.swift.
- Optional: send the whole uploaded video to Gemini (native video understanding) instead of keyframes.
- Session history is implemented. Next: validate real sets, tune thresholds from recorded evidence, and review the remaining camera-view limits.

## Session Log
- 2026-11-28: Discussed idea. Chose hybrid on-device pose + LLM coaching.
- 2026-11-28: Built v1 (squat + RDL, overlay, reps, voice). Vision unsupported in simulator → verified on Mac.
- 2026-11-28: Switched coaching to Gemini 3.8 Flash (user: no Claude). Rebuilt exercise engine as data-driven rules; added 13 exercises; grouped picker; Settings with Keychain key; keyframe capture; summary coach section. Fixed rep-timing bug (first rep timed from t=0), arming to ignore setup movement.


## Continuation — 2026-11-28

Implemented:
- Exercise search. Selection closes search and the keyboard.
- Camera preview and 10-second countdown. Preview movements do not count.
- Local saved-set history with rep checks, timing, review updates, and deletion.
- Atomic writes. Failed writes do not change the in-memory history. An unreadable history file is not overwritten.
- Tracking loss, missing rep-signal joints, and timestamp gaps discard incomplete reps.
- End and save the set when the app enters the background. Ignore late frames after the set ends.
- Configure and start the camera on its serial queue. Stop requests remain effective while camera permission is pending.
- Cancel video decoding after a stop. Report decode failures. Remove the imported temporary file after dismissal.
- Gemini connection check through model metadata. This does not generate coaching or submit workout data.
- Optional photo sharing. With photos disabled, review requests contain measurements only.
- Validate review output. Show useful HTTP errors without raw server response data.
- Update Keychain values without deleting the previous key first. Skip writes when the key is unchanged. Report storage errors.
- Cancel review tasks when the summary closes. Use neutral timing labels for exercises whose first phase moves upward.

Validation so far:
- Simulator build: passed.
- Unsigned iPhone build: passed.
- 23 scratch regression assertions: passed. These cover history save/update/reload/delete, empty sets, corrupt files, write failures, review parsing, mocked model metadata and HTTP errors, preview counting, tracking recovery, timestamp gaps, and missing joints.
- Simulator UI flow: passed. Opened empty history, changed and restored the photo-sharing setting, closed Settings without a key change, searched for Biceps Curl, and selected it. Reviewed screenshots of all three screens. Test code and results are under `/tmp/formcoach-ui`; no test target was added to this repository.
- Live Gemini generation, iPhone camera tracking, and headphone speech remain untested in this continuation.

Google REST documentation was read for structured output and model metadata:
- https://ai.google.dev/gemini-api/docs/generate-content/structured-output
- https://ai.google.dev/api/models

`DECISIONS.md` records the user instructions and implementation choices. `README.md` has setup steps and the current data flow.


## Appllama design iteration — 2026-11-29

Implemented:
- A home screen with the selected exercise, setup text, camera/video actions, and recent sets.
- A searchable exercise sheet with persistent favorites and selection feedback.
- Saved sets grouped by day, exercise search, atomic delete/Undo, and a repeat-set action.
- Set totals, flagged and unassessed rep counts, average timing, grouped flags, and expandable rep details.
- System, Light, and Dark themes with one adaptive green action accent.
- Wrapping action labels at accessibility text sizes. Camera-control icons stay inside 44-point buttons.
- Camera errors have a direct exit. Closing setup does not create an empty summary. Completed reps remain available after an error.
- Cancelled video imports cannot open a late session. Temporary files are removed.
- Gemini setup is offered when the API key is absent. Unsaved key edits have a native discard confirmation.

Design input:
- Installed and applied `appllama-usage` and `appllama-app-design-skill` from https://github.com/Appllama/appllama-skills.
- The Appllama screen-library connector was not available. Reviewed the public Strong reference image and public feature descriptions. This is not a completed 10-screen-per-type benchmark review.
- The UI swipe search had no matches. No swipe IDs were used.

Verification:
- Simulator build-for-testing and unsigned iPhone Release build passed.
- 29 scratch regression assertions passed, including atomic history restore, restore idempotency, set statistics, tracking recovery, and mocked Gemini responses.
- iPhone SE (3rd generation), iOS 18.3, dark theme: the five UI flows passed across the initial and corrected runs. Checks cover favorites/selection persistence, camera error exit, history/detail/delete/Undo, accessibility XXXL, photo-picker cancel, unsaved-key discard, edge-swipe back, and return from the background.
- iPhone 17 Pro, iOS 26.3, light theme: all five flows passed across the initial and corrected runs. The final run passed favorites/camera exit, accessibility XXXL, unsaved-key discard, edge-swipe back, and return from the background. Result: `/tmp/formcoach-ui/appllama-pro-fix.xcresult`.
- Screen recordings and screenshots are in `/tmp/formcoach-ui`. UI tests use the separate `com.furkangok.FormCoach.UIReview` app and sample history. No test target or fixture was added to the repository.
- Reviewed stills and sampled frame sequences. Instruments reported that Animation Hitches is unsupported on this simulator. Full-speed motion quality and sustained 60 fps on a physical Release device are not established.
- Live camera tracking, live Gemini review, and headphone speech still need a real-device check.
