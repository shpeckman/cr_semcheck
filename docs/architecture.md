# Architecture

How awesome is put together, and the rules every guard follows.

## Pipeline

```
bin/awesome.cr ─▶ CLI ─▶ Config ─▶ Runner ─▶ Report ─▶ stdout
                                     │
                         Source (Crystal::Parser AST)
                                     │
                    Guard#test (per file) · Guard#test_project (once)
```

- **Entry** — `bin/awesome.cr` calls `exit Awesome::CLI.run(ARGV)` and
  rescues EPIPE (exit 0), so `awesome | head` doesn't crash.
- **CLI** (`src/awesome/cli.cr`) — parses options, resolves the level
  as CLI flag > `awesome.yml` > default. `speed` / `memory` / `code`
  are kind filters over the same check; `doc`, `guards` and
  `allocations` are separate commands.
- **Config** (`src/awesome/config.cr`) — `awesome.yml` or
  `.awesome.yml`: `include`, `exclude`, `level`, `guards:`.
  `DEFAULT_EXCLUDE = ["lib/**", ".carat/**", ".git/**", "bin/**"]`.
  `GuardConfig` (`src/awesome/guard_config.cr`) is one guard's section:
  `enabled?`, a tri-state `explicit_enabled`, and typed readers
  `bool` / `int` / `strings(key, default)`.
- **Source** (`src/awesome/source.cr`) — one file, parsed with
  `Crystal::Parser` (the same AST `crystal build` sees). A syntax error
  prints a warning and yields `nil`; the file is skipped, not fatal.
- **Runner** (`src/awesome/runner.cr`) — collects files
  (`Runner.collect_files`, shared with `allocations`: explicit paths are
  walked for `*.cr`, otherwise config includes; excludes always apply,
  explicit paths too). Selects guards by level and `--only` /
  `--except`, runs `test` per parsable source, then `test_project` once
  with all of them.
- **Report / Issue** (`src/awesome/report.cr`, `src/awesome/issue.cr`)
  — issues anchor to `file:line` with an excerpt; a project-wide guard
  needs no special reporting.
- **Messages** — English only, written inline where they are produced
  (guards, report, CLI); there is no message catalog.

## Guards

`Awesome::Guard` (`src/awesome/guard.cr`) is the base class. A guard
carries its own documentation as constants — the single source of truth
behind `awesome doc`, `docs/guards/` and the README table:

```crystal
class Awesome::Guards::MyGuard < Awesome::Guard
  KIND              = "speed"   # or "memory", "code"
  LEVEL             = "senior"  # or "vibecoder", "psycho"
  SEVERITY          = "warning" # or "bug", "style"
  SHORT_DESCRIPTION = "..."
  GOOD_EXAMPLE      = "..."
  BAD_EXAMPLE       = "..."
end
```

Two hooks, both returning `Array(Awesome::Issue)` and empty by default:

- `test(source : Awesome::Source, config : Awesome::GuardConfig)` — per
  file. Most guards are `Crystal::Visitor` subclasses walking one AST.
- `test_project(sources : Array(Awesome::Source), config : Awesome::GuardConfig)`
  — once per run, for facts that span files (inheritance, reopened
  classes, a binary's entry point).

Guards register with `Awesome::Guard.registered << self`.

### Levels

`LEVELS = {"vibecoder", "senior", "psycho"}`, default `senior`. Levels
are cumulative: a run at level N executes every guard at level N or
below. An explicit `enabled:` in `awesome.yml` overrides the level in
either direction.

- `vibecoder` — runtime breakers (leaked or double-freed C memory).
- `senior` — best practices whose fix doesn't hurt readability.
- `psycho` — micro-optimizations that trade readability for a small win.

### Principles

- **Syntax only.** Analysis runs on the untyped AST. A guard fires only
  when the code's shape proves the problem; anything it can't resolve
  is skipped silently. False negatives are acceptable, false positives
  are bugs.
- **Facts, not verdicts.** Messages state a checkable fact ("25 methods,
  12 ivars", "chain `C < B < A`", "24 → 16 bytes"), never "violates SRP".
- **Risk tags** (used when planning guards): `[0fp]` — provable from
  syntax; `[adv]` — advisory, the cost depends on data the guard can't
  see. Level convention: `[adv]` → psycho; `[0fp]` → senior, or psycho
  when the fix reads worse.

### Why the `code` group isn't called `solid`

Only some SOLID principles are visible in syntax:

| Principle | Checkable? | Guards |
|---|---|---|
| S — single responsibility | proxy metrics only | GodClass |
| O — open/closed | no (needs commit history) | — |
| L — Liskov substitution | narrow cases | NotImplementedOverride, SubclassNoOverride |
| I — interface segregation | no (needs call semantics) | — |
| D — dependency inversion | when the seam is provable | HardcodedDependency |

## Shared infrastructure

### Project index

`Awesome::Index` (`src/awesome/index.cr`, entries in
`src/awesome/index/type_entry.cr`, walker in
`src/awesome/index/visitor.cr`) is built in one pass over all ASTs. Per
`ClassDef` / `ModuleDef` it records the qualified name (from module
nesting), the written superclass, `abstract?`, def names, file/line and
whether the type is reopened. Reopenings merge into one entry; the first
declaration keeps origin and superclass.

Lookups: `find` (exact qualified name), `by_last_segment`, `resolve`,
`subclasses_of`, `implementations_of`.

Resolution is syntactic: `class B < Base` inside `module Foo` may mean
`Foo::Base` or `::Base`. `resolve` tries the exact qualified match, then
a unique last-segment match; ambiguous or missing means the guard skips.

Inheritance rules shared by the project guards:

- A parent missing from the index is external and cuts the chain
  (`MyA < MyB < Kemal::Base` has depth 2).
- SingleSubclass and SubclassNoOverride ignore external and abstract
  parents; SubclassNoOverride also ignores subclasses with no defs.
- `lib/**` is excluded by default, so shards never enter the index.

### LoopVisitor

`Awesome::LoopVisitor` (`src/awesome/loop_visitor.cr`) is a
`Crystal::Visitor` base that tracks whether the walk is inside a loop:
`while` / `until` and block iterators (`times`, `each`, `map`, …).
Subclasses ask `loop?`, and must call `super` from their generic
`visit(node : Crystal::ASTNode)`. Detection is deliberately broad; a
missed iterator only costs a false negative.

### Allocations

`awesome allocations` (`src/awesome/allocations.cr`) is a report, not a
guard. Every line is red (allocates), green (provably allocation-free)
or gray (calls something unresolved).

- `Allocations::Collector` (`src/awesome/allocations/collector.cr`)
  walks one file and records directly allocating lines, calls and defs.
  Allocating constructs: `.new`, allocating method names (`map`,
  `select`, `sort`, `gsub`, `split`, `join`, …), argument-less `to_s`,
  `malloc`, string interpolation, Array / Hash / Regex literals.
- `Allocations::Analyzer` (`src/awesome/allocations/analyzer.cr`) runs a
  def-level fixpoint (states only worsen: green → gray → red;
  same-named defs merge, any red wins), then sweeps lines. `--scope
  file` resolves calls within one file, `--scope project` (default)
  across all.

## Adding a guard

1. `src/awesome/guards/<name>.cr` with `KIND`, `LEVEL`,
   `SHORT_DESCRIPTION`, `GOOD_EXAMPLE`, `BAD_EXAMPLE`. Nested helper
   types go in `src/awesome/guards/<name>/<helper>.cr` — one class per
   file (JunkFile checks this).
2. `spec/<name>_spec.cr` using `guard_issues` / `guard_project_issues`
   from `spec/spec_helper.cr`.
3. `docs/guards/<name>.md` with Why, Examples (copied from the
   constants), What is skipped, Config.
4. `examples/awful/<name>.cr` — one self-contained file per guard; it
   must fire only its own guard (`spec/examples_spec.cr`).
5. A row in the README guard table.
6. Verify: `crystal spec`, `crystal run bin/awesome.cr -- --level psycho src`
   (must stay clean), `crystal run bin/awesome.cr -- doc <Guard>`.

`spec/docs_spec.cr` enforces step 3 and 5: each page's examples must
equal the constants, the README row must match `KIND` / `LEVEL`, Good
must stay clean and Bad must fire.
