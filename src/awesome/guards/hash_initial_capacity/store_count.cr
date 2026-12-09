# StoreCount for HashInitialCapacity — see guards/hash_initial_capacity.cr.
# Counts `hash[k] = v` stores (and `hash[k] ||= v` and other op
# assigns) anywhere in a tree; any `next`/`break`/`return` makes the
# count unknown (reported as -1).
class Awesome::Guards::HashInitialCapacity::StoreCount < Crystal::Visitor
  def initialize(@hash : String)
    @count = 0
    @exit = false
  end

  def count(node : Crystal::ASTNode) : Int32
    node.accept(self)
    @exit ? -1 : @count
  end

  def visit(node : Crystal::Call)
    @count += 1 if node.name == "[]=" && node.obj.to_s == @hash
    true
  end

  def visit(node : Crystal::OpAssign)
    target = node.target
    @count += 2 if target.is_a?(Crystal::Call) && target.name == "[]" && target.obj.to_s == @hash
    true
  end

  def visit(node : Crystal::Next | Crystal::Break | Crystal::Return)
    @exit = true
    false
  end

  # Fallback: redefining `visit` in a subclass replaces the base
  # class's overloads, so re-enable traversal for everything else.
  def visit(node : Crystal::ASTNode)
    true
  end
end
