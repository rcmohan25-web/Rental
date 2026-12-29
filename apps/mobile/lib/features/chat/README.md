# chat

Booking chat, open from the request on and read-only once a request is declined, expired or cancelled.

- `ChatScreen` (`/chat/:id`) watches `booking_messages` (Supabase Realtime; RLS lets only the two parties and admins read)
  and re-reads `list_booking_messages`. Each send has a client id, so a retry sends once.
- Until the payment is verified the server replaces phone numbers, e-mail addresses and links; the screen says so.
- Long-press a message from the other person to report it; admins decide in Moderation.
- `presentation/widgets/` (`MessageBubbles`, `MessageComposer`, `reportMessage`) is shared with the feature `messages`.
- `ChatButton` shows the unread count on the booking detail, the inbox and the handover cards; one push per unread
  conversation (`chat_message`).
