# Recall Tutor (iOS)

A study app that turns any topic into a short lecture of visual cards, a recall quiz, and a voice tutor you can interrupt with questions. [On the App Store](https://apps.apple.com/us/app/recall-tutor/id6789984919).

<p>
  <img src="screenshots/iphone-6.9/1-lecture.png" width="230" alt="Lecture cards" />
  <img src="screenshots/iphone-6.9/3-quiz.png" width="230" alt="Recall quiz" />
  <img src="screenshots/iphone-6.9/2-voice.png" width="230" alt="Voice tutor" />
</p>
<!-- TODO: short screen recording of Ask interrupting the voice tutor -->

## How it works

- **Lecture:** a topic and a reading level (Elementary to University) become a structured lecture, split into cards with charts and diagrams. The densest cards get an illustration, which is kept so that it's paid for once.
- **Recall quiz:** questions come from the cards and aim at understanding rather than verbatim recall. Mastery is tracked per topic.
- **Voice tutor:** a Gemini Live session reads each card aloud and answers spoken questions. Tapping *Ask* interrupts it mid-sentence.
- **Video:** a short narrated video of the lecture.
- **Your own key:** everything runs on the user's Gemini key, stored in the Keychain and sent only to Google. There are no accounts, no subscription and no server.

[ARCHITECTURE.md](ARCHITECTURE.md) explains how the code is organized.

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
