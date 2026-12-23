# Recall Tutor (iOS)

A study app that turns any topic into a short lecture of visual cards, a recall quiz, and a voice tutor you can interrupt with questions. [On the App Store](https://apps.apple.com/us/app/recall-tutor/id6789984919).

<p>
  <img src="screenshots/app-store-6.7in/2.png" width="230" alt="Lecture cards" />
  <img src="screenshots/app-store-6.7in/3.png" width="230" alt="Recall quiz" />
  <img src="screenshots/app-store-6.7in/5.png" width="230" alt="Voice tutor" />
</p>
<!-- TODO: short screen recording of Ask interrupting the voice tutor -->

## How it works

- **Lecture generation:** a topic plus a reading level (Elementary → University) is turned into a structured lecture, then split into cards (`Logic/CardSplitter.swift`). Dense cards get a generated illustration, cached per lecture.
- **Recall quiz:** questions are generated from the lecture and aim at understanding rather than verbatim recall. Mastery is tracked per topic.
- **Voice tutor:** a Gemini Live session reads each card aloud and answers spoken questions. Tapping *Ask* interrupts it mid-sentence.
- **Your own key:** everything runs on the user's Gemini key, stored in the Keychain and sent only to Google. There are no accounts, no subscription and no server.

```
SwiftUI views ─► ChatModel ─► TutorAI ─► GeminiClient (lectures, quizzes, topics)
                    ├─ CardImageGenerator, VideoService ─► GeminiClient (pictures, speech, video)
                    └─ VoiceTutorManager ─┬─ LiveSession (WebSocket to Gemini Live)
                                          └─ TutorAudio (AVAudioEngine)
```

`Packages/RecallTutorCore` holds what works without a screen or audio hardware: the Gemini client, the live connection and what the voice tutor is told. That's where the tests are. It has the same structure as PodPal's `PodPalCore`.

## Models

All named in `GeminiModel.swift`.

| For | Model |
|---|---|
| Lectures, quizzes, feedback, topics | `gemini-helium` |
| Voice tutor | `gemini-live-1` |
| Illustrations | `gemini-nano-banana-3` |
| Video scenes | `gemini-omni-1.2-flash` |
| Video narration | `gemini-3.8-flash-tts` |

Illustrations and videos need billing turned on for the key. Without it, lectures just don't have pictures.

## Stack

Swift · SwiftUI · AVAudioEngine · Keychain · iOS 26. No third-party packages.

## Run it

1. Open `RecallTutor.xcodeproj` in Xcode 26 or later and set your signing team.
2. Build and run, then add a Gemini key when asked. In the simulator you can launch with `SIMCTL_CHILD_GEMINI_API_KEY=...` instead.
3. Run the tests with `swift test` in `Packages/RecallTutorCore`.
