# notifications

**Owner: Smaran** (built by Mohan in Build 0.7; Smaran reviews as CODEOWNER)

Notification centre (`/notifications`): booking updates, reminders, ratings and report results, newest first. Tapping one
marks it read and opens its screen (Borrower booking, payment, Renter inbox or handovers, earnings, rating). **Mark all read**
in the app bar. The bell with the live unread count (`shared/notification_bell.dart`) sits on every tab screen.

- Data: `NotificationRepository` (`list_my_notifications`, `mark_notifications_read`, `count_unread_notifications`, Realtime
  on `notifications` for the bell). Fake: one notification per booking of the fake Borrower plus a welcome note.
- Text: `application/notification_text.dart` turns each event code into a title, a sentence and a route; an unknown event
  shows "Update". Add new events there.
- In-app only. Phone push notifications are future work (shown at the bottom of the list).
