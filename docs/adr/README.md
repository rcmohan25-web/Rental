# Architecture decision records

Why the important choices were made. One file per decision. A decision is changed by a new record that replaces the old one.
"Owner" lends and "Renter" takes in all of them ([ADR-007](ADR-007-owner-and-renter-names.md)).

| Record | Decision | Status |
| --- | --- | --- |
| [001](ADR-001-marketplace-operating-modes.md) | Two operating modes in one application | Proposed |
| [002](ADR-002-global-mode-configuration.md) | The mode lives in its own one-row table with a version | Proposed |
| [003](ADR-003-transaction-mode-snapshot.md) | Every booking and conversation stores its mode | Proposed |
| [004](ADR-004-supabase-environment-strategy.md) | Neither existing project becomes production | Proposed |
| [005](ADR-005-scalability-strategy.md) | Measure, then indexes and locks, before bigger machines | Proposed |
| [006](ADR-006-peer-to-peer-communication.md) | Peer-to-Peer reuses the existing chat | Proposed |
| [007](ADR-007-owner-and-renter-names.md) | Owner and Renter everywhere people read; old wire names stay | Proposed |

Approver of all records: Mohan Rokaya. "Proposed" becomes "Accepted" with the date of the approval.
