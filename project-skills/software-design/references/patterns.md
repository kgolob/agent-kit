# Design patterns — when, how light, and when not

Each entry: the problem it solves · the lightest form · signs it is misused.

**Strategy** — one behaviour, several interchangeable variants (pricing rules, AI difficulty, export formats). · Lightest: a map from key to function. · Misused: a strategy interface with one implementation and no second in sight.

**State machine** — an object with modes, where each mode allows different actions and transitions (drag-and-drop input, order status, game phases). · Lightest: a discriminated union for the state plus one `transition(state, event)` function; illegal transitions are impossible or rejected explicitly. · Misused: booleans like `isDragging && !isAnimating && wasSelected` instead — that *is* the smell the machine fixes.

**Command / actions as data** — undo/redo, replays, logging, networking, deterministic tests. · Lightest: plain action objects and a pure reducer `(state, action) → state`. · Misused: command classes wrapping a single function call with no undo, log or replay need.

**Observer / event emitter** — independent parts react to something happening (achievement unlocked → toast, sound, analytics) without the source knowing them. · Lightest: a typed event emitter or a subscription to state changes. · Misused: events used as hidden function calls between two modules that know each other anyway; chains of events triggering events nobody can follow.

**Factory / builder** — creation that depends on data or needs many optional parts (items from a content table; test data). · Lightest: a function; builders mainly for tests. · Misused: `FooFactory` that only calls `new Foo()`.

**Adapter** — fit a third-party or legacy API to the interface your code wants. · Lightest: a module of a few functions at the boundary. · Misused: wrapping your own code.

**Facade** — one simple entry to a complicated subsystem (the rendering engine, a payment SDK). · Misused: a facade that passes every call straight through.

**Repository** — keep storage details (SQL, localStorage, files, versions) out of logic. · Lightest: `load()`/`save()` functions behind an interface. · Misused: a generic repository for every table with no logic to protect.

**Decorator / middleware** — add caching, logging, retries, timing around calls without changing them. · Lightest: a higher-order function. · Misused: stacks so deep that nobody knows what a call does.

**Pipeline** — data passes through ordered steps (import → validate → transform → export). · Lightest: an array of functions or a chain of pure calls.

**Entity–component–system** — many game objects with mixable behaviours and per-frame updates. · Misused: for a small, fixed set of object types where plain data and functions are clearer.

**Unidirectional data flow** — UI state gets out of sync with what is shown. · State in one place, views render it, user input becomes actions, a reducer computes the next state.

**Result / Either** — operations that can fail in expected ways. · Return `{ ok: true, value } | { ok: false, error }` from core logic; throw only for programmer errors.

**Null object / special case** — "nothing" checked everywhere (`if (item) …` across the code). · An empty cell, an empty inventory, a no-op logger.

**Dependency injection** — logic that needs a clock, randomness, storage or network. · Lightest: pass them as parameters or a small context object; wire them in the composition root. · No container framework unless the project is large enough to need one.

## Anti-patterns

- **Singleton / global mutable state** — hidden coupling, untestable. Pass the dependency in.
- **Service locator** — dependencies fetched from a registry inside the code. Same problem, hidden better.
- **God object** — see SKILL.md → Size.
- **Deep inheritance** — more than two levels is usually wrong; compose.
- **Speculative generality** — hooks, options and layers for cases that don't exist.
- **Anemic pass-through layers** — a service that forwards every call to a repository adds files, not design.
