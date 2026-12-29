# messages

Peer-to-Peer conversations between a Renter and the Owner of a listing. Never a booking or a payment.
Rules and error codes: `docs/api-contract.md` section 5.6b.

| Route | Screen |
| --- | --- |
| `/messages` | every conversation, newest first, 30 at a time |
| `/messages/new/:itemId` | the first message, opened by "Contact Owner" |
| `/conversation/:id` | one conversation, live, with report and block in the menu |
| `/messages/blocked` | blocked people, with Unblock |

- **Terms:** `showPeerTermsSheet` before the first message under a version. The tick is sent with the message, so closing the
  sheet records nothing.
- **Mode:** only a new conversation needs Peer-to-Peer. Open ones go on after a switch back. The first message can be refused
  with `MODE_NOT_ACTIVE`; the screen then says that nothing was sent.
- **Live:** an open conversation follows the database. The list and the unread count are read again when the bell changes; the
  server rings once per unread conversation.
- The bubbles, the text field and the report dialog come from the feature `chat`.
- `MessagesButton` (`shared/`) shows in Peer-to-Peer, and in Managed Rental only while something is unread.
