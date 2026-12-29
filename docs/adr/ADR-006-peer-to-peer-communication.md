# ADR-006: Peer-to-Peer reuses the existing chat

**Status:** Accepted, 29 Dec 2026 · **Approver:** Mohan Rokaya

## Context
A chat exists, with live updates, push, reports, admin moderation and rate limits. It belongs to a booking, and it masks phone
numbers and links until a payment is verified. In Peer-to-Peer there is no booking and no payment.

## Decision
- New table `conversations`: one per listing and Renter. A Renter starts it with the first message; an Owner cannot write to
  strangers.
- `booking_messages` also holds conversation messages: each message belongs to a booking **or** a conversation, never both.
  Reports, hiding, moderation and push then work for both without a copy.
- **Nothing is masked** in a Peer-to-Peer conversation, because meeting directly is the purpose. Masking in managed bookings
  stays as it is.
- The phone number is never shown automatically. People type it if they want to.
- Before the first message both see that Sapati does not handle money or deposits here, with safety advice, and accept the
  Peer-to-Peer terms.
- **Blocking** is new and works in both modes for new contact. Google Play
  [requires it](https://support.google.com/googleplay/android-developer/answer/9876937) in apps with direct messages. A block
  does not stop the chat of a running managed booking, because the item still has to come back.
- The ID and phone rules stay: both are needed before contacting anyone.
- Limits: 10 new conversations per person in 24 hours, 20 messages a minute.

## Alternatives
- *A second message table:* cleaner name, but reports, moderation, live updates and push would exist twice.
- *Show the phone number and leave messaging to WhatsApp:* no reports, no moderation, no evidence of abuse.

## Consequences
The table keeps its old name because installed apps listen to it. An old app shows only booking messages, as before.
