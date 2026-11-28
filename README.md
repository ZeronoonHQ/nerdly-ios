# Nerdly for iOS

An AI study companion for iPhone: turn lectures, photos of pages, PDFs and YouTube videos into structured notes,
then study them with flashcards, quizzes, mind maps and a spoken Feynman test.

Live on the App Store: [Nerdly](https://apps.apple.com/app/id6746238888).

Built by Fort Michael / Zeronoon Limited.

## What it does

**Capture from anywhere**
- Record a lecture or upload an audio file (MP3, M4A, WAV, FLAC) and get a timestamped transcript.
- Photograph a page or pick an image; the text is read with OCR and can be reviewed before saving.
- Import a PDF or book, paste text, or drop in a YouTube link (the captions become the note).

**Structured notes**
- Every source is turned into a titled note with a summary, sections and key points.
- Notes live in folders, carry tags, and can be filtered by type (audio, text, images, videos, PDFs).
- The original transcript and audio stay attached to the note.

**Study tools**
- Flashcards generated from a note, with easy / medium / hard ratings and a "needs review" queue based on
  spaced-repetition intervals.
- Multiple-choice quizzes with saved attempts and a results screen.
- Mind maps generated from a note and drawn as a tree you can pan and zoom.
- Feynman test: the app asks questions about the note out loud, you answer by voice (Apple's Speech framework),
  and the AI judges whether your explanation shows real understanding.
- "Nerdly AI": a chat sheet that answers questions about the note you are reading.

**Account and subscription**
- Sign in with Apple, Google or email, or continue as a guest (anonymous session).
- Profile with photo, in-app account deletion (removes all data and the auth user on the server).
- Subscription paywall (Superwall) backed by RevenueCat entitlements.

## How it works

```mermaid
flowchart LR
    App["Nerdly iOS app<br/>(SwiftUI)"]
    SB["Supabase<br/>Auth, Postgres schema 'nerdly',<br/>Storage 'profile-images'"]
    API["apps-api<br/>(small Node server)"]
    Claude["Claude<br/>chat, OCR, PDF"]
    Eleven["ElevenLabs<br/>speech-to-text, TTS"]
    YT["YouTube captions"]
    RC["RevenueCat + Superwall"]

    App -- "auth, notes, flashcards, quizzes (RLS)" --> SB
    App -- "user's access token" --> API
    API --> Claude
    API --> Eleven
    API --> YT
    API -- "verifies JWT, deletes account" --> SB
    App --> RC
```

- **No AI or speech keys ship in the app.** Every AI call goes to a small server ("apps-api") with the signed-in
  user's Supabase access token. The server holds the provider keys, checks the token, and answers.
- The app still sends the OpenAI-style chat request it was first written against
  (`POST /v1/chat/completions`); the server answers it with Claude in the same shape, so the screens did not have to
  change when the model provider did. `AppsAPI.jsonText` strips code fences / stray prose before JSON is parsed.
- Data is plain Supabase: one client (`Supabase.swift`), tables in the `nerdly` schema, row-level security so each
  user only sees their own rows. New users get their `profiles` row on first sign-in.
- Purchases: RevenueCat is configured synchronously at launch and logged in with the Supabase user id;
  `RCPurchaseController` feeds the entitlement to Superwall, which shows the paywall.

### Backend contract

The server is not part of this repository (it lives in the owner's infrastructure repo). To run your own, implement:

| Route | Body | Returns |
| --- | --- | --- |
| `POST /v1/chat/completions` | OpenAI-style chat request | OpenAI-style reply (`choices[0].message.content`) |
| `POST /nerdly/transcribe` | multipart `file` (m4a) | `{ transcript }` with word timestamps |
| `POST /nerdly/ocr` | multipart `image` (jpeg) | `{ text }` |
| `POST /nerdly/pdf-extract` | multipart `pdf` | `{ text }` |
| `POST /nerdly/youtube-transcript` | `{ url }` | `{ transcript, title }` |
| `POST /nerdly/tts` | `{ text }` | `audio/mpeg` |
| `POST /nerdly/delete-account` | none | `{ ok: true }` after deleting the user's rows and auth user |

All routes take `Authorization: Bearer <Supabase access token>`.

Tables used in schema `nerdly`: `profiles`, `notes`, `folders`, `tags`, `note_tags`, `transcript_entries`,
`flashcards`, `quizzes`, `quiz_questions`, `quiz_attempts`, `quiz_attempt_answers`, `mindmaps`,
`feynman_tests`, `feynman_questions`, `sessions`; plus the storage bucket `profile-images`.

## Tech stack

- Swift / SwiftUI, iOS 18.2+, Xcode 16 (synchronized project folders)
- Supabase Swift SDK (auth, PostgREST, storage)
- AVFoundation (recording, camera), Speech framework, PDFKit
- RevenueCat + Superwall for subscriptions
- Google Sign-In and Sign in with Apple
- Server side: Claude (Anthropic) and ElevenLabs behind apps-api

## Project structure

```
Nerdly/
  NerdlyApp.swift            app entry, RevenueCat + Superwall setup, root navigation
  AppsAPI.swift              AppConfig (keys/URLs from Info.plist) and the apps-api client
  Supabase.swift             the one Supabase client
  Auth/                      sign-in (Apple, Google, email, guest), registration, welcome
  CreateStructuredNote.swift raw text -> structured note
  View/
    Home.swift               notes list, folders, filters, "create note" sources
    AudioRecord.swift        record / upload audio -> transcript
    ImageCaptureView.swift   camera + OCR
    PDFUploadView.swift      PDF import
    YouTubeVideoView.swift   YouTube import
    NoteDetail/              note, transcript, quiz and flashcard tabs
    MindMap.swift            mind map generation and rendering
    AIQuestionView.swift     voice Feynman test
    NoteNerdlyAiSheet.swift  chat about a note
NerdlyUITests/NerdlyE2ETests.swift   end-to-end UI test against a live backend
Config.xcconfig              base build settings, includes Secrets.xcconfig
Secrets.example.xcconfig     every key/URL the app needs (copy to Secrets.xcconfig)
```

## Setup

1. Open `Nerdly.xcodeproj` in Xcode 16 or newer; Swift packages resolve on first open.
2. `cp Secrets.example.xcconfig Secrets.xcconfig` and fill it in. `Secrets.xcconfig` is gitignored.
   Write URLs as `https:/$()/host` (xcconfig treats `//` as a comment).

   | Setting | What it is |
   | --- | --- |
   | `DEVELOPMENT_TEAM` | your Apple team ID, for signing |
   | `SUPABASE_URL`, `SUPABASE_ANON_KEY` | your Supabase project (tables in schema `nerdly`) |
   | `APPS_API_URL` | your server implementing the routes above |
   | `REVENUECAT_API_KEY`, `SUPERWALL_API_KEY` | public SDK keys |
   | `GOOGLE_CLIENT_ID`, `GOOGLE_REVERSED_CLIENT_ID` | Google Sign-In iOS client (optional) |
   | `VAPI_PUBLIC_KEY`, `VAPI_ASSISTANT_ID` | optional; the `CallManager` voice-call scaffold is not used by any screen |
   | `PRIVACY_POLICY_URL`, `TERMS_URL` | legal pages linked from sign-up and Settings |

3. Change the bundle identifier (`com.zeronoon.Nerdly`) if you sign with your own team.
4. The values are passed to the app through `Nerdly/Info.plist` and read by `AppConfig`; a missing required value
   stops the app at launch with a message naming the setting.

To run the end-to-end test against your backend, see the header of `NerdlyUITests/NerdlyE2ETests.swift`
(set `NERDLY_E2E_EMAIL_DOMAIN` to a domain whose mail you control).

## Status

Built in 2025 and live on the App Store; version 1.0.3 (approved November 2026) moved the app from a managed
Supabase project and in-app OpenAI calls to a self-hosted Supabase stack and a Claude-backed server, so the
app ships no provider keys. Published as a portfolio snapshot of the shipping code; the working repository is private.

## License

MIT, see [LICENSE](LICENSE).
