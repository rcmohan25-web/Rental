# Accessibility review

29 December 2026, for the app and the admin panel as they are on `main` after build 8 of Phase 2. Measured against WCAG 2.1 AA.
Touch targets follow Android's 48 by 48, which is stricter than AA asks.

**Result: no open serious point.** The review was done with automatic checks, by reading the code and by looking at the main
screens in Chromium. Nobody has used the app with TalkBack on a phone for this review. That is line 55 of the
[release test](../operations/release-test-matrix.md) and must happen before a release.

## What was checked
| Subject | How | Where |
| --- | --- | --- |
| Contrast of text (4.5 to 1, large text 3 to 1) and icons (3 to 1) | The colour of the letters against the drawn background | Every screen of the app in both marketplace modes, every page of the panel |
| Touch targets of 48 by 48, and a name for each | Flutter's guidelines | The same |
| Text twice as large | Nothing overflows on a phone 360 wide | Every screen of the app in both modes |
| Zoom to 200% and 400% | Nothing overflows at 720 and 360 wide | Every page of the panel |
| Names, headings, announcements, colour alone, time limits | Reading the shared widgets and the forms | Both apps |

The checks take the screens from the router, with a booking in each status. They are part of the test suites
(`accessibility_test.dart`), so a later screen with one of these faults fails CI.

## Found and fixed
| Point | Severity | Now |
| --- | --- | --- |
| White labels on the brand pink: 3.3 to 1 | Serious | Buttons, badges and the selected tab use `#D61F69`: 4.9 to 1 |
| Status text in green and orange: 3.5 to 3.9 to 1 | Serious | Darker green and orange |
| Edges of input fields: 1.3 to 1 | Serious | 3.5 to 1 |
| The delivery pin needed a precise tap on a map | Serious | A button for each area sets it as well |
| Photos and switches without a name in the panel | Serious | Each says what it opens or switches |
| Text cut off at double size: ratings, Requests, listing form, bottom bar | Serious | It wraps; the bar grows and limits its own text to 1.3 times |
| Errors appeared silently and stayed 4 seconds | Moderate | Announced, with an icon, for 8 seconds; form errors stay |
| Icon-only buttons on the Listings tab | Moderate | Buttons with words |
| A password had to be typed twice without seeing it | Moderate | Typed once, with a button to show it; password managers can fill it in |

## Still open, not serious
| Point | Why it is acceptable now |
| --- | --- |
| In the panel a screen reader first has to press "Enable accessibility", a hidden button that Flutter puts on every web page | The staff is small and known. If somebody needs it, it can be switched on for everyone |
| An auto-accepted booking must be paid within 30 minutes | It protects the Owner's dates, and the app says so. A new request can be sent |
| Uploaded photos have no description of their own | The title and condition of the item stand beside them |
| English only | [Limitations](../limitations.md) |
