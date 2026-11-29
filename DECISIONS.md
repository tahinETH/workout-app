# Decision log

## 2026-11-28 — Existing direction

Source: the user supplied the earlier build discussion in an attachment. The source files confirm this architecture.

- Build a personal native iPhone app. Use Vision for live tracking and speech cues.
- Use Gemini 3.8 Flash for reviews after each set. Keep the API key in Keychain.
- Use one analysis engine for camera input and imported video.
- Keep the current direct API connection. A separate server is not required for this personal app.

## 2026-11-28 — Continue the build

The user asked for continued work across UI, user experience, and backend code. The user also specified `https://github.com/tahinETH/workout-app.git` and requested an initial commit and push to `main`.

Implementation choices under this instruction:

- Add a camera preview and a 10-second countdown. Setup movements must not count before the set starts.
- Save completed sets locally. Update the same saved record when a Gemini review arrives.
- Keep photos and video out of the history file. Remove the imported temporary video after the session closes.
- Reset incomplete rep state when tracking or required signal joints are lost. Do not join movements across a timestamp gap.
- End a set when the app enters the background. Save its completed reps.
- Add a Gemini connection check and a photo-sharing toggle. The connection check reads model metadata only.
- Show Keychain and history write failures. Do not replace an unreadable history file.
- Keep rep timing labels neutral: time to peak and time to return. The first phase is not downward motion for every exercise.

Evidence: source inspection found automatic counting during setup, no history store, ignored Keychain write errors, and incomplete rep state retained when poses were missing.

The swipe search returned no native iOS UI examples. No swipe IDs were used.

## 2026-11-28 — User correction

The user clarified that continued building includes proposing and implementing improvements across UI, user experience, and backend code. The scope is broader than completing the previous file list. The user also requested a GitHub push. No further reason was given.

## 2026-11-28 — Verification corrections

- The simulator UI check first tapped the photo-switch label area. A tap on the switch control confirmed that the setting changes.
- I first suspected that the search position caused the next failure. The detailed test log showed a Keychain error alert over Settings. The search-overlap diagnosis was not confirmed.
- Settings now writes the key only when its value changes. This lets a user change local settings without an unnecessary Keychain write. Real key-write failures still show an error.
- Search is below the page title. This keeps its position separate from the session controls.

## 2026-11-28 — UI and simulator iteration

The user asked for more UI and UX improvements, issue fixes, simulator testing, and a GitHub push.

Implementation choices:
- Put the selected exercise and its setup steps on the home screen. Move the full catalog to a searchable sheet. Add persistent favorites.
- Keep the home content scrollable. The old fixed control panel used much of the screen and could limit space at large text sizes.
- Add recent sets to the home screen. Group history by day and add exercise search.
- Show set statistics and common flags before individual rep details. Reps without checks are not counted as passed.
- Add Undo after history deletion. Write the restored record before changing the displayed history.
- Add a direct exit from camera setup and a clear Finish set control. Keep completed reps when closing after an error.
- Add video-import cancellation. A cancelled import must not open a session after loading finishes.
- Offer Gemini setup when no API key is stored. Do not start a request that is certain to fail because the key is absent.

The UI swipe search returned no matches. No swipe IDs were used. Simulator tests use a separate app identifier and sample history.


## 2026-11-28 — Appllama skills

The user asked to use `Appllama/appllama-skills` for this app. Installed and read `appllama-usage` and `appllama-app-design-skill`. The screen-library MCP is not available in this session. Use the standalone design guidance with the existing SwiftUI project.

Applied choices:
- Use native navigation, sheets, lists, search, and settings controls.
- Replace forced dark mode with System, Light, and Dark choices.
- Use one green action accent with separate values for each theme. Use native semantic surfaces. Custom action corners are 16 points; standard controls retain native shapes.
- Keep the camera viewfinder black. Use explicit foreground colors on the viewfinder.
- Protect unsaved API-key edits. Close shows a native discard confirmation. The cancel action keeps the edits; on iOS 26, tapping outside the popover cancels. Other settings apply at once.
- Add selection feedback to exercise and favorite changes. Keep system navigation motion.

Source review: the public Strong app image shows a compact set table, separate exercise details, and a distinct Finish action (`https://www.strong.app/`). Use this separation of results and detail, without copying its visual design. Hevy's public feature text was available, but its image server returned HTTP 403. Do not claim a full screen-library review. The swipe search had no matching UI examples; no swipe IDs were used.

Verification corrections:
- A screenshot showed truncated action labels at accessibility XXXL. Custom action labels now wrap, omit the decorative icon at accessibility sizes, and have a minimum 44-point height.
- The large-text camera error screen now scrolls, so its exit action remains reachable.
- A history UI check swiped a text label rather than the row. The check now swipes the full cell and handles both partial and full swipe deletion.
- The accent contrast calculation gives 7.24:1 against white in light mode and 12.00:1 against black in dark mode.
- Instruments reported that Animation Hitches is not supported on this simulator platform. No measured 60 fps claim is made. Physical-device performance remains a separate check.


## 2026-11-29 — Final checks

- The SE favorite tap did not update the star in the first recording. Give the full 44-point star label a rectangular touch area. The next SE run passed favorite selection and persistence checks.
- Use fixed 20-point camera-control symbols inside 44-point buttons. At accessibility XXXL, the earlier symbols grew beyond their button frames.
- The iOS 26 discard confirmation uses a native popover. Its cancel path is a tap outside the popover. The earlier test incorrectly required a visible Keep editing button on both OS versions.
- The native edge-swipe check on SE passed when the gesture started at the screen edge. No navigation override was added.
- The three affected SE flows passed after these corrections. The history and photo-picker flows had passed in the preceding run.
- The final Pro run passed the three affected flows. Both tested device sizes now pass all five flows across the initial and corrected runs. The unsigned iPhone Release build passed after the final code changes.
