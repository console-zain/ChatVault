# ChatVault — UI/UX Design Brief

**Status:** Owner's design-form choices recorded 2 December 2026. An earlier fictional browser prototype explored the owner-provided AIDesigner Liquid Metal effect behind translucent glass bubbles. The prototype files were removed on 3 December 2026. Exact colors, radius, transparency and motion still need rendered Edge review at narrow and wide widths.

## Direction and structure

ChatVault should feel **safe, elegant and futuristic**: a familiar messaging layout combined with a private archive. Avoid purple-blue gradients and generic template styling. The owner likes current Telegram glass visuals and expressive animation, but messages remain a read-only record.

On narrow browser windows and Android, Chats opens first, with a centered floating Calls / Chats / Settings navigation pill. The active destination sits in a contrasting inner pill. The single-row labels stay compact with at least 48 logical units of touch height. Wide layouts use the existing navigation rail. A full-screen reader opens from the list and Back preserves position. Wide browser windows use a split chat-list/reader layout. Edge is the primary surface for visual review. Import review is a full-screen sequence on mobile, with focused sheets or dialogs for subsidiary choices. Chat details is a visual profile page; Settings uses visual grouped cards.

## Color and type

| Role | Dark direction | Light proposal |
| --- | --- | --- |
| Canvas | Near-black #0D0F10 | Warm oyster #F4F0E7 |
| Panel | #17191B | Off-white #FFFCF7 |
| Raised/glass fallback | #1C1E20 | Warm white #FFFCF7 |
| Incoming bubble | Proposed translucent warm umber #5C463969 over near-black; solid fallback #3B302A | Proposed translucent warm ivory #EEDEC8B5; solid fallback #E9DFD0 |
| Outgoing bubble | Proposed translucent deep forest #2B5B4469 over near-black; solid fallback #204437 | Proposed translucent pale sage #C4E0B7B5; solid fallback #D8EACA |
| Primary text | Warm ivory #EEE8DF | Charcoal #242723 |
| Muted text | #BBB5AC | Contrast-tested warm dark neutral |
| Accent | Electric green #B8FF3B | Darker contrast-tested green for small text and focus |

Dark is default; Settings offers light. Near-black backgrounds and electric green on **important actions and selected states only** are approved. Do not use two greys of different shades as the incoming/outgoing distinction. The bubble and light-theme values above are choices for the next mockup, not approved final tokens. Use separate semantic error/warning colors with words/icons as well as color. The 60/30/10 idea is a hierarchy guide, not an area quota.

Use native system fonts (Roboto on Android, SF Pro on iOS, Segoe UI on Windows, language-appropriate fallbacks). Honor device text size settings. Proposed message/body size 14–16 scalable units, row names 14–16 semibold, root page headings 32 bold, secondary headings 22–24; captions must remain legible when scaled. Test Tamil, Sinhala, emoji, multiline text and long names without clipped fixed heights.

## Spacing, shape and icons

Use the requested ui-spacing 4-point system: 4, 8, 12, 16, 20, 24, 32 logical units. Start around 8 between related elements and 16+ between distinct groups. Parent gaps own sibling spacing; avoid doubled margins. Keep the chat list compact with thin dividers and the bubbles tight like WhatsApp, while touch targets remain comfortable. Inspect narrow/wide widths and large text.

Use one 16-unit radius for standard cards, list highlights, fields, glass panels and message insets. Search, floating navigation, active destinations and pill buttons use fully rounded ends that follow their height. Avatars stay circular and bubble tails stay pointed. Keep existing medium-weight outline glyphs, including a bare plus for Import with a named touch target. Keep icons offline and use source-app marks only for provenance.

## Glass, background and motion

Use a compact solid floating pill for root navigation, with depth from one soft shadow and a contrasting selection lens. Keep glass for the reader, sheets and profile/Settings surfaces where it adds depth. Bubble tint and blur may differ by sender. A button on glass should read as its own curved lens. An earlier visual test used an isolated background layer with a dark tint to protect reading contrast. Light or grain belongs to the **background layer only**, never on a glass surface or over message text. A thick curved bevel, smooth studio light and subtle spectral edge refraction can suggest the owner's seven-wavelength idea without rainbow clutter. Avoid hard outlines and repeated overlapping blur.

The retired experimental HTML preview used a CDN-hosted WebGL effect with a plain fallback. The earlier geometric pattern is optional. Keep the translucent bubbles readable against every animation frame. Glass must have a solid, readable fallback when blur/transparency is unsupported or reduced; check composited contrast in light/dark, focus/pressed/disabled states, screen-reader labels and high contrast. The web archive must process chats locally. Any background effect must ship with the app assets. Select or implement an offline-bundled effect later, after testing license, privacy, reduced motion and GPU/battery cost on a modest device.

The owner wants expressive motion at the highest quality we can deliver. Use purposeful transitions for navigation, sheets, selection, import progression and lens feedback, with coherent easing, interruption and gesture continuity. Preserve scroll positions; never animate records into a false order. Respect reduced motion and battery/performance limits. The visual ambition is a design target, subject to real-device testing.

## Screen contracts

1. **Chats:** avatar, local name, source-app icon and thin divider. No last-message preview, timestamp or unread badge. The larger left-aligned title anchors the page above a compact search pill. The import action is an unframed plus. Empty/no-result states offer Import or a useful next action.
2. **Calls:** simple chronology, most recent known call first; no sorting control. Unknown-time calls are labeled in a separate section, with no invented timestamp. Only imported call evidence is shown.
3. **Import:** full-screen steps, progress bar and “Step n of n”, validation/review/identity/merge choices, valid-file continuation and localized errors. A brief success confirmation opens the chat. Confirmation of deleting an import is a standard dialog that states the affected content; the destructive action is separate.
4. **Reader:** You on right, others on left, small pointed tails. Quiet small-pill date separators; a distinct compact call card; outlined missing-media placeholder with icon. Footer shows a small **Read-only archive** note and search-and-jump control, never a send composer.
5. **Group messages and replies:** follow the supplied WhatsApp screenshot. A colored local sender label appears at the start of each incoming sender cluster and when the sender changes. A quoted reply sits inside the bubble with a colored attribution stripe, local quoted name and excerpt. Original source aliases remain in provenance; local names are displayed. Color assignment must be stable and contrast-tested without relying on color alone.
6. **Details and Settings:** visual profile header, grouped detail rows and a simple imported-files list. Settings uses visual cards, light/dark theme, help and support. AI/sign-in placeholders use an illustration and short explanation of future availability, without usable forms. App icon design is deferred.
7. **Locked Chats:** pending in Edge until the encrypted storage design is implemented and verified. The planned Settings row opens authentication and then the protected list. Android already uses this placement. Wrong-password and reset states clearly describe irreversible in-app loss before confirmation.

## UX principles applied

Familiar chat placement supports recognition and Jakob's law. Progressive disclosure and Hick's law keep import choices relevant to the current step. Fitts' law informs reachable controls. Proximity, similarity, common region and connected progress group related decisions. Clear hierarchy gives message text priority over metadata; electric green highlights the main action. Feedback, error recovery and a truthful import summary close the flow. Search, Back and scroll retention reduce recall. Warnings appear near affected items rather than as ad-like banners. These are heuristics, not evidence for the specific numerical claims in inspiration examples.

## Review still needed

Review the proposed translucent bubbles, warm light theme, rounded scale, glass intensity and medium outline icons in Edge at narrow and wide widths. Evaluate an offline browser implementation. Compare animated, reduced-motion and solid-fallback states. Test large device text, TalkBack, low-end performance and actual composited contrast.
