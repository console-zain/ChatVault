# ChatVault

ChatVault is being prepared for its web release. Microsoft Edge is the verified browser. An Android APK can follow through GitHub Releases.

ChatVault is a Flutter reader for exported WhatsApp conversations. Open directly to Chats with no login. The Android app keeps archives in private device storage, and the web app keeps them in the current browser profile. There is no hosted archive storage or chat upload.

## Run in Edge

```powershell
flutter pub get
flutter run -d web-server --web-hostname 127.0.0.1 --web-port 8080
```

Open the printed URL in your regular Edge profile. Use the same URL and browser profile to reopen saved chats. Flutter can also launch Edge with `flutter run -d edge`, which may use a temporary browser profile.

From an empty **Chats** screen, choose **Import a WhatsApp export**. After your first import, use **+**. To try the app with fictional data, save the [sample WhatsApp export](web/sample-chat.txt) as a text file and choose it in the picker.

- **Files** accepts WhatsApp ZIPs up to 32 MiB and UTF-8 text exports up to 2 MiB each, with optional companion files. Review the chat and choose the sender labels that identify you when prompted.
- **Folder** reviews multiple exports together. Confirm which exports belong to one conversation, choose a new or existing chat, and map sender names before saving.
- Inside a conversation, **+** adds another import. **Chat details** has **All media**, **Chat calls**, and **Imported files**. Deleting an import preserves entries that also belong to another source and leaves the original files on your device.

Open linked images and supported videos from their messages. Other supported attachments download locally.

The reader keeps the current date visible as you scroll. Use the calendar beside Search to jump to a day with archived entries. In an identified one-to-one chat, the chat name is also the contact’s display alias. Omitted attachments show a type icon with their caption underneath, and WhatsApp group notices appear centered.

When you delete a chat or import, remove a picture, or remove a saved group link, **Undo** is available for seven seconds before the app removes the data.

For a profile picture, Edge accepts PNG, JPEG, and WebP up to 8 MiB, with a maximum of 8,192 pixels per side and 32 megapixels. Use **Settings → Import date order** to choose how future imports interpret ambiguous dates. When adding an export to an existing chat, confirm that it belongs there and use **Merge matching entries** to combine confirmed overlaps.

**Chat locks:** Long-press or right-click a chat row for its actions. With the row focused, use Shift+F10 or the Menu key. Select **Lock chat**, then enter and confirm that chat's password. Locked and pinned states appear beside the WhatsApp source mark. Tap a locked row and enter its password to open the reader. To remove the lock, select the chat name, choose **Remove lock** in Chat details, and enter that chat’s password again. Three failed attempts use up that chat's attempts until the next local calendar day. Passwords cannot be recovered. The lock controls access inside the app. It adds no archive encryption.

**Edge:** Open a chat’s details and choose **Export chat**, or use **Settings → Export all chats**. Choose **Text only** or **Include media in ZIP**. Locked chats are excluded from bulk exports. To restore, use **Settings → Restore backup**, choose a ChatVault web backup, review new and existing chats, and confirm. Backups are readable files and are limited to 64 MiB. Keep the same site address and browser profile to retain your archive. Chat locks use browser cryptography on HTTPS or localhost.

**Android:** Older encrypted archives remain available through **Open chats from the previous vault** in Chats, when applicable. They still use the previous vault password. [Chat flow](docs/APP_FLOW.md#lock-a-chat)

## Build for static hosting

```powershell
flutter pub get
flutter build web --release --no-web-resources-cdn
```

Host `build/web` at the root of a dedicated HTTPS origin. For Vercel, use the **Other** preset with the build command disabled. Preview the static folder with `npx vercel deploy build/web`. For the public release, deploy with `npx vercel deploy build/web --prod` and verify archive persistence in Edge at the stable production address. IndexedDB is scoped to the site origin. The synthetic demo export is served at `/sample-chat.txt`.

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

## Verification

Run `flutter analyze` for static checks. With Microsoft Edge and Node.js installed, set up the browser checks from the repository root after building the web app.

```powershell
npm install --prefix .tmp/edge-checks playwright axe-core
$env:NODE_PATH = "$PWD/.tmp/edge-checks/node_modules"
node tool/check_edge_archive.cjs
```

Set `CHATVAULT_EDGE_FOLDER_IMPORT=1` for the mixed-folder import check or `CHATVAULT_EDGE_RELEASE_AUDIT=1` for the accessibility and large-archive audit. See the [development log](docs/DEVELOPMENT_LOG.md) for results.

## License

ChatVault's original source is licensed under the [MIT License](LICENSE). Bundled third-party assets and development skills retain their own licenses, including [Noto Color Emoji](web/NotoColorEmoji-OFL.txt).
