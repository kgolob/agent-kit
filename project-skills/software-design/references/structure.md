# Repository structure

## Top level

```
README.md          what it is, how to run, build, test
AGENTS.md          rules for every AI agent (CLAUDE.md imports it)
PLAN.md            product plan
work-plan.md       feature plans and slices
docs/              decisions/, design/, ui/, art/ — prose, not code
src/               the program (or the language's convention: app/, lib/, cmd/, packages/)
scripts/           developer tooling (checks, generators, simulations), not shipped
public/ or assets/ static files shipped as-is
tests/             only if the language/tooling keeps tests apart from code
```

Config files stay at the root only where the tools require it.

## Inside `src/`: by feature, layered inside

Web game (React + canvas board):

```
src/
  core/            shared pure logic used by several features: rng, time, money, ids
  board/
    rules/         pure: merge, spawn, board state            (100 % tests)
    view/          pure: layout, hit-testing, input states     (100 % tests)
    render/        canvas/scene, thin                          (browser-checked)
    Board.tsx      React mount; public entry: index.ts
  shop/
    rules/  ui/  index.ts
  achievements/
    rules/  ui/  index.ts
  storage/         one module: save format, versions, migrations
  app/             composition root: wiring, routing, top-level screens
  ui/              shared UI building blocks only (Button, Card, Dialog), no feature logic
  styles/          tokens and shared styles
```

Web or mobile app (React):

```
src/
  core/  features/<feature>/{logic,ui,api}/  storage/  app/  ui/  locales/
```

Backend service:

```
src/<package>/
  domain/          entities, rules (pure)
  application/     use cases orchestrating domain + ports
  ports/           interfaces the core needs (repositories, clocks, gateways)
  adapters/        db, http clients, queues — implement ports
  api/             http/cli handlers, validation, mapping
  main             composition root
```

CLI or library: `src/<package>/` split by capability (`parse/`, `render/`, `config/`), one public entry, `cli` as a thin layer over the library.

## Rules

- A feature folder can be deleted and the compiler shows exactly what depended on it — through its entry point only.
- `core/` and shared `ui/` never import from features.
- Layers inside a feature: `rules`/`domain` import nothing from `ui`, `render`, `api`, `adapters`, `storage`.
- Generated code, fixtures and test data have their own folders and are named so.
- Rename or move freely while the code is young; the structure should follow the design, not freeze it.
