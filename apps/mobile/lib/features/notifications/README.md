# notifications

Notification centre (`/notifications`): booking updates, reminders, ratings and report results, newest first. Tapping one
marks it read and opens its screen (Renter booking, payment, Owner inbox or handovers, earnings, rating, conversation). **Mark all read**
in the app bar. The bell with the live unread count (`shared/notification_bell.dart`) sits on every tab screen.

- The screen is never a dead end: as the first screen of the app its arrow and the phone's back button lead to Explore
  (`shared/back_to_explore.dart`, tests in `notifications_back_test.dart`).
- 50 at a time, **Show more** for older ones (`shared/paged.dart`).
- Data: `NotificationRepository` (`list_my_notifications`, `mark_notifications_read`, `count_unread_notifications`, Realtime
  on `notifications` for the bell). Fake: one notification per booking of the fake Renter plus a welcome note.
- Text: `application/notification_text.dart` turns each event code into a title, a sentence and a route; an unknown event
  shows "Update". Add new events there.
- Phone push and e-mail. Every notification can also reach the phone (Firebase Cloud Messaging, sent by the
  `deliver-notifications` Edge Function); request accepted, payment verified and booking completed also send an
  e-mail. `presentation/notification_settings_screen.dart` (route `/notifications/settings`, from Profile) turns push,
  e-mail or single events off; the bell is never filtered. Tapping a push opens the same screen as the bell
  (`shared/push/push_controller.dart`). The push texts mirror `notification_text.dart` in the Edge Function: change
  both together.
