# Branding

- App name **Rental** (launcher label, splash, store listing, admin panel title **Rental Admin**).
- Owned and operated by the company **Sapati** (sapati.com). Android package id `com.sapati.rental`.
- Support and notification emails use a sapati.com address (for example support@sapati.com).

| Token | Value |
| --- | --- |
| Primary (navy) | `#0F1B3D`, white text on it |
| Button (hot pink) | `#FF3D8B`, white **bold** label, 16 sp or larger |
| Background | `#F7F8FC` |
| Surface | `#FFFFFF` |

White on pink is only about 3.3:1, so never use small text on pink. Status chips are always colour + icon + text.
Light theme first. All values live in `packages/rental_core/lib/theme/`.

## Brand pack (Build 0.8)
The designer's files are in `docs/brand/source/`; `docs/brand/README.md` lists where each one is used (launcher and
adaptive icons, native and animated splash, welcome and onboarding, auth header, admin logo, login hero, favicon, link
preview, README banner) and the splash motion (`docs/brand/splash_motion.mp4`).

- The R mark is one geometry everywhere: 512 box, 56 px round strokes, white (or navy on light) stem and bowl, hot pink
  leg. In Flutter it is `RentalMark` (`rental_core`), so it can be animated and stays sharp.
- Navy gradient for brand surfaces: `#1B2B5E` to `#0F1B3D`. Muted text on navy: `#AEB8DA`.
- Light illustration palette (onboarding): `#E8ECFA`, `#C9D2F0`, `#FFD6E7`, success green `#1FA971`.
- Previews marked PREVIEW ONLY are design references and are never shipped.
