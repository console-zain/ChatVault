# ChatVault

**Status: Still in development.** This repository contains the development source. The hosted web release is pending.

ChatVault is a web-first Flutter archive reader for exported WhatsApp conversations. It reads the selected files locally and saves the archive in the current browser profile. The site serves the app without an account, chat upload, or hosted database.

## Run in Edge

```powershell
flutter pub get
flutter run -d web-server --web-hostname 127.0.0.1 --web-port 8080
```

Open the printed URL in your regular Edge profile. Use the same URL and browser profile to reopen saved chats. Flutter can also launch Edge with `flutter run -d edge`, which may use a temporary browser profile.

From **Chats**, use **+** to import a UTF-8 WhatsApp `.txt` file up to 2 MiB. Review the chat name, choose your sender name, and confirm. Inside a conversation, **+** adds another text export to that chat. In **Chat details**, use **Edit chat**, **Add picture**, or **Imported files → Delete import**. Deleting an import preserves entries with another source and leaves the original file on your device. Calls shows recognized records included in the text export.

For a profile picture, Edge accepts PNG, JPEG (.jpg or .jpeg), and WebP up to 8 MiB, with a maximum of 8,192 pixels per side and 32 megapixels. For an added export, review the date order and choose the sender who represents you. Confirm it belongs to the same chat and use **Merge matching entries** to merge supported matches. Save errors distinguish sender conflicts from browser storage failures.

**Edge today:** Settings offers **Light theme**, **Help and privacy**, and the **AI and account** future-update notice. ZIP/media import, portable backups, and encrypted Locked Chats are pending. Keep the same site address and browser profile. Clearing site data removes the local archive.

**Android:** Use **Settings → Locked chats** to access the protected list and **Chat details → Lock chat** to move a conversation into it.

## Build for static hosting

```powershell
flutter pub get
flutter build web --release --no-web-resources-cdn
```

Host the contents of `build/web` at the site's root. To publish to Vercel with its CLI, run `npx vercel deploy build/web` and follow the project setup prompts. For the prebuilt folder, use the **Other** preset with the build command disabled. Keep the final site URL stable because IndexedDB is scoped to the site origin. A hosted HTTPS release and a project license are pending. Keep real exports and local test data out of the repository.

[Flutter web deployment](https://docs.flutter.dev/deployment/web) · [Vercel build settings](https://vercel.com/docs/builds/configure-a-build)

## Source layout

- `lib/app/` contains app startup and navigation. `lib/main.dart` is the Flutter entry point.
- `lib/import/` contains the WhatsApp parser, import review, and archive message conversion. `lib/platform/` contains platform file pickers.
- `lib/archive/` contains archive models, storage, and merge matching.
- `lib/chats/`, `lib/calls/`, and `lib/settings/` contain the library features. `lib/theme/` contains shared styling.
- `android/` contains the native adapter. `web/` contains the browser entry assets. `tool/` contains verification scripts.

See the [implementation plan](docs/IMPLEMENTATION_PLAN.md) and [technical requirements](docs/TRD.md) for release status and architecture.

## Native development

The Android adapter remains in the repository. To run it on a connected phone or emulator, use `flutter devices` and `flutter run -d <device-id>`.

Run `flutter analyze` for static checks. After building the web app, run `node tool/check_edge_archive.cjs` with Playwright available to Node and Microsoft Edge installed for the synthetic archive smoke check. See the [development log](docs/DEVELOPMENT_LOG.md) for verification results and the remaining web work.
