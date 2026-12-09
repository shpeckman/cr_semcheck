# EnumBaseType — an enum of small values stored in a 4-byte Int32.
#
# Rust lets you pick `#[repr(u8)]`; Crystal's equivalent is the base
# type after the enum name (`enum Color : UInt8`). Without it every
# enum is an Int32, so a struct field or an Array of a 3-member enum
# spends 4 bytes where 1 would do.
#
# Zero false positives on the size claim: the guard computes the
# largest value only when every member value is provable from the
# source — implicit values (0, 1, 2… or 1, 2, 4… for @[Flags], whose
# `All` sets every bit) and non-negative integer literals. Value
# expressions, negative values, macro-generated members and @[Flags]
# enums mixing implicit and explicit values are skipped, as are enums
# that already name a base type and enums inside a `lib` (their width
# is part of the C ABI).
#
# Psycho level: the saving only matters where the enum is stored in
# bulk (struct fields, arrays), which the AST can't see.
class Awesome::Guards::EnumBaseType < Awesome::Guard
  KIND              = "memory"
  LEVEL             = "psycho" # the win depends on how the enum is stored
  SHORT_DESCRIPTION = <<-TEXT
    Checks for enums without a base type whose values all fit in
    UInt8 or UInt16. Enums default to Int32 (4 bytes); `enum Foo : UInt8`
    stores the same values in 1. Fires only when every value is an
    implicit or a non-negative literal. Enums inside a lib and enums
    that already name a base type are skipped.
  TEXT

  GOOD_EXAMPLE = <<-CODE
    enum Color : UInt8   # 1 byte per value
      Red
      Green
      Blue
    end
  CODE

  BAD_EXAMPLE = <<-CODE
    enum Color           # Int32: 4 bytes per value
      Red
      Green
      Blue
    end
  CODE

  # Unsigned base types the guard suggests, smallest first, with their
  # largest value and byte size.
  CANDIDATES = { {"UInt8", 255_u64, 1}, {"UInt16", 65_535_u64, 2} }

  def test(source : Awesome::Source, config : Awesome::GuardConfig) : Array(Awesome::Issue)
    visitor = Visitor.new(source)
    source.ast.try &.accept(visitor)
    visitor.issues
  end

  private class Visitor < Crystal::Visitor
    getter issues = [] of Awesome::Issue

    def initialize(@source : Awesome::Source)
      @flags = Set(UInt64).new # object_ids of enums annotated @[Flags]
    end

    def visit(node : Crystal::Expressions)
      node.expressions.each_cons_pair do |a, b|
        @flags << b.object_id if a.is_a?(Crystal::Annotation) &&
                                 b.is_a?(Crystal::EnumDef) && a.path.to_s == "Flags"
      end
      true
    end

    def visit(node : Crystal::LibDef)
      false # enum widths inside a lib are the C ABI
    end

    def visit(node : Crystal::EnumDef)
      check(node) unless node.base_type
      true
    end

    # Fallback: redefining `visit` in a subclass replaces the base
    # class's overloads, so re-enable traversal for everything else.
    def visit(node : Crystal::ASTNode)
      true
    end

    private def check(node : Crystal::EnumDef) : Nil
      max = max_value(node, @flags.includes?(node.object_id)) || return
      type, _, bytes = CANDIDATES.find { |c| max <= c[1] } || return

      @issues << Awesome::Issue.new(
        @source.path,
        "EnumBaseType",
        "enum #{node.name.to_s} only holds values up to #{max} but is stored as a 4-byte Int32; a #{bytes}-byte `enum #{node.name.to_s} : #{type}` holds them all",
        node.location,
        @source.excerpt_at(node.location.try(&.line_number) || 0)
      )
    end

    # Largest value the enum can hold, or nil when a member value isn't
    # provable from the source. Member values are nil when implicit.
    private def max_value(node : Crystal::EnumDef, flags : Bool) : UInt64?
      values = [] of UInt64?
      node.members.each do |member|
        case member
        when Crystal::Arg
          if default = member.default_value
            values << (literal(default) || return nil)
          else
            values << nil
          end
        when Crystal::Def, Crystal::Annotation
          next
        else
          return nil # macro code may add members
        end
      end
      return nil if values.empty?
      flags ? flags_max(values) : plain_max(values)
    end

    # Implicit members count up from the previous value (0 first).
    private def plain_max(values : Array(UInt64?)) : UInt64?
      current = -1_i128
      max = 0_i128
      values.each do |value|
        current = value ? value.to_i128 : current + 1
        max = current if current > max
      end
      max <= UInt64::MAX ? max.to_u64 : nil
    end

    # @[Flags]: implicit members are 1, 2, 4…, and `All` ORs every bit.
    # A mix of implicit and explicit values isn't worth modelling.
    private def flags_max(values : Array(UInt64?)) : UInt64?
      if values.all?(Nil)
        values.size > 63 ? nil : (1_u64 << values.size) - 1
      elsif values.none?(Nil)
        values.reduce(0_u64) { |acc, v| acc | v.not_nil! }
      end
    end

    # Non-negative integer literal value (`3`, `0x10_u8`), else nil.
    private def literal(node : Crystal::ASTNode) : UInt64?
      return nil unless node.is_a?(Crystal::NumberLiteral)
      return nil if node.kind.float?
      node.value.delete('_').to_u64?(prefix: true)
    end
  end
end

Awesome::Guard.registered << Awesome::Guards::EnumBaseType
