# Recall Tutor — releasing the version without a subscription

## Before uploading

- [ ] Publish `PRIVACY.md` at https://gunaratne.com/recall-tutor/privacy. The app links to it.
- [ ] Raise the version and build number in Xcode (now 1.2, build 9).
- [ ] Try the voice tutor on an iPhone, with the speaker and with headphones: Ask, turning cards while it talks, mute, a phone call, locking the phone.
- [ ] Archive and validate in Xcode.

## In App Store Connect

- [ ] Remove **Recall Tutor Pro** (`com.gunaratne.recalltutor.promonthly`) from sale. Removing it from the app doesn't stop it: people who already subscribe keep being charged until the subscription is removed from sale or they cancel. Decide whether to offer refunds.
- [ ] Update the App Privacy answers. No email address, name, purchases or usage data are collected any more.
- [ ] Replace the description, What's New and review notes with the ones in `APP_STORE_CONTENT.md`.
- [ ] Give App Review a Gemini key in the review notes. The app can't make lectures without one.
- [ ] Replace screenshots that show sign-in or the paywall.

## After it's out

- [ ] Leave Firebase running until few people use old versions, then delete the `recall-tutor-users` collection and the project's Google and Apple sign-in setup.
