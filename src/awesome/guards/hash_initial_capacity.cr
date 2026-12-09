# HashInitialCapacity — an empty Hash filled with a known count of
# entries right after it is created.
#
# Rust's `HashMap::with_capacity`: a Hash created empty starts with no
# buffer and doubles as it grows — eight entries, then 16, 32… — each
# step reallocating and rehashing everything inserted so far. When the
# loop that fills it says up front how many entries are coming,
# `Hash(K, V).new(initial_capacity: n)` allocates once.
#
# The shape is matched strictly: the creation (`h = {} of K => V` or
# `h = Hash(K, V).new`) is immediately followed by `xs.each`,
# `xs.each_with_index`, `n.times` or a literal `(a...b).each` whose
# block stores into the hash exactly once, unconditionally, as a
# top-level statement. `||=`, conditional stores, `next`/`break` and
# extra stores make the entry count unknown and skip the loop. Literal
# counts under 8 are skipped (Hash ignores capacities below 8).
#
# `to_h`/`index_by` are not suggested: they don't pre-size either.
#
# Psycho level: growth is already amortized, so the win is a few
# reallocations, and the fix is wordier than the literal.
class Awesome::Guards::HashInitialCapacity < Awesome::Guard
  KIND              = "speed"
  LEVEL             = "psycho" # small win, wordier code
  SHORT_DESCRIPTION = <<-TEXT
    Checks for an empty Hash that the very next loop fills with one
    entry per iteration of a known count (`xs.each`, `n.times`). The
    Hash grows by doubling and rehashing; `Hash(K, V).new(initial_capacity: n)`
    allocates once. Fires only when the loop stores exactly once,
    unconditionally, per iteration.
  TEXT

  GOOD_EXAMPLE = <<-CODE
    index = Hash(String, User).new(initial_capacity: users.size)
    users.each do |user|
      index[user.name] = user
    end
  CODE

  BAD_EXAMPLE = <<-CODE
    index = {} of String => User   # grows 8 → 16 → 32 … rehashing
    users.each do |user|
      index[user.name] = user
    end
  CODE

  # Loop calls whose iteration count is the receiver's size.
  SIZED_LOOPS = {"each", "each_with_index"}

  # Hash ignores an initial capacity below this.
  MIN_CAPACITY = 8

  def test(source : Awesome::Source, config : Awesome::GuardConfig) : Array(Awesome::Issue)
    visitor = Visitor.new(source)
    source.ast.try &.accept(visitor)
    visitor.issues
  end

  private class Visitor < Crystal::Visitor
    getter issues = [] of Awesome::Issue

    def initialize(@source : Awesome::Source)
    end

    def visit(node : Crystal::Expressions)
      node.expressions.each_cons_pair do |creation, loop|
        check(creation, loop)
      end
      true
    end

    # Fallback: redefining `visit` in a subclass replaces the base
    # class's overloads, so re-enable traversal for everything else.
    def visit(node : Crystal::ASTNode)
      true
    end

    private def check(creation : Crystal::ASTNode, loop : Crystal::ASTNode) : Nil
      return unless creation.is_a?(Crystal::Assign) && loop.is_a?(Crystal::Call)
      target = creation.target
      return unless target.is_a?(Crystal::Var) || target.is_a?(Crystal::InstanceVar)
      types = empty_hash_types(creation.value) || return
      block = loop.block || return
      capacity = capacity_of(loop) || return
      return unless single_store?(block.body, target.to_s)

      @issues << Awesome::Issue.new(
        @source.path,
        "HashInitialCapacity",
        "`#{target.to_s}` starts empty and `#{"#{loop.obj}.#{loop.name}"}` fills it with one entry per iteration — it grows by doubling and rehashing; `Hash(#{types[0]}, #{types[1]}).new(initial_capacity: #{capacity})` allocates once",
        creation.location,
        @source.excerpt_at(creation.location.try(&.line_number) || 0)
      )
    end

    # {K, V} as written when *node* creates an empty Hash with no
    # default block or capacity: `{} of K => V` or `Hash(K, V).new`.
    private def empty_hash_types(node : Crystal::ASTNode) : {String, String}?
      case node
      when Crystal::HashLiteral
        return nil unless node.entries.empty? && node.name.nil?
        node.of.try { |of| {of.key.to_s, of.value.to_s} }
      when Crystal::Call
        return nil unless node.name == "new" && node.args.empty? &&
                          node.named_args.nil? && node.block.nil? && node.block_arg.nil?
        generic = node.obj
        return nil unless generic.is_a?(Crystal::Generic) && generic.name.to_s == "Hash" &&
                          generic.type_vars.size == 2
        {generic.type_vars[0].to_s, generic.type_vars[1].to_s}
      end
    end

    # The loop's iteration count as source text, or nil when it isn't
    # known up front (or is a literal below Hash's minimum capacity).
    private def capacity_of(loop : Crystal::Call) : String?
      return nil unless loop.args.empty? && loop.named_args.nil?
      recv = loop.obj || return
      # `(0...n).each` parses as a parenthesized Expressions node.
      if recv.is_a?(Crystal::Expressions) && recv.expressions.size == 1
        recv = recv.expressions.first
      end
      if SIZED_LOOPS.includes?(loop.name)
        return range_size(recv) if recv.is_a?(Crystal::RangeLiteral)
        "#{recv}.size" if simple?(recv)
      elsif loop.name == "times"
        if recv.is_a?(Crystal::NumberLiteral)
          count = recv.value.delete('_').to_i64?
          count.to_s if count && count >= MIN_CAPACITY
        elsif simple?(recv)
          recv.to_s
        end
      end
    end

    # Element count of an integer-literal range, when it reaches the
    # minimum capacity.
    private def range_size(range : Crystal::RangeLiteral) : String?
      from, to = range.from, range.to
      return nil unless from.is_a?(Crystal::NumberLiteral) && to.is_a?(Crystal::NumberLiteral)
      a = from.value.delete('_').to_i64? || return nil
      b = to.value.delete('_').to_i64? || return nil
      count = range.exclusive? ? b - a : b - a + 1
      count.to_s if count >= MIN_CAPACITY
    end

    # Receivers cheap and side-effect-free enough to call `.size` on:
    # a local, an ivar or an argument-less call chain.
    private def simple?(node : Crystal::ASTNode) : Bool
      case node
      when Crystal::Var, Crystal::InstanceVar then true
      when Crystal::Call
        node.args.empty? && node.named_args.nil? && node.block.nil? &&
          node.block_arg.nil? && (node.obj.nil? || simple?(node.obj.not_nil!))
      else false
      end
    end

    # Whether the block body stores into *hash* exactly once, as an
    # unconditional top-level statement, with no early exit.
    private def single_store?(body : Crystal::ASTNode, hash : String) : Bool
      statements = body.is_a?(Crystal::Expressions) ? body.expressions : [body]
      top = statements.count { |s| store?(s, hash) }
      top == 1 && StoreCount.new(hash).count(body) == 1
    end

    private def store?(node : Crystal::ASTNode, hash : String) : Bool
      node.is_a?(Crystal::Call) && node.name == "[]=" && node.obj.to_s == hash
    end
  end
end

Awesome::Guard.registered << Awesome::Guards::HashInitialCapacity
