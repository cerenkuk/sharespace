# Responsive UI audit

The Flutter layout suite exercises 53 page and modal states across these logical
viewport configurations. It uses the app theme, licensed Roboto fonts, long
Turkish names/titles/descriptions, large monetary values, and populated fixtures.
All data and camera previews are test fixtures; the suite makes no live writes.

| Configuration | Logical size | Text scale | Keyboard inset |
| --- | --- | --- | --- |
| Small phone | 320 × 740 | 1.0 | 0 |
| Phone, enlarged text | 390 × 844 | 1.4 | 0 |
| Tablet portrait | 800 × 1280 | 1.4 | 0 |
| Compact tablet | 600 × 960 | 1.4 | 0 |
| Tablet, keyboard | 800 × 1280 | 1.4 | 420 |
| Tablet landscape | 1280 × 800 | 1.4 | 0 |
| Phone landscape | 740 × 360 | 1.4 | 0 |
| Phone, largest tested text | 320 × 740 | 2.0 | 0 |
| Phone, keyboard | 390 × 844 | 1.4 | 300 |

Coverage includes welcome, login/register, password reset/change, Google linking,
home/drawer/favorites/profile/settings, categories, listing creation/edit/detail,
search/filters, map/list/marker results, approximate location picker, AI results,
reservation/calendar/list/history/incoming requests/detail, evidence, QR display,
camera permission denial and simulated preview, photo comparison/region selection,
test payment, conversations/chat, notifications/preferences, reviews/complaints
and their forms, trust, sustainability, admin totals/charts/payment records.

The tests visit lower scroll sections and modal contents, fail on Flutter layout
exceptions, and treat missed taps as failures. Phone/tablet top and bottom PNGs
can be exported for review with:

```sh
flutter test test/responsive_pages_test.dart --dart-define=LAYOUT_SCREENSHOTS=true
```

The PNGs are local review artifacts under `outputs/ui-audit`; they are not golden
baselines and should not be committed. This is simulated viewport testing, not a
claim that every physical device or OS font is identical. Native Google account
selection, real camera hardware, and physical device location permission dialogs
still require device acceptance testing.

## Fixes

- Long filter sort options fit the available width. Narrow price fields stack,
  and the city label is concise.
- Search headers and results share a scroll view; result cards size to their
  content rather than a fixed grid height.
- Listing prices and rental heading/status labels adapt to width and text scale.
- AI headings wrap; welcome/home actions and rental progress indicators fit
  enlarged text.
- Camera failure and empty states scroll in short viewports. Photo review,
  approximate location, and region selection retain usable image workspaces in
  landscape and with enlarged text.
- Admin listing actions appear below listing information. Conversation times no
  longer occupy a vertically constrained trailing column.
- Login/profile Turkish characters and primary-button font consistency corrected.

Changes are mobile only. No backend deployment or main-branch merge is required.
