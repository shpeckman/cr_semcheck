# EnumBaseType — three values stored in a 4-byte Int32; UInt8 needs 1.
enum Direction
  North
  East
  South
  West
end

# @[Flags] with implicit values: 1, 2, 4 (All = 7) — fits in a UInt8.
@[Flags]
enum Access
  Read
  Write
  Execute
end

# Explicit literals up to 1000 — fits in a UInt16.
enum HttpLimit
  Small  = 10
  Medium = 100
  Large  = 1000
end
