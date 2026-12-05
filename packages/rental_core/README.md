# rental_core

Shared UI and helpers used by **both** apps. No Supabase dependency is allowed here.
Import everything with `import 'package:rental_core/rental_core.dart';`.

| Folder | Owner | Contents |
| --- | --- | --- |
| `lib/theme/` | Mohan | `BrandColors` and the one Material 3 theme (light first) |
| `lib/widgets/` | Mohan | `PrimaryButton`, `AppTextField`, `StatusChip`, `ItemCard`, `EmptyState`, `ErrorState`, `LoadingView`, `AdminDataTable`, `RentalMark` (the brand R, animatable) |
| `lib/widgets/terms_checkbox.dart` | Smaran | `TermsCheckbox`: "I have read and accept" with the honesty line; used by the Renter accept sheet and the payment screen |
| `lib/money/money.dart` | Smaran | `Money`: days, fee, deposit with the minimum, commission, earning, total, late days and late fee (approved rule); basis-point conversion. Mirrors SQL, checked on `shared/fixtures/money_cases.json` |
| `lib/formatters/`, `lib/errors/` | Mohan | NPR and date formatting (Kathmandu), `AppException` |
| `lib/constants/` | Mohan | `AppConstants`, `HonestyTexts`, `SettingKeys`, `PaymentChannel` (eSewa, Khalti, bank and their QR assets) |

Tests: `money_test.dart`, `terms_checkbox_test.dart`, `theme_test.dart`, `constants_and_widgets_test.dart`,
`rental_mark_test.dart` (`cd packages/rental_core && flutter test`).

## Brand rules (`docs/brand/README.md`)
- Navy `#0F1B3D` with white text; buttons hot pink `#FF3D8B` with **white bold labels, 16 sp or larger**.
- Never small text on pink (white on pink is about 3.3:1). Status chips are colour **plus** icon plus text.
- No colour literals outside `lib/theme/`.

## Money rule
`deposit = max(round_half_up(declared value x deposit_rate), min_deposit_amount)`; every money number in a screen comes
from `Money`, never from arithmetic in a widget (`docs/business-rules.md`).

## Builds 1.3 to 1.6
`Money.breakdown(..., deliveryFee:)` and `MoneyBreakdown.deliveryFee` (the Renter keeps all of it; `borrowerPays`
includes it), `Money.maxDeliveryFee`; `SettingKeys.gatewayPayments`, `paymentHoldMinutes`, `deliveryAddressRequired`;
honesty texts for eSewa test mode, instant booking, delivery, the map pin, chat masking and badges.

## Build 1.7 (UI refresh)
Plus Jakarta Sans bundled in `fonts/` (OFL, `fonts/OFL.txt`) and set in `AppTheme` (`fontFamily`). Tokens:
`AppTheme.radius`, `cardRadius`, `headerGradient`, `softShadow`; colours `BrandColors.navyLight`, `pinkTint`, `shadow`.
Widgets in `widgets/refresh_widgets.dart`: `GradientHeader`, `SoftCard`, `SectionTitle`, `FloatingNavBar`,
`BottomFormPanel`. Test: `test/refresh_widgets_test.dart`.
