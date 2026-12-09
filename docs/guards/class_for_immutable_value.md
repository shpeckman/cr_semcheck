# ClassForImmutableValue

**Checks for small classes that never change after `initialize` — a struct would store them inline instead of on the heap.**

## Why

Rust values live inline unless you box them. Every Crystal class
instance is a heap allocation reached through a pointer; a struct is
stored inline — on the stack, in arrays, in other objects. A small
class whose fields are all read-only gets nothing from being a
reference type except the allocation and the GC work.

## Examples

Good:

```crystal
struct Point            # stored inline, no allocation
  getter x : Float64
  getter y : Float64

  def initialize(@x, @y)
  end
end
```

Bad:

```crystal
class Point             # every Point.new is a heap allocation
  getter x : Float64
  getter y : Float64

  def initialize(@x, @y)
  end
end
```

## What fires

The check runs across the whole project. A class is reported only
when all of these hold:

- declared once (not reopened anywhere), concrete, non-generic;
- inherits from nothing but `Object`/`Reference`, and has no subclasses;
- no `include`/`extend`, class variables, finalizer or macro code;
- every field is declared through `getter`/`getter?` or `@x : T`
  (or a typed `initialize(@x : T)` argument) with a primitive type,
  `String`, `Array`, `Hash`, `Set` or `Deque`;
- instance variables are assigned only in `initialize`; no
  `property`, setters, `getter!` or lazy getters;
- its provable size is at most `max_bytes`.

## Semantics to check before switching

Advisory — the guard proves the switch is cheaper, not that it's safe:

- struct `==` and `hash` compare fields, not identity;
- assignment and argument passing copy the value;
- `Foo?` becomes a union with a type tag instead of a nilable pointer.

## Level

Psycho, advisory.

## Config

```yaml
guards:
  ClassForImmutableValue:
    enabled: true
    max_bytes: 32                 # largest struct size to suggest
```
