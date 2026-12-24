# Recall Tutor architecture

Recall Tutor is an iOS 26 app written in SwiftUI and Swift 6. It has no third-party
packages, and no server except a small one for App Review. Everything AI runs on the
student's own Gemini key.

## Two parts

| | What's in it | Depends on |
|---|---|---|
| `Packages/RecallTutorCore` | Everything that works without a screen or audio hardware: the state behind the screens, quiz rules, Gemini requests, the voice tutor, video editing, files | Apple frameworks |
| `RecallTutor` | The app: screens, the microphone and speaker, the key in the Keychain | `RecallTutorCore` |

New logic belongs in the core when it doesn't need UI or audio hardware, because that's
where it can be tested. The core never imports SwiftUI. What it needs from the app comes in
through two protocols: `GeminiAccess`, for the key, and `VoiceAudio`, for the microphone and
speaker. Tests have their own versions of both.

## RecallTutorCore

| Folder | |
|---|---|
| `Study` | The state behind the screens: `LectureModel`, `QuizModel`, `TopicsModel`, `StudyPreferences` |
| `Models` | `Conversation`, `QuizQuestion`, `Topic`, `ReadingLevel` |
| `AI` | `GeminiClient` sends requests, `TutorAI` knows what to ask for, `Prompts` how. All model names are in `GeminiModel` |
| `Lecture` | `CardSplitter` makes cards of a lecture, `MarkdownBlock` makes text and diagrams of a card |
| `Quiz` | `QuizGame` has the rules and score, `Mastery` how well a topic is known |
| `Topics` | The topics that come with the app |
| `Live` | `VoiceTutor` decides what the tutor talks about, `LiveSession` is its conversation over a WebSocket |
| `Video` | `SceneRenderer` has scenes made, `VideoEditor` puts them together |
| `Storage` | `ConversationHistory` and `TopicStock`, in JSON files |

## The app

| Folder | |
|---|---|
| `App` | The entry point and `MainView`, which shows the home screen or the lecture |
| `Features` | One folder per screen or feature |
| `Services` | The Gemini key and the Keychain |
| `DesignSystem` | Colors, fonts, buttons and small reusable views |

### State

| Type | Owns |
|---|---|
| `LectureModel` | The lecture on screen and writing it. Creates the `QuizModel` and `VoiceTutor` that go with it |
| `QuizModel` | One quiz: loading questions, feedback and the time limit, around a `QuizGame` |
| `VoiceTutor` | One lecture's voice: a `LiveSession`, the audio, and what it should be talking about |
| `TopicsModel` | The suggestions on the home screen |
| `StudyPreferences` | The reading level, and whether onboarding was completed |
| `AISettings` | The Gemini key or App Review code, and the client that uses it |
| `LectureVideoModel` | Making the video of the lecture on screen |

`RecallTutorApp` creates the long-lived ones, passes them to each other and puts them in the
environment. There are no singletons. Views read
the models and call their methods, and don't change state that belongs to a model.

## Worth knowing

- **Text streams in.** While a lecture is being written its last card is incomplete, so
  the voice tutor only gets `finishedCards`. `CardSplitter` never changes earlier cards as
  text is added, and a test makes sure of that.
- **Cancelling.** Closing a lecture cancels writing it. A cancelled stream ends without an
  error, so check `Task.isCancelled` before saving anything.
- **The student pays.** Lectures, illustrations and videos are kept and used again. Topics
  are asked for in batches that last three launches.
- **New topics.** Each launch shows topics the student hasn't seen, and so does coming back
  after an hour. `TopicStock` has the next ones waiting, so they appear right away, and
  remembers the last 60 in each section. `TopicsModel` refills it in the background.
- **App Review** gets a code (`RECALL-…`) to enter instead of a key. `ReviewAccess` swaps it
  for a key at `https://gunaratne.com/recall-tutor/review`. The code is kept in the Keychain
  and the key only in memory, so the app asks for it again each time it opens. The server is
  in `server/podpal-review` in the gunaratne.com repository, and is turned off after the review.
- **Old files.** The history has to stay readable for people who update. Tests cover the
  format in the App Store. A history file that can't be read is copied before
  it's replaced.
- **Audio.** One engine plays and records, with Apple's echo cancellation. The microphone
  isn't touched until the first question. See `TutorAudio`.

## Design

- **One accent color**, a bright orange. White on it doesn't reach WCAG AA for small text
  (3.6:1). That's a deliberate choice for its look. Green and red are only for right and wrong,
  and always come with an icon.
- **Buttons:** `.primary` for the main thing on a screen, `.secondary` for the alternative.
- **Text size:** everything follows the text size of the phone. Bars stop growing earlier, with
  `barTextSize()`, because they have to stay on one line.
- **iPad:** `readableWidth()` keeps lines short.
- **Figures:** the digits in Baskervville are old-style by default. The copies in `Fonts` have
  its lining figures in their place, so that scores and lists line up.

## Tests

```bash
cd Packages/RecallTutorCore && swift test
```

`LectureModelTests` go through writing a lecture, closing it halfway, errors and a missing
key. `LiveSessionTests` and `VoiceTutorTests` run real conversations against a WebSocket server on the same machine,
and `VideoTests` make and join real video files.
