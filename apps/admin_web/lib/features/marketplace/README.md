# marketplace

**Marketplace Settings** (`/marketplace`): the active mode, what each mode means, running rentals, history and the switch.

Layout
- `routes.dart`: exposes `marketplaceRoutes`.
- `application/marketplace_providers.dart`: `marketplaceAdminProvider`, `appsShowPeerToPeerProvider`, the texts per mode and
  `firstPeerToPeerVersion`, the first app version with the Peer-to-Peer screens.
- `presentation/marketplace_screen.dart`: the page. `presentation/switch_mode_dialog.dart`: effect, reason, typed name.

Behaviour
- The server decides who may switch and whether the version is current (contract 5.6a). The page hides the button without the
  permission and disables it while the Peer-to-Peer terms are missing.
- Somebody else switched first: the dialog closes, says so and the page loads again.
- No connection: the dialog stays open with what was typed. If the switch had reached the server, the next try says that the
  mode was switched.
- Apps older than `firstPeerToPeerVersion` only cause a warning, because the owner may accept it on a test system.
