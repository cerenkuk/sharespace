# Phone UI revision 0.2.0

All changes stay on `integration/sharespace`.

- Narrow edit/create forms stack field pairs, constrain long dropdown text and keep actions scrollable. Home listing cards reserve consistent space for titles and labels.
- Notification and message badges refresh on startup, resume, return from a page and every 15 seconds while the home screen remains mounted. Conversation-specific counts clear when viewed messages are marked read.
- New message notifications persist conversation/message targets in the existing event-key column. Rental notifications resolve their existing event keys into rental targets. No database schema change is needed.
- Notification navigation opens the matching chat and highlights the selected message, including a context window for messages outside the newest page. Membership checks apply to context/read endpoints.
- Legacy message notifications without target metadata fall back to the conversation list; their exact target cannot be reconstructed reliably.
- Listing detail provides favorite toggling and a direct owner conversation with an editable listing-specific draft. Nothing is sent automatically.
- Rental history opens a participant-authorized detail page with frozen amounts, status and evidence navigation. Owners can see their own listing rentals in history too.
- ShareSpace mark appears to the left of the app title; the profile destination shows the current profile photo. Drawer choices are separated cards with ripple/scale feedback.
- Listing availability shows the next free day and blocked intervals. The booking picker and submission reject past dates and ranges crossing blocked days. Server-side past-date and overlap checks remain authoritative. Day boundaries follow Europe/Istanbul.
- Listing reviews show a paginated summary and comments from renters of completed rentals for that specific listing. Owner-to-renter reviews are excluded from the listing review summary. The endpoint requires login and follows listing visibility rules.

Validation: 65 backend tests and 76 Flutter tests passed, including narrow 320/600px layouts at 1.4 text scale, counts, history navigation, favorites, message notification routing, date boundaries, review pagination and target access checks. New cloud endpoints must be validated after deployment before sharing the APK.

Additional requested features:

- Per-account local listing drafts autosave form fields. Chosen photos are copied into the app's private persistent files directory. Back navigation waits for a save; publishing clears the draft. A saved item ID allows a failed photo upload to resume on the same listing.
- Phone push preferences for messages, rental status changes and date reminders are saved server-side in a new additive `NotificationPreferences` migration. In-app records/badges remain available regardless of phone push preferences.
- Android share sheet shares a browser-readable `/ilan/{id}` page. Inactive listings are hidden. The page's app button uses a validated `sharespace://ilan/{id}` link; a signed-out user signs in before the selected listing opens.
- Reservation submission shows a fresh quote with inclusive day count, rental total and separate deposit. The server rejects an acknowledged price that has changed.

Firebase push setup and the physical two-device QR scanner test remain separate pending work. This is a debug-signed test APK, not a store release.
