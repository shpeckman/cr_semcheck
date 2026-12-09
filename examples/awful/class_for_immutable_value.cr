# ClassForImmutableValue — two read-only Float64 fields behind a heap
# allocation; as a struct a Point is 16 bytes stored inline.
class Point
  getter x : Float64
  getter y : Float64

  def initialize(@x, @y)
  end
end

# Read-only reference fields: a struct holds the two pointers inline.
class Label
  getter text : String
  getter tags : Array(String)

  def initialize(@text : String, @tags : Array(String))
  end
end
