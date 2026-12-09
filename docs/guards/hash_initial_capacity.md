# HashInitialCapacity

**Checks for an empty Hash that the very next loop fills with one entry per iteration of a known count.**

## Why

Rust's `HashMap::with_capacity`. A Hash created empty grows by
doubling — 8, 16, 32… entries — and every step reallocates and
rehashes everything inserted so far. When the loop right after the
creation says how many entries are coming, `Hash(K, V).new(initial_capacity: n)`
allocates once.

## Examples

Good:

```crystal
index = Hash(String, User).new(initial_capacity: users.size)
users.each do |user|
  index[user.name] = user
end
```

Bad:

```crystal
index = {} of String => User   # grows 8 → 16 → 32 … rehashing
users.each do |user|
  index[user.name] = user
end
```

## What fires

The creation (`h = {} of K => V` or `h = Hash(K, V).new` with no
arguments or block) must be immediately followed by one of:

- `xs.each` / `xs.each_with_index` on a local, ivar or argument-less
  call chain → `initial_capacity: xs.size`
- `n.times` → `initial_capacity: n`
- a literal integer range `(a...b).each` → the literal count

and the loop's block must store into the hash exactly once, as an
unconditional top-level statement.

## What is skipped

- `h[k] ||= v` and other op-assigns, conditional stores, several
  stores per iteration, and blocks with `next`/`break`/`return` — the
  entry count isn't known.
- Literal counts below 8 — Hash ignores smaller capacities.
- `to_h`/`index_by` are never suggested: they don't pre-size either.

## Level

Psycho: growth is already amortized, so the win is a few
reallocations, and the fix is wordier than the literal.

## Config

```yaml
guards:
  HashInitialCapacity:
    enabled: true
```
