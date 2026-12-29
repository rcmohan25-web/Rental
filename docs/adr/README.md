# Architecture decision records

Why the important choices were made. One file per decision. A decision is changed by a new record that replaces the old one.
"Owner" lends and "Renter" takes in all of them ([ADR-007](ADR-007-owner-and-renter-names.md)).

| Record | Decision | Status |
| --- | --- | --- |
| [001](ADR-001-marketplace-operating-modes.md) | Two operating modes in one application | Accepted |
| [002](ADR-002-global-mode-configuration.md) | The mode lives in its own one-row table with a version | Accepted |
| [003](ADR-003-transaction-mode-snapshot.md) | Every booking and conversation stores its mode | Accepted |
| [004](ADR-004-supabase-environment-strategy.md) | Neither existing project becomes production | Accepted |
| [005](ADR-005-scalability-strategy.md) | Measure, then indexes and locks, before bigger machines | Accepted |
| [006](ADR-006-peer-to-peer-communication.md) | Peer-to-Peer reuses the existing chat | Accepted |
| [007](ADR-007-owner-and-renter-names.md) | Owner and Renter everywhere people read; old wire names stay | Accepted |

Approver of all records: Mohan Rokaya. Records 001 to 007 were accepted on 29 Dec 2026.
A new record starts as "Proposed" and becomes "Accepted" with the date of the approval.
