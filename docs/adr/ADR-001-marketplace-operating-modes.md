# ADR-001: Two operating modes in one application

**Status:** Accepted, 29 Dec 2026 · **Approver:** Mohan Rokaya

## Context
Rental works today as a managed service: Sapati handles payment, deposit and settlement. Phase 2 adds a second way of
working, Peer-to-Peer, where Owner and Renter arrange everything themselves.

## Decision
One app, one admin panel and one database serve both modes. Accounts, ID check, listings, search, moderation, reports,
complaints and notifications are shared. Only two things differ: what happens after "I want this item", and who handles the
money.

- **Managed Rental** keeps the `bookings` workflow without changes to its rules.
- **Peer-to-Peer** creates a conversation, never a booking. So no payment, deposit, commission, handover code or ledger
  function can act on it.

## Alternatives
- *Two apps or two databases:* every listing and fix would exist twice.
- *A booking with "Peer-to-Peer" as a type:* all payment, job and settlement functions would need an exception, and one
  forgotten exception moves money.

## Consequences
- The managed workflow and its tests stay as they are.
- Peer-to-Peer has no record that a rental took place, so it has no ratings, no availability by date and no dispute process.
  Owners pause a listing themselves.
