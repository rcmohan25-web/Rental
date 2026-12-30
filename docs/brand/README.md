# Brand

## Identity and colours
- App name **Rental** (launcher label, splash, admin title **Rental Admin**), owned and operated by **Sapati**
  (sapati.com). Android package id `com.sapati.rental`. Support e-mail on sapati.com (for example support@sapati.com).

| Token | Value |
| --- | --- |
| Primary (navy) | `#0F1B3D`, white text on it |
| Buttons, badges, selected tab (strong pink) | `#D61F69`, white label |
| Brand pink (logo and decoration only) | `#FF3D8B` |
| Edge of an input | `#7D8598` |
| Success and warning text | `#16724A`, `#8F5600` |
| Background | `#F7F8FC` |
| Surface | `#FFFFFF` |
| Navy gradient (brand surfaces) | `#1B2B5E` to `#0F1B3D`; muted text on navy `#AEB8DA` |
| Illustrations (onboarding) | `#E8ECFA`, `#C9D2F0`, `#FFD6E7`, success green `#1FA971` |

White on the brand pink is only 3.3:1, below the 4.5:1 of WCAG AA, so it never carries text. Until 29 Dec 2026 buttons used
it; now they use the strong pink (4.9:1). Status chips are colour + icon + text. Light theme
first. All values live in `packages/rental_core/lib/theme/`. The R mark is one geometry everywhere (512 box, 56 px
round strokes, white or navy stem and bowl, hot pink leg); in Flutter it is `RentalMark` (`rental_core`). Files marked
PREVIEW ONLY are design references and are never shipped.

## UI refresh
Approved on 5 Dec 2026. Same navy and
pink. Font **Plus Jakarta Sans** (SIL Open Font License, bundled in `packages/rental_core/fonts/` with `OFL.txt`).
Tokens in `AppTheme`: `radius` 14, `cardRadius` 20, `headerGradient` (navy to `navyLight`), `softShadow`. Shared widgets
in `packages/rental_core/lib/widgets/layout_widgets.dart`: `GradientHeader`, `SoftCard`, `SectionTitle`,
`FloatingNavBar`, `BottomFormPanel`. The admin login no longer uses the hero photo (the file stays in assets).

## Brand pack
Originals from Sapati's brand pack are in `source/` (SVG where the designer supplied one, PNG otherwise). The apps use
copies sized for their job; regenerate them with `tools/brand/make_icons.py` after replacing a source file.

![Splash motion](splash_motion.gif)

## Where each file is used

| Source file | Used as | Where |
| --- | --- | --- |
| `ic_launcher_512.png` | Android launcher icon (rounded square, mdpi to xxxhdpi), round icon, admin web icons 192/512, maskable icons, favicon | `apps/mobile/android/app/src/main/res/mipmap-*/ic_launcher*.png`, `apps/admin_web/web/icons/`, `apps/admin_web/web/favicon.png` |
| `rental_mark_on_light.svg` | The R geometry: drawn in code by `RentalMark` (animated splash); white version for the adaptive icon foreground, the Android 12+ splash icon and the native launch screen | `packages/rental_core/lib/widgets/rental_mark.dart`, `mipmap-*/ic_launcher_foreground.png`, `ic_launcher_monochrome.png` (themed icons), `drawable-nodpi/splash_mark.png`, `splash_icon_v31.png`, `apps/mobile/assets/brand/rental_mark_on_dark.png` |
| `splash_screen_1440x3120_preview.png` | Design reference for the splash (navy radial light, R in a soft halo, "Rental", "from Sapati" at the bottom). Not shipped: the splash is drawn and animated in code | `apps/mobile/lib/features/auth/presentation/splash_screen.dart`; video `splash_motion.mp4` |
| `landing_background_navy_1080x1920.png` | Welcome screen background | `apps/mobile/assets/brand/landing_background.png`, `welcome_screen.dart` |
| `landing_screen_mockup_PREVIEW_ONLY_1080x1920.png` | Design reference for the welcome screen (built in Flutter, not shipped) | `welcome_screen.dart` |
| `onboarding_1_find`, `onboarding_2_book_and_pay`, `onboarding_3_safe_handover` | "How Rental works" pages (PNG rendered from the SVGs at 1200 px, shipped at 900 px) | `apps/mobile/assets/brand/onboarding_*.png`, `onboarding_screen.dart` |
| `auth_header_banner_1080x520.png` | Header of Log in and Create account | `apps/mobile/assets/brand/auth_header_banner.png`, `shared/auth_header.dart` |
| `rental_logo_horizontal_no_tagline_on_light` | Top of the admin side navigation (with "Admin") | `apps/admin_web/assets/brand/rental_logo_horizontal.png` |
| `admin_sidebar_mark_collapsed.png` | Admin app bar and the login card | `apps/admin_web/assets/brand/admin_sidebar_mark.png` |
| `admin_login_hero_1280x900` | Left half of the admin login page on wide screens | `apps/admin_web/assets/brand/admin_login_hero.png` |
| `og_image_1200x630.png` | Link preview of the admin panel (`og:image`) | `apps/admin_web/web/og_image.png` |
| `readme_banner_1600x400.png` | Top of the repository README | `docs/assets/readme_banner.png` |
| `social_profile_logo_1024` | Profile picture for Sapati's GitHub organisation, social pages and the Play listing later (not in the apps) | here only |
| `rental_logo_stacked_on_light.svg` | Report title page and slides (not in the apps). Kept as SVG only in the brand pack | brand pack |

## Motion

- **Mobile splash** (`splash_screen.dart`, 1.7 s): halo opens, the R draws itself on (stem, bowl, pink leg), "Rental"
  rises in, "from Sapati" fades in. Reduced-motion phones see the finished frame. The native Android launch screen
  (navy + white R, also the Android 12+ system splash) is the first frame of this motion, so there is no jump.
- **Video:** `splash_motion.mp4` (1080 x 1920, 30 fps, 2.6 s) and `splash_motion.gif` for the README, slides and the
  demo recording. Rendered from the same geometry and timing by `tools/brand/render_splash_video.py`.
- **Admin web:** a brand loading screen (pulsing R, navy) in `web/index.html` until Flutter draws its first frame.
- **Welcome:** the sheet slides up once; onboarding pages animate their dots. No looping animation anywhere (battery,
  tests and accessibility).
