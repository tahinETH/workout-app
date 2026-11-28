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
