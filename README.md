# awesome

**Is your Crystal code awesome — or awful?**

`awesome` is a next-generation semantic linter for Crystal. Where ameba
checks style, awesome checks **semantics and real best practices** — the
kind of things that make code faster or slower, not just prettier.

- **Guards, not cops.** Every check is a guard: semantic, documented,
  configured in `awesome.yml` (rubocop.yml-style).
- **The compiler's own AST.** awesome parses with `Crystal::Parser` —
  the exact AST `crystal build` sees. No reimplementation, no drift.
- **Documentation lives in the guard.** `awesome doc` prints each
  guard's short description, good example and bad example — straight
  from the source of truth.
- **Zero dependencies.** Just Crystal.

## Install

With [carat](https://github.com/OrelSokolov/carat.cr):

```console
$ carat install OrelSokolov/awesome.cr
$ awesome
```

Or from a checkout:

```console
$ git clone https://github.com/OrelSokolov/awesome.cr && cd awesome.cr
$ crystal build --release bin/awesome.cr -o bin/awesome
```

## Usage

```console
$ awesome                 # check the current directory (all guards)
$ awesome speed           # speed guards only
$ awesome memory src lib/ # memory guards on specific paths
$ awesome code src/       # code guards only
$ awesome allocations src/ # line-by-line allocation report
$ awesome --level psycho  # micro-optimization guards too (readability be damned)
$ awesome src foo.cr      # check specific paths
$ awesome doc             # documentation for all guards
$ awesome doc StructurePacking
$ awesome guards          # registered guards: total, by level and kind
```

Output:

```console
src/demo.cr:1:1
> struct Frame
[StructurePacking] Reorder struct fields by decreasing alignment (largest first): sizeof can shrink from 56 to 48 bytes

1 inspected, 1 issue.
Your code is awful: 1 issue.
```

Exit status: `0` — awesome, `1` — awful, `2` — error. CI-ready.

Issues are colored by **severity** — how serious a finding is:

- **bug** (red) — the code is broken at runtime: leaked or double-freed
  C memory, undefined behaviour.
- **warning** (yellow) — a real problem worth fixing: wasted
  allocations, O(n) traps, eager work.
- **style** (magenta) — design/idiom nits (smells): the code works, it
  just reads worse.

## Check levels

Every guard has a **level** — how much it asks of your code. The level
picks the audience: pick by how long the code is going to live.

| Level       | Who it's for                                                                                                                           | What it holds                                                                                                                                                              | Default           |
|-------------|----------------------------------------------------------------------------------------------------------------------------------------|----------------------------------------------------------------------------------------------------------------------------------------------------------------------------|-------------------|
| `vibecoder` | Features first — startups validating a hypothesis, code that may be thrown away entirely next week. The bar: don't break on first run. | Runtime-breakers: leaked or double-freed C memory in lib shims.                                                                                                            | always on         |
| `senior`    | Long-life code — it will be read, changed and supported for years, so maintainability pays off.                                        | Best practices whose fix **does not hurt readability**: idioms like `compact_map`, streaming `File.each_line`, design smells.                                              | on out of the box |
| `psycho`    | Experiments only — hot paths, audio callbacks, allocation budgets — or projects whose requirements make the normal rules unviable.     | Micro-optimizations that **trade readability for a small win**: `io << "a=" << a` instead of `puts "a=#{a}"` saves one String allocation — true, but the line reads worse. | opt-in            |

Levels are cumulative: a run at level N executes every guard at level
N or below. `awesome` checks up to `senior` by default. To go all the
way (or strip down to the essentials):

```console
$ awesome --level psycho
$ awesome --level vibecoder
```

Or set it once in `awesome.yml` (a per-guard `enabled: true` still turns
a single psycho guard on without raising the global level):

```yaml
level: psycho
```

## Configuration

Drop an `awesome.yml` in your project root (rubocop.yml-style, guards
instead of cops). Without one, awesome runs all guards with sane
defaults:

```yaml
include:
  - src/**/*.cr

exclude:
  - lib/**

guards:
  StructurePacking:
    enabled: true
    check_extern: false
```

## Allocation report

`awesome allocations [paths]` is not a guard — it prints a
line-by-line **allocation report** of the code, every line colored:

- **red** — the line allocates: an allocation construct sits on it
  (`[1, 2]`, `"a#{b}"`, `Foo.new`, `LibC.malloc`, `xs.map { … }`,
  io-less `to_s` …), or it calls a method that (transitively)
  allocates. The `def` line of an allocating method is red too, even
  though clean lines inside its body stay green.
- **green** — provably allocation-free: no allocation construct and
  no call whose target is unknown or allocating.
- **gray** — **undefined**: a call whose target is outside the scope
  (the stdlib, a shard). We honestly don't know what it does — it
  needs investigation, so neither red nor green is claimed.

```console
$ awesome allocations src/
$ awesome allocations --scope file src/   # same-file resolution only
```

Two scopes:

| Scope               | Calls resolve against          | Use                                                                             |
|---------------------|--------------------------------|---------------------------------------------------------------------------------|
| `project` (default) | defs from every collected file | the accurate whole-project report                                               |
| `file`              | defs from the same file only   | the quick first pass: a call into another file of the same project is gray here |

Resolution is syntactic (by method name, like the per-project guards):
overloads written in the project merge — if any of them allocates,
the call is red. Recursion is a fixpoint over the call graph, so
cycles converge: two clean methods calling each other stay green, an
allocation anywhere in a cycle reddens the whole cycle. Bare
identifiers and operators (`a + b`, `n * 2`) are ordinary calls to
the analyzer — `String#+` genuinely allocates, so on an unknown
receiver they are gray, not green.

Conservative by design: **red means "allocates or may allocate"**
(`Bar.new` cannot be told from a stack struct syntactically), green
means "provably does not". String literals are green — the compiler
deduplicates them into static data (an interpolation, not a literal,
is what allocates); tuples, named tuples and ranges are stack/struct
values. Not modeled: closures (`->` / proc literals may capture and
allocate) and macros (bodies are skipped; macro *calls* go gray).
When the output is piped and colors drop, each line gets a text
mark: `R` red, `?` gray, blank green.

## Guards

| Guard                   | Kind   | Level     | Checks                                                                                                                                                                                                              | Docs                                                                                 |
|-------------------------|--------|-----------|---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------|
| SelfSizeIndex           | all    | vibecoder | `xs[xs.size]` (or `n = xs.size … xs[n]`) — indexing by the collection's own size is always one past the end                                                                                                         | [docs/guards/self_size_index.md](docs/guards/self_size_index.md)                     |
| InclusiveRangeIndex     | all    | vibecoder | `(0..xs.size).each { \|i\| xs[i] }` — the inclusive bound yields `i == xs.size` on the last pass; use `...` or `times`                                                                                              | [docs/guards/inclusive_range_index.md](docs/guards/inclusive_range_index.md)         |
| IndexLookahead          | all    | vibecoder | `xs.size.times { \|i\| xs[i + 1] }` — lookahead indexing past the loop's last element, unless the body guards the boundary                                                                                          | [docs/guards/index_lookahead.md](docs/guards/index_lookahead.md)                     |
| JunkFile                | code   | vibecoder | One class per file, one nested module per module, one nested class per class — a file with more is a junk file; spread the types into folders                                                                       | [docs/guards/junk_file.md](docs/guards/junk_file.md)                                 |
| StructurePacking        | memory | senior    | Struct fields ordered by decreasing alignment — no bytes wasted on padding                                                                                                                                          | [docs/guards/structure_packing.md](docs/guards/structure_packing.md)                 |
| MemoryLeak              | memory | vibecoder | C heap allocations from lib shims (`Lib*.malloc`) paired with a matching free in the project                                                                                                                        | [docs/guards/memory_leak.md](docs/guards/memory_leak.md)                             |
| DoubleFree              | memory | vibecoder | The same pointer never passed to a lib-shim deallocator twice without a reassignment in between                                                                                                                     | [docs/guards/double_free.md](docs/guards/double_free.md)                             |
| RaiseInLibCallback      | memory | vibecoder | `raise`/`reraise` inside a proc handed to a lib-shim fun — the exception unwinds through C frames (undefined behaviour)                                                                                             | [docs/guards/raise_in_lib_callback.md](docs/guards/raise_in_lib_callback.md)         |
| UncheckedLibPointer     | memory | vibecoder | Pointers from `T*`-returning lib funs null-checked before `.value` — no `LibFoo.find(x).value` segfaults                                                                                                            | [docs/guards/unchecked_lib_pointer.md](docs/guards/unchecked_lib_pointer.md)         |
| UnpinnedLibCallback     | memory | vibecoder | Proc literals and `Box.box` passed inline to storing lib funs (`on_*`, `set_*`…) keep no reference — the GC can free the closure the library still calls                                                            | [docs/guards/unpinned_lib_callback.md](docs/guards/unpinned_lib_callback.md)         |
| ToUnsafeEscape          | memory | vibecoder | `x.to_unsafe` never stored in an ivar/class var/constant or returned — the raw pointer outlives the GC-managed bytes it points into                                                                                 | [docs/guards/to_unsafe_escape.md](docs/guards/to_unsafe_escape.md)                   |
| RaiseInFunDef           | memory | vibecoder | `raise`/`reraise` inside a `fun` def (a C entry point) — the exception unwinds into the C caller (undefined behaviour)                                                                                              | [docs/guards/raise_in_fun_def.md](docs/guards/raise_in_fun_def.md)                   |
| SliceAsCString          | memory | senior    | `x.to_unsafe` into a `UInt8*`/`Char*` param with no length argument — a Slice receiver is not NUL-terminated, C overreads the buffer                                                                                | [docs/guards/slice_as_c_string.md](docs/guards/slice_as_c_string.md)                 |
| StoredLibPointer        | memory | senior    | Raw pointers from lib funs not silently stored in fields — the ownership contract is C-side and invisible; wrap with `#close`/`#finalize` or a handle                                                               | [docs/guards/stored_lib_pointer.md](docs/guards/stored_lib_pointer.md)               |
| PointerOfEscape         | memory | senior    | `pointerof(x)` never handed to a storing lib fun or field — the address is stable, its GC-managed owner is not                                                                                                      | [docs/guards/pointer_of_escape.md](docs/guards/pointer_of_escape.md)                 |
| BoolBitmask             | memory | senior    | Structs with many Bool fields — a `@[Flags]` enum packs the same flags into one byte                                                                                                                                | [docs/guards/bool_bitmask.md](docs/guards/bool_bitmask.md)                           |
| FileReadLines           | memory | senior    | `File.read_lines` slurps the whole file; `File.each_line` streams with flat memory use                                                                                                                              | [docs/guards/file_read_lines.md](docs/guards/file_read_lines.md)                     |
| InterpIntoIo            | memory | psycho    | Interpolation inside IO calls (`io << "a#{b}c"`) — append the parts separately, zero intermediate Strings                                                                                                           | [docs/guards/interp_into_io.md](docs/guards/interp_into_io.md)                       |
| LogEagerInterp          | memory | senior    | `log.info "x=#{x}"` interpolates even when muted; the block form is lazy                                                                                                                                            | [docs/guards/log_eager_interp.md](docs/guards/log_eager_interp.md)                   |
| ToSWithoutIo            | memory | senior    | `def to_s` without arguments — `io <<`, interpolation and `puts` all call `to_s(io : IO)` instead                                                                                                                   | [docs/guards/to_s_without_io.md](docs/guards/to_s_without_io.md)                     |
| NilableStructField      | memory | senior    | Nilable fields in structs are tagged unions — `Int64?` is 16 bytes plus a branch, not 8                                                                                                                             | [docs/guards/nilable_struct_field.md](docs/guards/nilable_struct_field.md)           |
| EnumBaseType            | memory | psycho    | Enums stored as a 4-byte Int32 whose values all fit in `UInt8`/`UInt16`                                                                                                                                             | [docs/guards/enum_base_type.md](docs/guards/enum_base_type.md)                       |
| ClassForImmutableValue  | memory | psycho    | Small classes that never change after `initialize` — a struct stores them inline (advisory)                                                                                                                         | [docs/guards/class_for_immutable_value.md](docs/guards/class_for_immutable_value.md) |
| AggregateAfterTransform | speed  | senior    | `xs.map { … }.sum`/`.size`/`.empty?` — the intermediate Array is pure garbage                                                                                                                                       | [docs/guards/aggregate_after_transform.md](docs/guards/aggregate_after_transform.md) |
| ArrayConcatInLoop       | speed  | senior    | `arr += [x]` inside loops copies the whole Array every iteration; `arr << x` appends in place                                                                                                                       | [docs/guards/array_concat_in_loop.md](docs/guards/array_concat_in_loop.md)           |
| ArrayShiftInLoop        | speed  | senior    | Array#shift/#unshift inside loops are O(n) per call — Deque is O(1) at both ends                                                                                                                                    | [docs/guards/array_shift_in_loop.md](docs/guards/array_shift_in_loop.md)             |
| MapCompact              | speed  | senior    | `xs.map { … }.compact` — `compact_map` builds the result in one pass                                                                                                                                                | [docs/guards/map_compact.md](docs/guards/map_compact.md)                             |
| MapFlatten              | speed  | senior    | `xs.map { … }.flatten` — `flat_map` does one pass, no intermediate Array                                                                                                                                            | [docs/guards/map_flatten.md](docs/guards/map_flatten.md)                             |
| SelectCompareZero       | speed  | senior    | `xs.select { … }.size == 0` — `none?`/`any?` answer without the filtered Array                                                                                                                                      | [docs/guards/select_compare_zero.md](docs/guards/select_compare_zero.md)             |
| SelectFirst             | speed  | senior    | `xs.select { … }.first` — `find` stops at the first match, allocates nothing                                                                                                                                        | [docs/guards/select_first.md](docs/guards/select_first.md)                           |
| SelfSortReassign        | speed  | psycho    | `xs = xs.sort` — the bang version does the same job in place (advisory)                                                                                                                                             | [docs/guards/self_sort_reassign.md](docs/guards/self_sort_reassign.md)               |
| HashInitialCapacity     | speed  | psycho    | An empty Hash filled by the next loop with a known count — `initial_capacity:` allocates once                                                                                                                       | [docs/guards/hash_initial_capacity.md](docs/guards/hash_initial_capacity.md)         |
| SingleCharStringArg     | speed  | senior    | Single-character String literals where a Char overload exists (`split(",")` → `split(',')`)                                                                                                                         | [docs/guards/single_char_string_arg.md](docs/guards/single_char_string_arg.md)       |
| StringConcatInLoop      | speed  | senior    | `s += "…"` inside loops — append into IO::Memory, materialize once after the loop                                                                                                                                   | [docs/guards/string_concat_in_loop.md](docs/guards/string_concat_in_loop.md)         |
| TimesIndex              | speed  | senior    | `xs.size.times { |i| xs[i] }` — `each` yields the element, no bounds check                                                                                                                                          | [docs/guards/times_index.md](docs/guards/times_index.md)                             |
| UnusedIndex             | speed  | senior    | `each_with_index` with an index nobody reads — plain `each` skips the bookkeeping                                                                                                                                   | [docs/guards/unused_index.md](docs/guards/unused_index.md)                           |
| HardcodedDependency     | code   | senior    | A class that declares an abstraction (`@store : Store`) but news up one of its ≥2 concrete implementations inside a method — the seam exists and the line welds it shut; without that evidence everything is silent | [docs/guards/hardcoded_dependency.md](docs/guards/hardcoded_dependency.md)           |
| GodClass                | code   | senior    | A class carrying too many responsibilities — measured by method count (25) and instance-variable count (10)                                                                                                         | [docs/guards/god_class.md](docs/guards/god_class.md)                                 |
| DeepInheritance         | code   | senior    | Inheritance chains three or more levels deep (hops between project classes; external parents cap the chain)                                                                                                         | [docs/guards/deep_inheritance.md](docs/guards/deep_inheritance.md)                   |
| SingleSubclass          | code   | senior    | A non-abstract base with exactly one subclass — speculative hierarchy                                                                                                                                               | [docs/guards/single_subclass.md](docs/guards/single_subclass.md)                     |
| SubclassNoOverride      | code   | senior    | A subclass overriding none of its parent's methods — inheritance for code reuse, not polymorphism                                                                                                                   | [docs/guards/subclass_no_override.md](docs/guards/subclass_no_override.md)           |
| UtilityClass            | code   | senior    | A class whose methods are all `def self.` with no instance behaviour — a namespace that should be a module                                                                                                          | [docs/guards/utility_class.md](docs/guards/utility_class.md)                         |
| LongParameterList       | code   | senior    | A method taking more parameters than a call site can read (default 7) — bundle them or split the method                                                                                                             | [docs/guards/long_parameter_list.md](docs/guards/long_parameter_list.md)             |
| NotImplementedOverride  | code   | senior    | A subclass overriding a parent's concrete method with only `raise NotImplementedError` — the promise, revoked (LSP)                                                                                                 | [docs/guards/not_implemented_override.md](docs/guards/not_implemented_override.md)   |
| BoolFlagParameter       | code   | senior    | A Bool parameter fed both literal `true` and `false` at call sites — two behaviours behind one name                                                                                                                 | [docs/guards/bool_flag_parameter.md](docs/guards/bool_flag_parameter.md)             |
| CliStdoutEpipe          | code   | psycho    | A CLI that dies when its stdout reader walks away — top-level output or a shard.yml binary with no EPIPE handling (`foo \| head` → `IO::Error: Broken pipe`)                                                        | [docs/guards/cli_stdout_epipe.md](docs/guards/cli_stdout_epipe.md)                   |

## Development

```console
$ crystal spec        # run the test suite
$ crystal build bin/awesome.cr
```

[examples/awful/](examples/awful) is a live demo: the bad snippets of
every guard, one file per guard (a file may hold several examples of
its guard). `crystal spec` asserts each guard fires on its own file —
and nothing else fires there; run the binary to see the report:

```console
$ bin/awesome examples/awful
```

A guard is a class in `src/awesome/guards/`:

```crystal
class Awesome::Guards::MyGuard < Awesome::Guard
  KIND              = "speed" # or "memory", "code"
  LEVEL             = "senior" # or "vibecoder", "psycho" (senior is the default)
  SEVERITY          = "warning" # or "bug", "style" (warning by default; code kind → style)
  SHORT_DESCRIPTION = "..."
  GOOD_EXAMPLE      = "..."
  BAD_EXAMPLE       = "..."

  def test(source : Awesome::Source, config : Awesome::GuardConfig) : Array(Awesome::Issue)
    visitor = MyVisitor.new(source)
    source.ast.try &.accept(visitor)
    visitor.issues
  end
end

Awesome::Guard.registered << Awesome::Guards::MyGuard
```

Issue messages are plain English strings built in the guard (string
interpolation, no message catalog).

See [TODO.md](TODO.md) for what is planned next, and [docs/architecture.md](docs/architecture.md) for how the tool is built.

## License

MIT — see [LICENSE](LICENSE).
