# Code smells and heuristics

After the catalogue in chapter 17 of Robert C. Martin's *Clean Code* (2008), in our own words. For each: what it looks like → the usual fix. Report one only with its concrete cost in this code.

## Comments

- **Wrong or stale information** — comment says something the code no longer does → fix or delete it.
- **Obsolete or redundant comment** — restates the code or a history git already holds → delete.
- **Poorly written comment** — rambling, vague → one precise sentence, or none.
- **Commented-out code** → delete; git keeps it.

## Environment

- **Build needs more than one step** — checkout, then one command builds.
- **Tests need more than one step** — one command (the project's gate) runs them all.

## Functions

- **Too many arguments** → introduce a parameter object, or split the function.
- **Output arguments** (mutating a parameter as the result) → return the value.
- **Flag arguments** (boolean picking behaviour) → two functions.
- **Dead function** (never called) → delete.

## General

- **Several languages in one file** (HTML in strings, SQL in code, CSS in JS beyond the stack's convention) → separate or minimise.
- **Obvious behaviour not implemented** — the function surprises its caller (e.g. `dayFromName("monday")` fails on lowercase) → implement what the name promises.
- **Wrong behaviour at the boundaries** → test the edges (empty, one, max, off-by-one) and fix.
- **Overridden safeties** — disabled warnings, skipped tests, ignored type errors → restore them; fix the cause.
- **Duplication** — copied blocks, the same switch in several places, similar algorithms → extract a function, a table, or polymorphism.
- **Code at the wrong level of abstraction** — low-level details in a high-level module or interface → move them down.
- **Base knows its derivatives** — a general module depends on its specific ones → invert the dependency.
- **Too much information** — wide interfaces, many public members → expose less.
- **Dead code** — unreachable branches, unused variables, impossible conditions → delete.
- **Vertical separation** — a variable or helper defined far from its use → move it close.
- **Inconsistency** — the same thing done two ways → pick one and apply it everywhere you touch.
- **Clutter** — unused imports, empty constructors, noise → delete.
- **Artificial coupling** — things placed together for convenience, not because they belong together (a general enum inside a specific module) → move to where it belongs.
- **Feature envy** — a function that mostly uses another module's data → move it there.
- **Selector arguments** — enum/boolean/number choosing a code path → separate functions.
- **Obscured intent** — dense expressions, abbreviations, magic numbers → explanatory variables, named constants.
- **Misplaced responsibility** — code where the reader would not look for it → put it where the name and the domain suggest.
- **Inappropriate static/free function** — behaviour that should vary by type locked in a static → make it a method or a strategy (only if variation is real).
- **Explanatory variables missing** — one long expression → name the intermediate results.
- **Function name doesn't say what it does** → rename (`addDays` vs `add`).
- **Algorithm not understood** — code that works by trial and error → understand it, then rewrite it clearly.
- **Logical dependency instead of physical** — a module silently assumes something about another (a page size, an order) → make it an explicit parameter or query.
- **If/switch chains over types** → polymorphism or a lookup table, written once.
- **Ignored conventions** → follow the project's standard.
- **Magic numbers and strings** → named constants (except self-evident ones like 0, 1, 100 %).
- **Imprecision** — floats for money, ignoring concurrency, `any` where a type is known → be exact.
- **Structure over convention** — enforce design decisions with types and structure, not naming conventions alone.
- **Conditionals not encapsulated** — `if (timer.hasExpired() && !timer.isRecurrent())` → `if (shouldBeDeleted(timer))`.
- **Negative conditionals** — `if (!notFull)` → positive form.
- **Function does more than one thing** → split.
- **Hidden temporal coupling** — calls that must happen in an order nobody can see → make each step return what the next needs.
- **Arbitrary structure** — layout that follows no reason → structure that communicates the design.
- **Boundary conditions scattered** (`+1`, `-1` in many places) → compute once, name it.
- **Functions descending more than one level of abstraction** → split by level.
- **Configurable data buried deep** → constants and configuration at a high level, passed down.
- **Transitive navigation** (`a.b().c().d()`) → ask direct collaborators only (Law of Demeter).

## Names

- **Non-descriptive names** → rename for intent.
- **Names at the wrong level of abstraction** (`dial()` on a generic `Modem` interface that also covers cable) → name the concept, not the implementation.
- **Not using the standard nomenclature** (domain terms, patterns like `Factory`, `Decorator`) → use it.
- **Ambiguous names** → specific ones (`renameAndHide` rather than `rename` when it does both — better still, split).
- **Long names for long scopes, short for short** → match length to scope.
- **Encodings** (type or scope prefixes) → drop them.
- **Names that hide side effects** (`getStore()` that creates one) → name the side effect (`createOrGetStore`) or remove it.

## Tests

- **Insufficient tests** — behaviour or edge cases without a test → test everything that could break.
- **No coverage tool** → use it to find untested branches.
- **Trivial tests skipped** → they document behaviour; write them, they are cheap.
- **An ignored or skipped test** is a question about an ambiguity → resolve it, don't leave it disabled.
- **Boundary conditions untested** → test them deliberately.
- **Bugs cluster** → when you find one, test the surrounding code hard.
- **Patterns of failure are diagnostic** → look at which tests fail together.
- **Coverage patterns are diagnostic** → code no passing test reaches often hides the bug.
- **Slow tests** → keep the suite fast enough to run after every step.
