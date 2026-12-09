# FlagUses for BoolFlagParameter — see guards/bool_flag_parameter.cr.
# Counts how a def body reads one parameter: every read, and the reads
# that decide control flow (an `if`/`unless`/`while`/`until`/`case`
# condition, a ternary, or an operand of `&&`/`||`/`!`). A parameter
# that is read but never branched on is data passed along, not a flag.
class Awesome::Guards::BoolFlagParameter::FlagUses < Crystal::Visitor
  getter reads = 0
  getter branches = 0

  def initialize(@name : String)
    @in_condition = 0
  end

  # Whether the body reads the parameter only as a value — at least
  # one read, none of them deciding a branch.
  def data_only?(body : Crystal::ASTNode) : Bool
    body.accept(self)
    @reads > 0 && @branches == 0
  end

  def visit(node : Crystal::Var)
    if node.name == @name
      @reads += 1
      @branches += 1 if @in_condition > 0
    end
    false
  end

  def visit(node : Crystal::If | Crystal::Unless)
    condition(node.cond)
    node.then.accept(self)
    node.else.accept(self)
    false
  end

  def visit(node : Crystal::While | Crystal::Until)
    condition(node.cond)
    node.body.accept(self)
    false
  end

  def visit(node : Crystal::Case)
    node.cond.try { |cond| condition(cond) }
    node.whens.each do |w|
      w.conds.each { |cond| condition(cond) }
      w.body.accept(self)
    end
    node.else.try &.accept(self)
    false
  end

  def visit(node : Crystal::And | Crystal::Or | Crystal::Not)
    @in_condition += 1
    node.accept_children(self)
    @in_condition -= 1
    false
  end

  # Fallback: redefining `visit` in a subclass replaces the base
  # class's overloads, so re-enable traversal for everything else.
  def visit(node : Crystal::ASTNode)
    true
  end

  private def condition(node : Crystal::ASTNode) : Nil
    @in_condition += 1
    node.accept(self)
    @in_condition -= 1
  end
end
