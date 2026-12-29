# complaints

A complaint to Sapati with a number, a status and a deadline. Different from a report (`shared/report_dialog.dart`): a
report points at a listing or a person, a complaint always gets an answer.

Layout
- `routes.dart`: `/complaints` (My complaints) and `/complaints/new`, optional `?booking=<id>`.
- `application/complaint_providers.dart`: `complaintRepositoryProvider`, `myComplaintsProvider`.
- `presentation/complaint_form_screen.dart`: category and text; then the number and the date of the answer.
- `presentation/complaints_screen.dart`: every own complaint with status, deadline or answer. A late answer is shown as late.

Opened from Help and contact, from a booking, and from the complaint notifications. Suspended users can use it too.
The server decides everything (`supabase/migrations/20270107010000_complaints.sql`): the deadline comes from the setting
`complaint_response_days`, at most five complaints can be open, and sending the same text twice makes one complaint.
