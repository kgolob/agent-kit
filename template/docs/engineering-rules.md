# Engineering reference

Apply the sections relevant to the change.

## Errors and logging

Expected failures are values in core logic; exceptions for programmer errors. Never swallow an error. One top-level handler per entry point shows a friendly message. Logging through one module, never raw console/print calls; never log secrets or personal data. Unreadable stored data is kept aside, not deleted, and the user is told.

## Text and translation

_Delete if the project has no user-facing text._ All user-facing text in locale files from the first screen on, never as literals; numbers, money and dates through the platform's formatting; a test that every used key exists and none is unused.

## Performance budgets

_To be set with the stack:_ download size limits (checked in CI) and runtime targets (measured by the verifier). Raising a budget is {{OWNER}}'s call.

## Dependencies

Lockfile committed, CI installs exactly from it; ask before adding a dependency; automated grouped update pull requests monthly; the audit in CI fails on high-severity findings.

## Test quality

Mutation testing on pure logic at the end of every milestone and after larger rule changes; below the threshold (default 80 %) every surviving mutant is killed with a better test or explained.

## UI rules

_Delete this section if the project has no UI._ UI and UX have high priority — a feature is not done while it looks or feels off. Target sizes: 360 × 740 and 390 × 844 phones, 768 × 1024 tablet, 1366 × 768 desktop, light and dark. Main action reachable without scrolling on the smallest. Targets ≥ 44 px; colour never the only signal; respect reduced motion. Every new screen or state goes into the UI check's screen list in the same change. The UI check runs once per finished feature, not inside the gate.

