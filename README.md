# workout-app

Form Coach is a personal iPhone app for exercise form review. It uses Apple Vision to measure body positions. It counts reps, draws a body overlay, and speaks cues. Gemini can review a completed set.

## Run the app

1. Open `FormCoach.xcodeproj` in Xcode.
2. Select the FormCoach target. Open Signing & Capabilities and select your team.
3. Connect an iPhone with iOS 18 or later. Select it as the run destination.
4. Build and run.
5. To use Gemini, open Settings in the app. Enter your API key. Tap **Check connection**, then **Save**.

The connection check reads model metadata. It does not submit a workout or generate a review.

## Use the app

- Tap **Change** to select an exercise. Use the star to save a favorite. Select a camera. Open the camera, then tap **Start set**. The 10-second countdown gives you time to move into position. Counting starts after the countdown.
- To use a recording, tap **Analyze a video**. Analysis starts when the video opens.
- Tap **Finish set** to end the set. Completed reps are saved on the phone.
- Open **Saved sets** with the clock button. Open a set to read its measurements and saved review. Search by exercise or browse by date. Swipe a set to delete it. Tap **Undo** to restore the last deletion.
- Settings has System, Light, and Dark themes. Unsaved API-key edits require Save or Discard.
- If the app enters the background, it ends the current set and saves completed reps.

## Data flow

`Camera or imported video → Vision → exercise rules → overlay, reps, speech → saved set`

Optional coaching:

`Rep results + up to 6 photos → Gemini API → written and spoken review`

The app calls Gemini directly. It does not need a separate server. The API key is stored in the iPhone Keychain. Settings lets you disable automatic coaching or exclude photos. Saved history contains measurements and review text. It does not contain photos or video. Imported temporary files are removed when the session closes.

## Exercises

Squat, Romanian deadlift, deadlift, lunge, hip thrust, bench press, push-up, dip, overhead press, pull-up, lat pulldown, row, biceps curl, lateral raise, and triceps pushdown.

## Validation and limits

Build checks and local regression results are recorded in `CONTEXT.md`. Local checks use synthetic movement and mocked API responses. They do not establish tracking accuracy on a person.

The exercise thresholds are initial values. Camera position and joint visibility affect the measurements. A tracking gap discards the current incomplete rep. A rep with no flags is not proof of correct form. Vision body tracking needs a real iPhone for app validation; the simulator can display the interface.

Real camera sessions, headphone speech, and a live Gemini review still need a device check.

## Design review

This iteration uses the [Appllama app design skill](https://github.com/Appllama/appllama-skills/tree/main/skills/appllama-app-design-skill): native navigation, semantic surfaces, one action accent, large text, and simulator flow checks. The project remains native SwiftUI. The Appllama screen-library connector was not available.

## Source map

- `ExerciseCatalog.swift`: exercise rules and initial thresholds.
- `FormAnalyzer.swift`: tracking state and rep timing.
- `FrameSources.swift`: camera and video input.
- `SessionModel.swift`: session state, countdown, voice, and coaching.
- `SessionHistory.swift`: local history storage.
- `GeminiCoach.swift`: API requests, response validation, and Keychain access.
- `HomeView.swift`, `SessionView.swift`, `HistoryView.swift`, `SettingsView.swift`: interface.

Google API references: [structured output](https://ai.google.dev/gemini-api/docs/generate-content/structured-output), [model metadata](https://ai.google.dev/api/models).
