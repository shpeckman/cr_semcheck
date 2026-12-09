# EnumBaseType

**Checks for enums stored as the default 4-byte Int32 whose values all fit in a UInt8 or UInt16.**

## Why

Rust's `#[repr(u8)]` picks an enum's storage. Crystal enums default to
`Int32`, so an enum with a handful of members costs 4 bytes in every
struct field, array slot and ivar that holds it. When every member's
value is a non-negative literal (or implicit), the guard can prove the
largest value and suggest the smallest unsigned base type that holds
it: `UInt8` up to 255, `UInt16` up to 65535.

`@[Flags]` enums are handled: implicit members take the values 1, 2,
4…, and the generated `All` member is the OR of every flag.

## Examples

Good:

```crystal
enum Direction : UInt8   # 1 byte
  North
  East
  South
  West
end
```

Bad:

```crystal
enum Direction           # 4 bytes, values 0..3
  North
  East
  South
  West
end
```

## What is skipped

- Enums that already declare a base type.
- Enums inside `lib` blocks — their layout mirrors C.
- Any member whose value isn't an integer literal (constants,
  expressions, negative numbers, floats) or that comes from macro code.
- `@[Flags]` enums that mix explicit and implicit values.
- Enums whose largest value needs more than 16 bits.

## Level

Psycho: the saving matters only where the enum is stored in bulk.

## Config

```yaml
guards:
  EnumBaseType:
    enabled: true
```
