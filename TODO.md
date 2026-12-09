# TODO

Work that is planned but not done yet. How the tool is built, and the
rules a new guard follows, are in [docs/architecture.md](docs/architecture.md).

Risk tags: `[0fp]`: the problem can be proven from syntax alone.
`[adv]`: advisory; the cost depends on data the guard can't see.
Level rule: `[adv]` guards go to psycho. `[0fp]` guards go to senior,
or to psycho when the fix reads worse than the original.

## Tweaks to existing work

- [ ] Add "What is skipped" sections to the pages for
      AggregateAfterTransform, MapCompact, MapFlatten, SelectCompareZero
      and SelectFirst. First check what each guard actually skips.
- [ ] Check the Why and "What is skipped" text on every guard page
      against what the guard actually does. `spec/docs_spec.cr` only
      checks the examples, kind and level.
- [ ] Decide whether `FileReport`, `CallSite` and `DefInfo` should move
      out of `src/awesome/allocations.cr` into their own files.

## Infrastructure

- [ ] Pull the struct-field logic into `Awesome::StructFields`. The
      `PRIMITIVES` size table and the field-macro parsing are copied
      across StructurePacking, BoolBitmask, NilableStructField and
      ClassForImmutableValue. Do this before UnionStructField and
      BigStructByValue.

## @[ZeroAlloc]

An annotation that says "this def must not allocate". Inside an
annotated def, the guard reports every allocation it knows about, at any
level and whether or not the code is in a loop. Kind `memory`, level
`vibecoder`.

What it should catch: string building, collection literals,
`Array.new` / `Hash.new`, `to_a` / `dup` / `clone`, `X.new` for
project classes, `map` / `select` / `reject` / `sort` / `uniq` / `split`
/ `lines`, and closures that capture variables.

Design: reuse the annotation collection from StructurePacking and
`Allocations::Collector` / `Analyzer`. Report red lines and skip gray
ones. Limits: there is no escape analysis, and anything that needs type
information is out of scope.

- [ ] Extend Collector so it covers everything in the list above
- [ ] Write the guard
- [ ] Add the spec, doc page, `examples/awful/` file, locale key and
      README row
- [ ] Measure false positives on a real shard

## Code guards

- [ ] TooManyIncludes: a type that includes 5 or more modules. Can be
      checked from syntax alone.
- [ ] ModuleUsedOnce: a mixin that only one type includes. Uses the
      project index.
- [ ] Layering: needs a call graph, so it comes after the call-graph
      work.

The open/closed and interface-segregation principles are out of scope:
checking them needs commit history or call semantics.

## Performance guards

Do these first, in this order: StringPlusChain, SortFirst, JoinMap,
ReverseEach, DupMutate, RegexInLoop, MatchTruthiness, RedundantToS,
UnionStructField, AnyEqIncludes.

### Strings

- [ ] StringPlusChain: `"a" + x + "b"` with 3 or more operands, at least
      one a literal → interpolation or `String.build` `[0fp]`
- [ ] JoinMap: `map { }.join(",")` → `join(",") { }` `[0fp]`
- [ ] RedundantToS: `"#{x.to_s}"`, `puts x.to_s`, `io << x.to_s` `[0fp]`
- [ ] MaterializeThenEach: `bytes.each` / `chars.each` / `lines.each` →
      `each_byte` / `each_char` / `each_line`. `[0fp]` when the
      receiver is a literal, `[adv]` otherwise.
- [ ] SizeEqZero: `size == 0`, `s == ""` → `empty?` `[0fp]`
- [ ] DowncaseCompare: `a.downcase == b.downcase` →
      `a.compare(b, case_insensitive: true) == 0` `[adv]`
- [ ] ToSRoundTrip: `x.to_s.to_i` `[adv]`

### Collections

- [ ] SortFirst: `sort.first` / `sort.last` → `min` / `max`;
      `sort_by { }.first` → `min_by` `[0fp]`
- [ ] DupMutate: `dup.sort!`, `dup.uniq!`, `dup.compact!`, `dup.reverse!`
      → the non-bang version `[0fp]`
- [ ] ReverseEach: `reverse.each` → `reverse_each`. `[0fp]` when the
      receiver is a literal, `[adv]` otherwise.
- [ ] KeysEach: `keys.each` / `values.each` → `each_key` / `each_value`
      `[adv]`
- [ ] TransformThenPredicate: `map { f }.any? { p }` `[adv]`
- [ ] SortByReverse: `sort_by { }.reverse` → `sort_by { -x.k }` for
      numeric keys `[adv]`
- [ ] GroupByTally: `group_by { }` + sizes → `tally_by` `[adv]`
- [ ] ScanForOne: `scan(re).first` → `match` `[adv]`
- [ ] EagerIteratorChain: long `map` / `select` chains → `each.map…`
      (lazy) `[adv]`
- [ ] TupleForConstArray: a constant Array literal that is never
      mutated → Tuple `[adv]`
- [ ] MergeOnePair: `h.merge({k => v})` → `h[k] = v` `[adv]`

### Loops

Built on `LoopVisitor`.

- [ ] RegexInLoop: a Regex built inside a loop `[0fp]`
- [ ] IncludesInLoop: `includes?` on an Array inside a loop → Set `[adv]`
- [ ] NestedEachEq: a nested loop that only matches equal items → Hash
      `[adv]`
- [ ] DeleteInLoop: `delete` inside a loop → Set or `reject!` `[adv]`
- [ ] IndexInLoop: `index` inside a loop → Hash `[adv]`
- [ ] SortInLoop `[adv]`
- [ ] ManualReduce: an accumulator loop → `sum` / `count` / `product`
      `[adv]`
- [ ] ManualSelect: pushing into an Array inside a loop → `select` `[adv]`
- [ ] ManualMemcpy: copying a Slice or Pointer byte by byte →
      `copy_from` / `copy_to` `[adv]`
- [ ] EachBreakFind: `each` with `break` on a match → `find` `[adv]`

### Idioms

- [ ] AnyEqIncludes: `any? { |x| x == y }` → `includes?(y)` `[0fp]`
- [ ] MinMaxBy: `min_by` and `max_by` with the same block → `minmax_by`
      `[0fp]`
- [ ] MatchTruthiness: `if s.match(re)` where `$~` is never used →
      `matches?` `[0fp]`
- [ ] DivModPair: `a / b` and `a % b` together → `divmod` `[adv]`

### Exceptions

- [ ] RescueNilable: rescuing IndexError, KeyError or ArgumentError →
      `[]?`, `to_i?` `[adv]`
- [ ] RescueInLoop `[adv]`

### Layout

- [ ] UnionStructField: a struct field typed `Int32 | String` takes 16
      bytes. `[0fp]` for builtin types.
- [ ] BigStructByValue: a struct over 32 bytes passed by value `[adv]`
- [ ] StructurePacking: work out the layout of project structs nested
      inside other structs, across files.

### Files and IO

- [ ] ReadThenSize: `File.read(p).bytesize` → `File.size(p)` `[0fp]`
- [ ] FileReadInLoop / FileWriteInLoop: reading or writing a file with a
      constant path inside a loop `[0fp]`
- [ ] HttpClientPerCall: a new `HTTP::Client` on every call `[adv]`

### Hoisting

- [ ] ConstInHotPath: a value that never changes, rebuilt on a hot path
      `[adv]`
- [ ] ParseLiteralInDef: `URI.parse("…")`, `JSON.parse("…")` on a
      literal inside a def → a constant `[0fp]`
- [ ] RandomPerCall: `Random.new` on every call →
      `RANDOM = Random.new` (`Random::DEFAULT` is deprecated) `[0fp]`
- [ ] EnvInLoop: `ENV[…]` read inside a loop `[0fp]`
- [ ] DebugPrint: `p`, `pp`, `p!`, `pp!` left in `src/` `[0fp]`
- [ ] ManualGCCollect: calls to `GC.collect` `[0fp]`
- [ ] WallClockDelta: `Time.local - start` → `Time.monotonic` /
      `Time.measure` `[0fp]`
- [ ] CaseStringDispatch: a long `case` on String values `[adv]`

### Closures and fibers

- [ ] ClosureInLoop `[adv]`
- [ ] BoxInLoop `[adv]`
- [ ] ChannelInLoop `[adv]`
- [ ] SpawnPerItem: `spawn` once per item → a bounded channel or pool
      `[adv]`
- [ ] PollLoop: `until done?; sleep` → `receive` / `select` `[adv]`
- [ ] BusyFiberLoop `[adv]`

## Memory guards

- [ ] MemoryLeak: pair each alloc with its free per call, not per file.
- [ ] MemoryLeak: track ownership transfer. A `malloc` result wrapped in
      a class with `#finalize` or `#close` counts as freed.
- [ ] DoubleFree: also check `Pointer#free`, and `free` after `realloc`
      when the result wasn't reassigned.

## CLI and reports

- [ ] Report search: an `awesome search` command and a
      `search: allocations: exclude:` config section. For now the
      report only exists as `awesome allocations`.
- [ ] `awesome search copies`: big structs passed by value.
- [ ] `--format json`.
