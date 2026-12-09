# ClassForImmutableValue — a small class that never changes after
# `initialize`, paying a heap allocation for what could be a struct.
#
# Rust values live inline by default; Crystal classes are always
# heap-allocated and reached through a pointer, while structs are
# stored inline (on the stack, in arrays, in other objects). A class
# whose fields are all read-only and whose total size is small gets
# nothing from being a reference type except the allocation.
#
# The check is per-project and strict: the class must be declared
# once (not reopened), be concrete and non-generic, inherit from
# nothing but Object/Reference, have no subclasses and no
# include/extend, declare every field through `getter`/`getter?`/
# `@x : T` with a primitive or known-reference type, assign ivars only
# in `initialize`, and have no `property`/setters/`getter!`/lazy
# getters, class variables, finalizer or macro code. Its provable size
# must not exceed `max_bytes` (default 32).
#
# Psycho level, advisory: switching changes semantics — struct `==`
# and `hash` compare fields, assignment copies, and `Foo?` becomes a
# union — so the guard can't know the switch is safe, only cheaper.
class Awesome::Guards::ClassForImmutableValue < Awesome::Guard
  KIND              = "memory"
  LEVEL             = "psycho" # advisory: struct changes identity semantics
  SHORT_DESCRIPTION = <<-TEXT
    Checks for small classes that never change after `initialize`:
    read-only fields of primitive or reference types, no subclasses,
    no reopening, no mixins. As a struct the value is stored inline
    instead of behind a heap allocation. Advisory: struct equality
    compares fields and assignment copies.
  TEXT

  GOOD_EXAMPLE = <<-CODE
    struct Point            # stored inline, no allocation
      getter x : Float64
      getter y : Float64

      def initialize(@x, @y)
      end
    end
  CODE

  BAD_EXAMPLE = <<-CODE
    class Point             # every Point.new is a heap allocation
      getter x : Float64
      getter y : Float64

      def initialize(@x, @y)
      end
    end
  CODE

  # {alignment, size} of field types whose layout is known without
  # type inference.
  PRIMITIVES = {
    "Bool"   => {1, 1},
    "UInt8"  => {1, 1}, "Int8" => {1, 1},
    "UInt16" => {2, 2}, "Int16" => {2, 2},
    "UInt32" => {4, 4}, "Int32" => {4, 4}, "Float32" => {4, 4},
    "Char"   => {4, 4}, "Symbol" => {4, 4},
    "UInt64" => {8, 8}, "Int64" => {8, 8}, "Float64" => {8, 8},
    "String" => {8, 8}, # reference, pointer-sized
  }

  # Generic types that are references (pointer-sized).
  REFERENCE_GENERICS = {"Array", "Hash", "Set", "Deque"}

  # Parents that make no difference to the class's layout.
  ROOT_PARENTS = {"Object", "Reference"}

  def test_project(sources : Array(Awesome::Source), config : Awesome::GuardConfig) : Array(Awesome::Issue)
    max_bytes = config.int("max_bytes", 32)
    index = Awesome::Index.new(sources)
    by_path = sources.map { |s| {s.path, s} }.to_h
    issues = [] of Awesome::Issue

    index.entries.each do |entry|
      decl = entry.decl
      next unless decl.is_a?(Crystal::ClassDef) && candidate?(entry, decl, index)
      fields = Shape.new(decl).fields || next
      bytes = size_of(fields) || next
      next if bytes > max_bytes

      issues << Awesome::Issue.new(
        entry.path,
        "ClassForImmutableValue",
        "class #{entry.qualified_name} is an immutable value (#{fields.map { |(n, t)| "#{n} : #{t}" }.join(", ")}, #{bytes} bytes): as a struct it lives inline instead of behind a heap allocation and a pointer. Mind the semantics: struct `==`/`hash` compare fields instead of identity, assignment copies, and `#{entry.qualified_name}?` becomes a union",
        entry.location,
        by_path[entry.path]?.try(&.excerpt_at(entry.line))
      )
    end
    issues
  end

  private def candidate?(entry : Awesome::Index::TypeEntry, decl : Crystal::ClassDef, index : Awesome::Index) : Bool
    return false if entry.module? || entry.struct? || entry.abstract? || entry.reopened?
    return false if decl.type_vars || !entry.included_modules.empty?
    if parent = entry.superclass
      return false unless ROOT_PARENTS.includes?(parent)
    end
    index.subclasses_of(entry).empty?
  end

  # Struct size with fields in declaration order (Crystal doesn't
  # reorder), or nil when any field type's layout isn't known.
  private def size_of(fields : Array({String, String})) : Int32?
    offset = 0
    max_align = 1
    fields.each do |(_, type)|
      align, size = layout_of(type) || return nil
      offset = (offset + align - 1) // align * align + size
      max_align = {max_align, align}.max
    end
    (offset + max_align - 1) // max_align * max_align
  end

  private def layout_of(type : String) : {Int32, Int32}?
    PRIMITIVES[type]? || (REFERENCE_GENERICS.any? { |g| type.starts_with?("#{g}(") } ? {8, 8} : nil)
  end
end

Awesome::Guard.registered << Awesome::Guards::ClassForImmutableValue
