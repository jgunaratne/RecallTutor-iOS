# Recall Tutor architecture

Recall Tutor is an iOS 26 app written in SwiftUI and Swift 6. It has no third-party
packages and no server. Everything AI runs on the student's own Gemini key.

## Two parts

| | What's in it | Depends on |
|---|---|---|
| `Packages/RecallTutorCore` | Everything that works without a screen: models, reading lectures, quiz rules, Gemini requests, the live voice connection, video editing, files | Apple frameworks |
| `RecallTutor` | The app: screens, the state behind them, the microphone and speaker | `RecallTutorCore` |

New logic belongs in the core when it doesn't need UI or audio hardware, because that's
where it can be tested. The core never imports SwiftUI or reads settings. The app passes
in what it needs, such as a `GeminiClient` with the key.

## RecallTutorCore

| Folder | |
|---|---|
| `Models` | `Conversation`, `QuizQuestion`, `Topic`, `ReadingLevel` |
| `AI` | `GeminiClient` sends requests, `TutorAI` knows what to ask for, `Prompts` how. All model names are in `GeminiModel` |
| `Lecture` | `CardSplitter` makes cards of a lecture, `MarkdownBlock` makes text and diagrams of a card |
| `Quiz` | `QuizGame` has the rules and score, `Mastery` how well a topic is known |
| `Topics` | The topics that come with the app |
| `Live` | `LiveSession`, the voice conversation over a WebSocket, and what the tutor is told |
| `Video` | `SceneRenderer` has scenes made, `VideoEditor` puts them together |
| `Storage` | `ConversationHistory` and `TopicCache`, in JSON files |

## The app

| Folder | |
|---|---|
| `App` | The entry point and `MainView`, which shows the home screen or the lecture |
| `Features` | One folder per screen or feature |
| `Services` | Settings and the Keychain |
| `DesignSystem` | Colors, fonts and small reusable views |

### State

| Type | Owns |
|---|---|
| `LectureModel` | The lecture on screen and writing it. Creates the `QuizModel` and `VoiceTutor` that go with it |
| `QuizModel` | One quiz: loading questions, feedback and the time limit, around a `QuizGame` |
| `VoiceTutor` | One lecture's voice: a `LiveSession`, `TutorAudio`, and what it should be talking about |
| `TopicsModel` | The suggestions on the home screen |
| `StudyPreferences` | The reading level, and whether onboarding was completed |
| `AISettings` | The Gemini key, and the clients that use it |

`RecallTutorApp` creates the long-lived ones and puts them in the environment. Views read
the models and call their methods, and don't change state that belongs to a model.

## Worth knowing

- **Text streams in.** While a lecture is being written its last card is incomplete, so
  the voice tutor only gets `finishedCards`. `CardSplitter` never changes earlier cards as
  text is added, and a test makes sure of that.
- **Cancelling.** Closing a lecture cancels writing it. A cancelled stream ends without an
  error, so check `Task.isCancelled` before saving anything.
- **The student pays.** Lectures, illustrations and videos are kept and used again. Topic
  suggestions are kept for a day.
- **Old files.** History and topics have to stay readable for people who update. Tests
  cover the formats in the App Store. A history file that can't be read is copied before
  it's replaced.
- **Audio.** One engine plays and records, with Apple's echo cancellation. The microphone
  isn't touched until the first question. See `TutorAudio`.

## Tests

```bash
cd Packages/RecallTutorCore && swift test
```

`LiveSessionTests` run real conversations against a WebSocket server on the same machine,
and `VideoTests` make and join real video files.
