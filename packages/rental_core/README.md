# rental_core

Shared UI and helpers used by **both** apps. No Supabase dependency is allowed here.
Import everything with `import 'package:rental_core/rental_core.dart';`.

| Folder | Contents |
| --- | --- |
| `lib/theme/` | `BrandColors` and the one Material 3 theme (light first) |
| `lib/widgets/` | `PrimaryButton`, `AppTextField`, `StatusChip`, `ItemCard`, `EmptyState`, `ErrorState`, `LoadingView`, `AdminDataTable`, `RentalMark` (the brand R, animatable) |
| `lib/widgets/terms_checkbox.dart` | `TermsCheckbox`: "I have read and accept" with the honesty line; used by the Renter accept sheet and the payment screen |
| `lib/money/money.dart` | `Money`: days, fee, deposit with the minimum, commission, earning, total, late days and late fee (approved rule); basis-point conversion. Mirrors SQL, checked on `shared/fixtures/money_cases.json` |
| `lib/config/backend_keys.dart` | `checkBackendKeys`: whether a build may start (no Flutter import: the release workflow uses it too) |
| `lib/widgets/startup_blocked_app.dart` | `StartupBlockedApp`: the only screen of a build that may not start |
| `lib/formatters/`, `lib/errors/` | NPR and date formatting (Kathmandu), `AppException` |
| `lib/constants/` | `AppConstants`, `HonestyTexts`, `SettingKeys`, `PaymentChannel` (eSewa, Khalti, bank and their QR assets) |

Tests: `money_test.dart`, `terms_checkbox_test.dart`, `theme_test.dart`, `constants_and_widgets_test.dart`,
`backend_keys_test.dart`, `startup_blocked_test.dart`, `rental_mark_test.dart`, `layout_widgets_test.dart` (`cd packages/rental_core && flutter test`).

## Brand rules (`docs/brand/README.md`)
- Navy `#0F1B3D` with white text; buttons hot pink `#FF3D8B` with **white bold labels, 16 sp or larger**.
- Never small text on pink (white on pink is about 3.3:1). Status chips are colour **plus** icon plus text.
- No colour literals outside `lib/theme/`.

## Money rule
`deposit = max(round_half_up(declared value x deposit_rate), min_deposit_amount)`; every money number in a screen comes
from `Money`, never from arithmetic in a widget (`docs/business-rules.md`).

The delivery fee is part of `Money.breakdown(..., deliveryFee:)`: the Borrower pays it and the Renter keeps all of it
(`Money.maxDeliveryFee` is the limit).

## Look and layout
Plus Jakarta Sans is bundled in `fonts/` (OFL, `fonts/OFL.txt`) and set in `AppTheme`. Tokens: `AppTheme.radius`,
`cardRadius`, `headerGradient`, `softShadow`. Layout widgets in `widgets/layout_widgets.dart`: `GradientHeader`,
`SoftCard`, `SectionTitle`, `FloatingNavBar`, `BottomFormPanel`.
