# IvarAssigns for ClassForImmutableValue — see guards/class_for_immutable_value.cr.
# Collects the names (without `@`) of instance variables a method body
# assigns: `@x = v`, `@x += v`, `@a, @b = …`.
class Awesome::Guards::ClassForImmutableValue::IvarAssigns < Crystal::Visitor
  def initialize
    @names = [] of String
  end

  def names(node : Crystal::Def) : Array(String)
    node.body.accept(self)
    @names
  end

  def visit(node : Crystal::Assign)
    record(node.target)
    true
  end

  def visit(node : Crystal::OpAssign)
    record(node.target)
    true
  end

  def visit(node : Crystal::MultiAssign)
    node.targets.each { |target| record(target) }
    true
  end

  # Fallback: redefining `visit` in a subclass replaces the base
  # class's overloads, so re-enable traversal for everything else.
  def visit(node : Crystal::ASTNode)
    true
  end

  private def record(target : Crystal::ASTNode) : Nil
    @names << target.name.lchop('@') if target.is_a?(Crystal::InstanceVar)
  end
end
