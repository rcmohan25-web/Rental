# audit_log

**Owner: Smaran** (built by Mohan in Build 0.7; Smaran reviews as CODEOWNER)

Read-only audit log (`/audit-log`): every admin decision and setting change, newest first, with actor, target and the
before and after values (expand a row). Filter by action. Readable names for the actions are in `auditActionLabels`; an
unknown action shows its raw name.

- Data: `AdminAuditRepository` (`admin_list_audit_log`). Fake: demo entries.

Layout
- `routes.dart`: exposes `auditLogRoutes`, aggregated by the app router. Keep all paths of this feature here.
- `presentation/`: screens and widgets. `application/`: Riverpod providers.
