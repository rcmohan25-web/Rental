# reports

**Owner: Mohan** (Build 0.7)

Reports of listings and people sent from the app (`/reports`). Filter by Open, Actioned, Dismissed or All. **Decide** asks
for Actioned or Dismiss and a note (required, audited); an actioned listing report can pause the listing in the same step.
The reporter is told the report was reviewed; the reported person never sees who reported them. Suspending a person stays
in Users.

- Data: `AdminReportRepository` (`admin_list_reports`, `admin_resolve_report`). Fake: two open demo reports.
