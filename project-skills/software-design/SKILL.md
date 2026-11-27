---
name: software-design
description: Software design rules for structure and size — repository and folder layout (by feature, layered, dependency direction, no dumping grounds), small files and modules with one responsibility (no god classes, god modules or god components), coupling and cohesion, SOLID in practice, and when to use which design pattern (and when not to). Use when planning where new code goes, proposing a project's layout, splitting a file or module that has grown, choosing a pattern, and reviewing a diff for structure.
---

# Software design

Language-neutral rules for how code is organised. The project's `AGENTS.md` wins where it differs (its **Structure** section names the actual folders and limits). Use with the `clean-code` skill, which covers names, functions and comments.

**Read only what you need.** The checklist covers placing code and keeping units small. Open one section by its heading when choosing a pattern, proposing a layout or reviewing structure, and `references/` only for a concrete question. Read this file once per run.

## Checklist

- Code goes by feature, layered inside; dependencies point inward (UI and I/O depend on logic, never the reverse); features are used through their entry point.
- No `utils`, `helpers`, `common` or `misc` — shared code lives in a module named for its purpose.
- Units stay small and single-purpose (the project's Structure section has the limits); split a unit at its limit before adding to it, in its own slice.
- No god classes, modules or components; no singletons or global mutable state.
- A design pattern only for a problem the code has now, named in the code.

## The goal

A reader finds code where they expect it, understands one file without opening ten others, and changes one thing in one place. Every rule below serves that.

## Structure: where code goes

- **By feature first, by layer inside.** Top-level folders name what the program does (`board/`, `shop/`, `achievements/`, `lessons/`), not what kind of file it is (`components/`, `utils/`, `services/` holding everything). Inside a feature, separate the layers: pure logic, UI, storage/I/O.
- **Dependencies point inward.** UI and I/O depend on pure logic, never the other way. Features depend on shared core code, not on each other's internals; when two features need the same thing, it moves to a shared module with a name that says what it is.
- **A public surface per folder.** Other code imports a feature through its entry point (`index.ts`, `__init__.py`, a package's exports), not its private files.
- **No dumping grounds.** No `utils`, `helpers`, `common`, `misc`, `stuff` that collect unrelated code. A helper lives next to its only user; a shared helper gets a module named for its purpose (`dates`, `rng`, `money`).
- **Tests mirror the code** — next to it or in a parallel tree, as the project decides, consistently.
- **Shallow and predictable.** Two or three levels of folders are usually enough; a folder with one file, or with forty, is a sign the split is wrong.
- **Enforce what matters.** When a layer rule has been broken once, make it mechanical: an import-rule linter or an architecture test (e.g. dependency-cruiser or eslint `no-restricted-imports` for TypeScript, import-linter for Python).

Details and example layouts per kind of project: `references/structure.md`.

## Size: small, focused units

Soft limits — crossing one is a signal to split, not a crime; the project's `AGENTS.md` may set its own:

| Unit | Signal to split |
|---|---|
| Function | > ~30 lines, more than one level of abstraction, > 3 parameters |
| File / module | > ~300 lines, or a description that needs "and" |
| Class / component | > ~7 public methods or props, or state that splits into groups used by different methods |
| Folder | > ~15 files, or files that don't share a purpose |

**God classes, god modules, god components** — one unit that knows and does everything (`GameManager`, `AppService`, `utils.ts`, a 900-line `App.tsx`) — are never acceptable. Signs: it is imported from everywhere, every feature changes it, its tests need huge setup, its name is vague (`Manager`, `Handler`, `Controller`, `Processor`, `Helper` with no object).

**How to split:** find the responsibilities (list what the unit does; each "and" is a seam), find the groups of state each one uses, extract one responsibility at a time with its tests while green, and leave a thin coordinator if one is still needed. Never split by line count alone — a split must give each part a name and a reason to change.

**Before adding to a unit that is already at a limit, split it first** (a separate commit), then add.

## Principles in practice

- **Single responsibility:** one reason to change per module. Test: who would ask for a change here? More than one kind of request → split.
- **Open/closed:** new cases arrive as new code (a new entry in a table, a new strategy), not as edits to a central switch.
- **Liskov:** a subtype works everywhere its parent does; if it has to throw "not supported", the hierarchy is wrong.
- **Interface segregation:** small interfaces shaped for their callers; no caller depends on methods it doesn't use.
- **Dependency inversion:** core logic depends on abstractions it owns (a `Clock`, a `Storage`, an `Rng`); the outside world implements them. Wire them in one composition root.
- **High cohesion, low coupling:** things that change together live together; things that don't, don't. Prefer passing data over sharing mutable state.
- **Composition over inheritance:** inherit only for true "is-a" with shared behaviour; otherwise compose.
- **YAGNI and the rule of three:** build the abstraction when the third case arrives, not for an imagined one.

## Design patterns

A pattern is a name for a solution to a problem you **already have**. Use one when its problem is present in the code now, name it in the code (`ShopPricingStrategy`) so readers recognise it, and prefer the simplest form your language allows (a function or a lookup table often is the pattern). Never add a pattern for a future that may not come.

Quick guide — the problem → the pattern (details, signs of misuse and language-light forms in `references/patterns.md`):

| Problem | Pattern |
|---|---|
| Behaviour varies by type or setting; a switch repeated in places | Strategy (or a lookup table of functions) |
| Something has modes with different allowed actions (idle/dragging/animating; draft/paid) | State machine |
| Actions must be undone, replayed, logged, sent over the network or tested as data | Command (actions as data, reducer) |
| Others must react to events without the source knowing them | Observer / event emitter / pub-sub |
| Creation is complex or depends on data/config | Factory, builder |
| A third-party or legacy API doesn't fit your needs | Adapter (at the boundary) |
| A subsystem is complicated to use | Facade |
| Storage details leak into logic | Repository |
| Behaviour added around a call (caching, logging, retry) | Decorator / middleware |
| Step-by-step processing of data | Pipeline |
| Many game entities with combinable behaviour | Entity–component–system |
| UI state and rendering tangled | Unidirectional data flow (state → view → actions → reducer) |
| Fallible operations | Result/Either type instead of exceptions or nulls in core logic |
| "Nothing" special-cased everywhere | Null object / special case |

**Anti-patterns to reject:** singletons and global mutable state (pass dependencies in), service locators, god objects, deep inheritance trees, anemic wrappers that only forward calls, "manager" classes with no clear responsibility, premature generic frameworks, event spaghetti (events where a direct call is clearer).
