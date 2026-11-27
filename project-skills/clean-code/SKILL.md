---
name: clean-code
description: Clean-code rules after Robert C. Martin's "Clean Code" (2008), adapted to be language-neutral and pragmatic — names, functions, comments, formatting, objects vs. data, error handling, boundaries, tests, classes, and a catalogue of code smells. Use while writing or refactoring code (the refactor step of every TDD slice), when reviewing a diff for maintainability, and when the user asks to "clean up", "refactor", "make this readable" or "apply clean code".
---

# Clean code

Heuristics from Robert C. Martin's *Clean Code: A Handbook of Agile Software Craftsmanship* (Prentice Hall, 2008), summarised in our own words and adjusted where the book's Java-era advice does not carry over. They are judgement aids, not laws: **the project's `AGENTS.md` wins** wherever it says something different, and so does the surrounding code's established style.

The one test behind all of them: *can the next reader change this safely and quickly?* Clean code reads like well-written prose, does one thing at each level, and hides nothing surprising.

**Read only what you need.** The checklist below is enough for the refactor step of a slice. Open one section by its heading (`sed -n '/^## Functions/,/^## /p' SKILL.md`) when a point is unclear or when reviewing that aspect, and `references/` only for a concrete question. Read this file once per run, not once per slice.

## Checklist

- **Names** say why it exists; no noise words, no encodings; one word per concept; booleans read as questions.
- **Functions** do one thing at one level of abstraction; 0–2 arguments, no flag arguments; no hidden side effects; a command or a query, not both.
- **Comments** only for what the code cannot say (a constraint, a why, a warning) — never narration or history.
- **Duplication**: two copies may be chance; extract on the third.
- **Errors**: kept apart from the happy path, with context; no null returned or passed.
- **Boundaries**: third-party APIs wrapped at the edge, their types kept out of the core.
- **Modules**: one reason to change; dependencies on abstractions where things change (storage, time, randomness, network).
- **Tests**: one concept each, a title that states it, as clean as production code.
- **Refactor** only while green, in small steps, tests after each; never mixed with a behaviour change.

## When to apply

- **Refactor step of a TDD slice** — only while green, in small steps, tests run after each. Never mix a cleanup with a behaviour change in one step.
- **Boy-scout rule** — leave the code you touched a little cleaner than you found it. Only code the change already touches; wider cleanup is its own commit (or a follow-up line in the work plan).
- **Review** — name a smell only with its concrete cost ("`applyMerge` takes a boolean that flips its whole behaviour; callers at a.ts:12 and b.ts:40 pass literals nobody can read"). A smell without a cost is a preference; leave it out.

## Names

- Reveal intent: the name says why it exists, what it does, how it is used. `elapsedDays`, not `d`. If a name needs a comment, rename instead.
- No disinformation: don't call it `list` if it is a set; don't use names that differ in tiny ways; avoid look-alike `l`/`1`, `O`/`0`.
- Meaningful distinctions: no `a1`/`a2`, no noise words (`data`, `info`, `manager`, `object`) that add nothing.
- Pronounceable, searchable: length grows with scope — `i` in a three-line loop is fine, a module-level `i` is not. Named constants instead of magic numbers.
- No encodings: no Hungarian notation, no `m_` prefixes, no `I` prefix just for interfaces (unless the language's convention demands it).
- Classes and types are nouns (`Board`, `MergeResult`); functions are verbs (`spawnItem`, `isFull`). Booleans read as questions (`isEmpty`, `hasRoom`).
- One word per concept (don't mix `fetch`, `retrieve`, `get` for the same idea), and no puns (don't reuse `add` for both "sum" and "insert").
- Use the domain's words (from the product plan) for domain concepts, and computer-science words for technical ones.

## Functions

- Small, and **do one thing**: if you can extract a function whose name is not just a restatement of the body, it was doing more than one thing. Prefer short functions, but don't shred a clear 15-line function into five 3-line ones that the reader must chase.
- **One level of abstraction per function**; read top-down — each function followed by the ones it calls (the step-down rule).
- Switch/if-chains over a type: write them once (ideally a lookup table or polymorphism) and keep them out of every caller.
- **Few arguments**: zero to two is easy; three needs a reason; more → an object or a better split. **No flag arguments** — a boolean that selects behaviour means two functions.
- **No side effects hidden behind the name**: `checkPassword` must not also start a session. Avoid output arguments; return values instead.
- **Command–query separation**: a function either changes state or answers a question, not both.
- Prefer exceptions/result types to error codes that every caller must check; extract the body of a try block into its own function — error handling is one thing.
- **DRY**: duplicated logic is the root of many smells. Two copies may be coincidence; on the third, extract.

## Comments

- A comment is a sign that the code failed to express itself. First try to say it in code: a better name, an extracted function, a named constant. **When in doubt, no comment** — every comment is a line the reader must read and someone must keep true.
- Good comments: a non-obvious constraint or the *why* behind surprising code, a warning of consequences, a legal header if required, a `TODO` only if the project allows it, public API docs where the language's tooling uses them.
- Bad comments: narrating what the code does or what the author is doing (`// now we save`), describing the change that added it (`// added for X`, `// fixed`), restating the code, journal/changelog entries (git has them), attribution, closing-brace markers, commented-out code (delete it), noise docstrings on obvious functions, comments that have drifted from the code.

## Formatting

- Use the project's formatter and linter; never fight them by hand.
- Vertical openness between concepts, vertical density within one; related code close together; variables declared near their use; callers above callees.
- Files small enough to understand; a file reads like a newspaper — the headline (public API) at the top, details below.
- Team rules over personal taste: consistency beats any individual preference.

## Objects and data structures

- **Objects hide data and expose behaviour; data structures expose data and have no behaviour.** Don't build hybrids that do half of each.
- Choose deliberately: data structures + functions make adding new functions easy; objects + polymorphism make adding new types easy.
- **Law of Demeter**: talk to friends, not strangers — avoid `a.getB().getC().doThing()` chains reaching through objects. (Chaining over plain data or fluent builders is fine.)
- Plain data passed between layers (DTOs, records) is good; it carries no behaviour.

## Error handling

- Error handling is one thing; keep it apart from the happy path so both stay readable.
- Write the failure test first: define what the caller sees when it goes wrong.
- Give errors context: what was attempted and why it failed.
- Define error types by how the caller handles them, not by where they came from; wrap third-party errors at the boundary.
- **Don't return null, don't pass null**: return an empty collection, a special-case object, an optional/result type; reject null at the boundary.

## Boundaries (third-party code)

- Wrap third-party APIs at the edge behind an interface shaped for *your* needs; keep their types out of your core.
- Learning tests: small tests that pin down how the library behaves, so an upgrade that changes it fails loudly.
- Code that does not exist yet: define the interface you wish you had, and adapt to the real one later.

## Tests

- **Test code is as important as production code** — same care for names and duplication; it is what lets you change everything else.
- One concept per test; a title that states it; **F.I.R.S.T.** — fast, independent, repeatable, self-validating (pass/fail without reading output), timely (written first).
- Build a small testing language (builders, helpers) so tests read as specifications: arrange, act, assert.

## Classes and modules

- Small, measured in **responsibilities**: a module should have **one reason to change** (single responsibility). If its description needs "and" or "or", it probably does two things.
- **Cohesion**: most functions use most of the module's state; when a subset of state serves a subset of functions, split it out.
- **Open for extension, closed for modification**: new cases arrive as new code, not edits to a central switch.
- **Depend on abstractions** at the boundaries that change (storage, time, randomness, network) so they can be swapped and tested.
- Separate construction from use: wire dependencies in one place (the composition root), not inside the logic.

## Emergent design — in priority order

1. Runs all the tests.
2. Contains no duplication.
3. Expresses the intent of the programmer.
4. Minimises the number of classes and functions.

The fourth keeps the first three honest: don't create abstractions, interfaces or files that the code does not yet need.

## Where the book's advice does not carry over

- **Extreme function length** ("2–4 lines"): aim for one thing per function, not a line count. Extraction that forces the reader to jump through many files is worse.
- **Class-per-everything**: in functional or data-oriented code (React components, TypeScript modules, Python modules), plain functions over plain data are often the cleanest design.
- **Comments**: follow the project's comment rule in `AGENTS.md` — it is usually as strict or stricter.
- **Performance-critical paths** (render loops, hot game loops): clarity first, but measured performance wins where it matters; say why in a comment.

## More

`references/smells.md` — the smell and heuristic catalogue (comments, environment, functions, general, names, tests), each with what it looks like and the usual fix. Read it for a full cleanup or review pass.
