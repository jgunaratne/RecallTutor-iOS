# Release checklist for version 2.0

The App Store has version 1.2 (July 2026), with accounts and the Recall Tutor Pro
subscription. Version 2.0 has neither.

## 1. Age

- [x] Reading levels stay as they are (December 23). They describe how a lecture is written, and adults read at every level
- [ ] Choose an age rating with Google's Gemini API terms in mind (https://ai.google.dev/gemini-api/terms): keys are for people 18 and older, and an app must not be "directed towards or is likely to be accessed by" people under 18. The listing doesn't mention children or school, and the setup screen says you have to be 18

## 2. Try it on an iPhone

- [x] A first try with a real key went well (December 23), before the redesign of December 24. Check these in the current version:
- [ ] Ask, on the speaker and with AirPods. Ask again after connecting or disconnecting them
- [ ] A phone call during a lecture, then Reconnect. Lock and unlock the phone
- [ ] A whole quiz, then Go Deeper
- [ ] With billing on: illustrations, and a 30 second video. Take the quiz while the video is being made, then play it
- [ ] Update from version 1.2 rather than installing fresh: the saved lectures are still there
- [ ] VoiceOver, and the largest text size
- [ ] Close the app and open it again a few times with a real key: new topics each time, and none that came before

## 3. App Store Connect

- [ ] Subscriptions: remove Recall Tutor Pro (`com.gunaratne.recalltutor.promonthly`) from sale. People who already subscribe keep being charged until they cancel or the subscription is removed from sale. Decide about refunds
- [x] Privacy policy: the new https://gunaratne.com/recall-tutor/privacy is live (December 24). The text is in `PRIVACY.md`
- [ ] App Privacy: go through the answers again. There are no accounts, purchases or analytics now. AI requests go to Google with the person's own key: decide whether to declare them (User Content and Audio Data, for App Functionality)
- [ ] Age rating: answer the current questions, including the ones about AI
- [ ] New version 2.0, with the text from `APP_STORE_CONTENT.md` and the pictures from `screenshots`

## 4. Upload

- [ ] `cd ~/git/RecallTutor-iOS && git switch main && git pull && open RecallTutor.xcodeproj`
- [ ] Choose Any iOS Device, then Product > Archive
- [ ] Distribute App > App Store Connect > Upload
- [ ] If the upload says the build number is taken, raise Build in the target's General tab. It's 11 now

## 5. Submit

- [x] App Review access is on at gunaratne.com until January 23, 2027. It lends the app the key from `/root/.env` on the server. To renew it or change the key, run `recalltutor-review on` there
- [ ] Put the review code in the review notes. It's in `/root/recalltutor-review-code.txt` on the server. Never put the key there
- [ ] Check at Google that the key has a low spending limit
- [ ] Choose Manually release this version
- [ ] After approval: run `recalltutor-review off` on the server, then release

## 6. Afterwards

- [ ] Update Recall Tutor's picture on gunaratne.com
- [ ] Keep Firebase running until few people use version 1, then delete the `recall-tutor-users` collection and the sign-in setup
