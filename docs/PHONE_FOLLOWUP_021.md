# Phone follow-up 0.2.1

- All rentals now includes both renter and listing-owner participation, preserving participant-only access. Completed owner records no longer disappear from All. A Past filter and explicit role labels clarify the list. Selecting All refreshes server data. Owner records do not offer the renter-only cancel action.
- Listing booking status now distinguishes available, owner, inactive, moderated and login-required states. Calendar availability is displayed separately; an owner sees “Bu senin ilanın” instead of a misleading unavailable message. Closed listings never claim to accept new bookings.
- The user-supplied logo image is used in the home title, drawer, welcome and sign-in screens.
- Favorites display listing photo/title/location/price cards with a remove action. Missing listings have a readable fallback instead of displaying database IDs.
- Conversation list now shows initial avatars, previews, time labels and unread counts, with search. The people directory opens only through the new-chat action.

Validation: 66 backend tests and 81 Flutter tests passed; static analysis is clean. Physical phone review follows installation of this test APK. All source changes remain on integration/sharespace; main is unchanged.

Firebase push configuration is a separate ongoing task. This patch does not claim that device push is configured.
