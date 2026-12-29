# complaints (admin web)

Route `/complaints`. Open complaints with the nearest deadline first (late ones marked), or the closed ones.

- **Take in review** tells the user that someone is looking at it.
- **Answer and close** asks for Resolved or Not upheld and an answer the user reads. A closed complaint stays closed.
- Data: `AdminComplaintRepository` (`admin_list_complaints`, `admin_update_complaint`). Every change is audited
  (`update_complaint`). The deadline of new complaints is the setting `complaint_response_days`.
- The `ops-check` alert `complaints_open` warns about open complaints and fails when one is past its deadline.
