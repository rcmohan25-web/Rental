# ADR-002: The mode lives in its own one-row table with a version

**Status:** Proposed, 29 Dec 2026 · **Approver:** Mohan Rokaya

## Context
The mode needs a version number, protection against two admins switching at once, and a permission of its own. The existing
`app_settings` table has none of these: any admin can write any key, and the last write wins.

## Decision
- Table `marketplace_config` with exactly one row: `active_mode`, `version`, `updated_at`, `updated_by`.
- Only `admin_set_marketplace_mode` writes it. The caller sends the version they saw; another version is refused with
  `STALE_VERSION`.
- The caller needs the permission `marketplace_mode` in the new table `admin_permissions`, besides being an admin with a
  valid second step. Like the admin role itself, the permission is given in SQL, not in the panel. Admins who exist when the
  migration runs receive it.
- History is the existing `audit_log`, action `set_marketplace_mode`. There is no second history table.
- Peer-to-Peer cannot be switched on before Peer-to-Peer terms are published (`TERMS_UNAVAILABLE`).
- Apps read the mode with `get_marketplace_config` at start, when they return to the foreground, and after
  `MODE_NOT_ACTIVE`. They use it only to choose what to show. The server checks again on every new interaction.

**Consistency during a switch.** Creating a booking or a conversation takes a shared database lock; a switch takes the same
lock exclusively. New interactions do not wait for each other, and none sees half a switch.

## Alternatives
- *A key in `app_settings`:* simpler, but without version, permission or lock.
- *A lock on the configuration row:* works, but every request would write to the same row.
- *Pushing the change to open apps:* not needed, because an old screen only leads to a clear message.

## Consequences
A new admin cannot switch the mode until someone grants it in SQL. That is on purpose.
