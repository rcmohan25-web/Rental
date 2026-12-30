# Documentation

## Product
| Document | Answers |
| --- | --- |
| [roadmap.md](roadmap.md) | What we build next, and why in that order |
| [requirements.md](requirements.md) | What the product must do, and what of it is built |
| [launch-checklist.md](launch-checklist.md) | What must be true before real customers use Rental |
| [business-rules.md](business-rules.md) | Prices, deposits, late fees, who may do what |
| [honesty-rules.md](honesty-rules.md) | What the product may and may not claim |
| [limitations.md](limitations.md) | What is automatic, what a person does, what is missing |
| [legal/peer-to-peer-terms-draft.md](legal/peer-to-peer-terms-draft.md) | Draft Peer-to-Peer terms with questions for the lawyer. Not approved |
| [legal/privacy-policy-draft.md](legal/privacy-policy-draft.md) | Draft privacy policy with questions for the lawyer. Not approved |
| [user-guide.md](user-guide.md) | How Renters and Owners use it |
| [admin-guide.md](admin-guide.md) | How Sapati staff use the panel; switching the marketplace mode |
| [brand/README.md](brand/README.md) | Colours, icons, images |

## Engineering
| Document | Answers |
| --- | --- |
| [architecture.md](architecture.md) | How the parts fit together |
| [design/accessibility-review.md](design/accessibility-review.md) | What was checked for people who see, hear or tap less well, and what is left |
| [adr/](adr/README.md) | Why the important choices were made |
| [api-contract.md](api-contract.md) | Every function, table and error code. The only contract |
| [data-model.md](data-model.md), [state-machine.md](state-machine.md) | Tables; booking statuses and who may change them |
| [security.md](security.md) | Who can read and write what, and how it is tested |
| [development/setup.md](development/setup.md) | Set up a machine |
| [development/testing.md](development/testing.md) | Run the tests; what each suite covers |
| [../CONTRIBUTING.md](../CONTRIBUTING.md) | How to make a change |

## Operations
| Document | Answers |
| --- | --- |
| [environments.md](environments.md) | Development, demo and production; every secret and where it lives |
| [operations/production-setup.md](operations/production-setup.md) | From nothing to the project for real customers |
| [operations/load-test.md](operations/load-test.md) | How many people Rental can serve at once, the speed goals and the results |
| [operations/release-runbook.md](operations/release-runbook.md) | Set up a project, release, roll back |
| [operations/feature-setup.md](operations/feature-setup.md) | Switch on eSewa, delivery, chat, monitoring |
| [operations/push-and-email.md](operations/push-and-email.md) | Switch on push notifications and e-mail |
| [operations/backup-and-restore.md](operations/backup-and-restore.md) | Backups, the weekly restore test, how to restore |
| [operations/google-play.md](operations/google-play.md) | Store listing and data safety |
| [operations/release-test-matrix.md](operations/release-test-matrix.md) | The manual test pass before a release, both modes |

Every feature also has a README in `apps/*/lib/features/<feature>/`. The history is in [../CHANGELOG.md](../CHANGELOG.md).
