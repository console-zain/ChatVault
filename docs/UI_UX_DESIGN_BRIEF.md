# ChatVault — UI/UX Design Brief

**Status:** Owner's design-form choices recorded 2 December 2026. An earlier fictional browser prototype explored the owner-provided AIDesigner Liquid Metal effect behind translucent glass bubbles. The prototype files were removed on 3 December 2026. Exact colors, radius, transparency and motion still need rendered Edge review at narrow and wide widths.

## Direction and structure

ChatVault should feel **safe, elegant and futuristic**: a familiar messaging layout combined with a private archive. Avoid purple-blue gradients and generic template styling. The owner likes current Telegram glass visuals and expressive animation, but messages remain a read-only record.

On narrow browser windows and Android, Chats opens first. A floating, text-only Calls / Chats / Settings pill sits above scrolling content and above the system bottom inset. Rows remain visible through the frosted surface while scrolling. The active destination has a tinted inner pill. Keep 48 logical units of touch height, with compact vertical space around the label and enough end padding to scroll the last item above the bar. Wide layouts keep the existing rail and split reader. Edge is the primary visual verification surface.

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

Use one clipped backdrop blur on the floating root navigation, with a translucent theme tint, a soft lower shadow, and a quiet rim. Use a solid surface in high contrast. Keep labels and focus states readable over real rows. Reuse existing reader, sheet, profile, and Settings styling.

The retired experimental HTML preview used a CDN-hosted WebGL effect with a plain fallback. The earlier geometric pattern is optional. Keep the translucent bubbles readable against every animation frame. Glass must have a solid, readable fallback when blur/transparency is unsupported or reduced; check composited contrast in light/dark, focus/pressed/disabled states, screen-reader labels and high contrast. The web archive must process chats locally. Any background effect must ship with the app assets. Select or implement an offline-bundled effect later, after testing license, privacy, reduced motion and GPU/battery cost on a modest device.

The owner wants expressive motion at the highest quality we can deliver. Use purposeful transitions for navigation, sheets, selection, import progression and lens feedback, with coherent easing, interruption and gesture continuity. Preserve scroll positions; never animate records into a false order. Respect reduced motion and battery/performance limits. The visual ambition is a design target, subject to real-device testing.

## Screen contracts

1. **Chats:** an empty library shows a chat-bubble illustration and one primary **Import a WhatsApp export** action for files or folders. Show chat search and the toolbar import shortcut after chats are available. Each chat row shows an avatar, local name, source mark, and thin divider. Show lock and pin indicators beside the source mark when applicable. Keep row actions available by long press, right-click, and the standard keyboard context-menu gesture. Give lock and pin accessible labels. The row has no visible overflow button.
2. **Calls:** provide a chat-name field, a **Filter** dialog with separate calendars for the inclusive start and end dates, and a clear action. Show both selected dates in full, with each date on its own row in the dialog, and a compact sort control. Filters can be combined, and either sort applies to the results. Label unknown dates and keep calls from locked conversations out of this tab.
3. **Import:** use full-screen steps, a progress bar, and “Step n of n” based on the path taken. Show **Files** and **Folder** as side-by-side selectable tiles with outline icons and selection indicators. Select Files by default and place the full-width picker button below both tiles. Keep **Same chat** and **Different chats** above the independently scrolling conversation cards when the viewport has room. The cards expand to show filenames, dates and message previews. In Different chats mode, select one conversation directly on its card. Keep the destination and primary action below the list. Let the full screen scroll in short viewports or at large text sizes. Show the destination before participant mapping. Place **Who is You?** in its own panel and give **Private contact** or **Group members** a separate heading and panel. Keep message matching below those identity choices. Keep names and emoji legible and show which labels are already assigned. On final review, show the destination first, then separate counts for exports, messages and attachments. Expand skipped files or unavailable attachment details in place. Keep Save below the independently scrolling review. Show validation near the affected item. Open the chat after a brief success confirmation. For import deletion, keep the confirmation dialog and seven-second Undo window.
4. **Reader:** You on right, others on left, small pointed tails. Quiet date separators and a compact floating date at the top of the scroll area; a distinct compact call card; an italic Forwarded label with an arrow; attachment cards with type icons, filenames when present and a short availability status. Keep captions below attachment cards and center senderless notices in a compact neutral pill. Footer shows a small **Read-only archive** note and a calendar for Jump to date next to the search control.
5. **Group messages and replies:** follow the supplied WhatsApp screenshot. A colored local sender label appears at the start of each incoming sender cluster and when the sender changes. A quoted reply sits inside the bubble with a colored attribution stripe, local quoted name and excerpt. Original source aliases remain in provenance; local names are displayed. Color assignment must be stable and contrast-tested without relying on color alone.
6. **Details and Settings:** keep the profile header, grouped detail rows, imported files, theme, help and support. Highlight the rectangular reader title row on hover. Show **Remove lock** in Chat details for a locked chat and prompt for its password again. The target UI has no account entry or separate Locked Chats destination. App icon design is deferred.
7. **Chat lock dialogs:** use a centered, scrollable dialog. Leave 20 logical units after the title, 8 between the chat name and recovery note, 16 before the first field, 12 between password fields, and 24 before the actions. Keep floating labels clear of adjacent fields and allow the dialog to scroll above the keyboard. Keep Cancel and Lock chat distinct.

## UX principles applied

Familiar chat placement supports recognition and Jakob's law. Progressive disclosure and Hick's law keep import choices relevant to the current step. Fitts' law informs reachable controls. Proximity, similarity, common region and connected progress group related decisions. Clear hierarchy gives message text priority over metadata; electric green highlights the main action. Feedback, error recovery and a truthful import summary close the flow. Search, Back and scroll retention reduce recall. Warnings appear near affected items rather than as ad-like banners. These are heuristics, not evidence for the specific numerical claims in inspiration examples.

## Review still needed

Before web v1, review the rendered reader, import and backup flows in Edge at narrow and wide widths. Test keyboard and visible focus, screen-reader labels, text scaling, composited contrast in both themes, reduced motion and solid fallbacks. Use a representative large synthetic archive to check reader scrolling and search. Android assistive-technology checks belong to the Android verification path.
