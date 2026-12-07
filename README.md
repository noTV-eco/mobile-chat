# noemt Chat Mobile (`dev.noemt.noemt_chat`)

Dedicated Flutter Android & iOS phone and tablet client for **noemt Chat** (`https://chat.noemt.dev`), covering Telegram DMs, groups, supergroups, forum topics, channels, and unwrapped WhatsApp-bridge topics.

- **Android Application ID**: `dev.noemt.noemt_chat`
- **iOS Bundle ID**: `dev.noemt.noemtChat`
- **Runtime**: Flutter 3.50+ (`material_ui`)
- **Requires**: `sso`, `chat`, `design` | **Optional**: `telegram-bridge`

## Features

- **Adaptive Phone & Tablet Layout**:
  - **Phones (`width < 600`)**: single-pane chat list to full-screen conversation navigation with modal Room Details sheet.
  - **Tablets (`width >= 600`)**: persistent chat list sidebar + active conversation split view.
  - **Wide Tablets (`width >= 1024`)**: three-pane layout with optional collapsible Room Info, Members, Call Controls, and E2EE right drawer.
- **Two-Stage Auth**:
  - Noemt Account SSO (`https://account.noemt.dev/sso/login` + 2FA or session cookie paste) stored in `flutter_secure_storage`, sending `Cookie: noemt_sso=...` and `Origin: https://chat.noemt.dev`.
  - Telegram MTProto phone/code/2FA cloud password sign-in via `/api/auth/status`, `/api/auth/send-code`, `/api/auth/sign-in`, and `/api/auth/logout`.
- **Full Messaging & Live Sync**:
  - Filter conversations by **All**, **DMs**, **Groups**, **WhatsApp**, **Channels**, and **Archived**; search chats and in-chat messages.
  - Send, reply, edit, delete, react, pin, archive, rename, and mark read; attach files/images (up to 12 MB), send stickers and voice messages, play voice notes inline (`just_audio`), and view fullscreen photos.
  - Live `/ws` WebSocket updates with exponential backoff reconnect (`1s → 2s → 4s … 30s`) and local notifications (`flutter_local_notifications`).
- **Group Info, Forum Topics & Voice Chat Controls**:
  - Displays group descriptions, member lists with roles, forum topic switchers, shared photo galleries, and Group Voice Chat controls (start/join/mute/leave/end).
- **Optional Per-Chat E2EE**:
  - AES-256-GCM + PBKDF2-HMAC-SHA256 client-side encryption compatible with `🔒 [noemt-e2ee:v1:...]` envelopes, with per-chat passphrases persisted in `flutter_secure_storage`.
- **Bilingual UI (English & German)**:
  - Follows account language from `/api/language` with device-locale fallback and manual language/theme overrides.

## Setup & Verification

```bash
flutter pub get
dart analyze
flutter test
```

## Building for Android & iOS

```bash
# Android APK (debug / release)
flutter build apk --debug
flutter build apk --release

# iOS (on macOS with Xcode)
flutter build ios --no-codesign
```
