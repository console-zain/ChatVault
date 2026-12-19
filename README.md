# ChatVault

**Status: Still in development.** The first public release is a hosted web app that reviewers can try from a link. GitHub hosts the source. Release checks and hosting are still pending. An Android APK can follow through GitHub Releases.

ChatVault is a Flutter reader for exported WhatsApp conversations. Open directly to Chats with no login. The Android app keeps archives in private device storage, and the web app keeps them in the current browser profile. There is no hosted archive storage or chat upload.

## Run in Edge

```powershell
flutter pub get
flutter run -d web-server --web-hostname 127.0.0.1 --web-port 8080
```

Open the printed URL in your regular Edge profile. Use the same URL and browser profile to reopen saved chats. Flutter can also launch Edge with `flutter run -d edge`, which may use a temporary browser profile.

From **Chats**, use **+** to import a WhatsApp ZIP (up to 32 MiB), or select UTF-8 `.txt` exports (up to 2 MiB each) together with companion files. Review the chat name and confirm. Chat type is detected from the sender count, and the sender named **You** is treated as you. If that label is absent, choose your name or emoji in **Which sender are you?** Inside a conversation, **+** adds another text export to that chat. In **Chat details**, use **Edit chat**, **Add picture**, or **Imported files → Delete import**. Deleting an import preserves entries with another source and leaves the original file on your device. Calls shows recognized records included in the text export. Review matched files, missing references, and unused files before saving. For a single conversation, you can keep unattached files separately in Chat details. Open linked images and playable videos from their messages. Other supported files download locally.

The reader keeps the current date visible as you scroll. Use the calendar beside Search to jump to a day with archived entries. In an identified one-to-one chat, the chat name is also the contact’s display alias. Omitted attachments show a type icon with their caption underneath, and WhatsApp group notices appear centered.

When you delete a chat or import, remove a picture, or remove a saved group link, **Undo** is available for seven seconds before the app removes the data.

For a profile picture, Edge accepts PNG, JPEG (.jpg or .jpeg), and WebP up to 8 MiB, with a maximum of 8,192 pixels per side and 32 megapixels. Dates display in full-month form, such as `02/June/2026`. Use **Settings → Import date order** to change the fallback for ambiguous dates in future imports. Confirm it belongs to the same chat and use **Merge matching entries** to merge supported matches. Save errors distinguish sender conflicts from browser storage failures.

**Chat locks:** Long-press or right-click a chat row for its actions. With the row focused, use Shift+F10 or the Menu key. Select **Lock chat**, then enter and confirm that chat's password. Locked and pinned states appear beside the WhatsApp source mark. Tap a locked row and enter its password to open the reader. To remove the lock, select the chat name, choose **Remove lock** in Chat details, and enter that chat’s password again. Three failed attempts use up that chat's attempts until the next local calendar day. Passwords cannot be recovered. The lock controls access inside the app. It adds no archive encryption.

**Edge:** Open a chat’s details and choose **Export chat**, or use **Settings → Export all chats**. Choose **Text only** or **Include media in ZIP**. Locked chats are excluded from bulk exports. To restore, use **Settings → Restore backup**, choose a ChatVault web backup, review new and existing chats, and confirm. Backups are readable files and are limited to 64 MiB. Keep the same site address and browser profile to retain your archive. Chat locks use browser cryptography on HTTPS or localhost.

**Android:** Older encrypted archives remain available through **Open chats from the previous vault** in Chats, when applicable. They still use the previous vault password. [Chat flow](docs/APP_FLOW.md#lock-a-chat)

## Build for static hosting

```powershell
flutter pub get
flutter build web --release --no-web-resources-cdn
```

Host `build/web` at the root of a stable, dedicated HTTPS origin. Vercel Hobby is the chosen host for the personal portfolio demo. To upload the prebuilt folder, run `npx vercel deploy build/web` and choose the **Other** preset with the build command disabled. Use the production address when verifying archive persistence because IndexedDB is scoped to the site origin. Add an open-source license before public release. Use synthetic portfolio data and keep real exports out of the repository.

[Flutter web deployment](https://docs.flutter.dev/deployment/web) · [Vercel build settings](https://vercel.com/docs/builds/configure-a-build) · [Vercel Hobby plan](https://vercel.com/docs/plans/hobby)

## Source layout

- `lib/app/` contains app startup and navigation. `lib/main.dart` is the Flutter entry point.
- `lib/import/` contains the WhatsApp parser, import review, and archive message conversion. `lib/platform/` contains platform file pickers.
- `lib/archive/` contains archive models, storage, and merge matching.
- `lib/chats/`, `lib/calls/`, and `lib/settings/` contain the library features. `lib/theme/` contains shared styling.
- `android/` contains the native adapter. `web/` contains the browser entry assets. `tool/` contains verification scripts.

See the [implementation plan](docs/IMPLEMENTATION_PLAN.md) and [technical requirements](docs/TRD.md) for release status and architecture.

## Native development

The Android adapter remains in the repository. To run it on a connected phone or emulator, use `flutter devices` and `flutter run -d <device-id>`.

Run `flutter analyze` for static checks. After building the web app, run `node tool/check_edge_archive.cjs` with Playwright available to Node and Microsoft Edge installed for the synthetic archive smoke check. Set `CHATVAULT_EDGE_FOLDER_IMPORT=1` to run the mixed-folder import and append check. Set `CHATVAULT_EDGE_RELEASE_AUDIT=1` and make `axe-core` available to Node to run the accessibility and large-archive checks. See the [development log](docs/DEVELOPMENT_LOG.md) for verification results and the remaining web work.
