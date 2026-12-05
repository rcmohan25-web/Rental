# Moderation (admin web, Build 1.5)

Owner: Mohan. Route `/moderation`.

- **Reviews:** every review with its rating and comment; hide one with a reason (`admin_hide_review`), show it
  again later. A hidden review leaves the listing and user averages and the reviewer gets the `review_hidden`
  notification.
- **Chat reports:** messages reported by a party (`admin_list_message_reports`). Admins see the original text when
  masking changed it (phone numbers, e-mails and links hidden before payment). Dismiss or hide the message with a
  note (`admin_resolve_message_report`); a hidden message shows as "Removed by Sapati" to both parties.

The verified legal name (the name on the checked ID) is set from **Users** (`admin_set_legal_name`).
Everything is audited (`audit_log`).
