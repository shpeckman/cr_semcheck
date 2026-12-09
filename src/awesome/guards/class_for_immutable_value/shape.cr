# Shape for ClassForImmutableValue — see guards/class_for_immutable_value.cr.
# Reads a class body and returns its typed fields in declaration order
# when the body proves the class is an immutable value; nil otherwise.
class Awesome::Guards::ClassForImmutableValue::Shape
  # Read-only field macros; any other macro call (`property`, `setter`,
  # `getter!`, `def_equals`…) may add mutation or unknown members.
  READERS = {"getter", "getter?"}

  def initialize(@decl : Crystal::ClassDef)
    @fields = {} of String => String # ivar name (no @) => type as written
    @assigned = [] of String         # ivars assigned in `initialize`
  end

  # {name, type} of every field, or nil when the class isn't provably
  # an immutable value.
  def fields : Array({String, String})?
    statements(@decl.body).each do |node|
      return nil unless accept?(node)
    end
    return nil if @fields.empty?
    return nil unless @assigned.all? { |name| @fields.has_key?(name) }
    @fields.to_a
  end

  private def statements(node : Crystal::ASTNode) : Array(Crystal::ASTNode)
    node.is_a?(Crystal::Expressions) ? node.expressions : [node]
  end

  # Whether one top-level body statement keeps the class immutable,
  # recording any field it declares.
  private def accept?(node : Crystal::ASTNode) : Bool
    case node
    when Crystal::Nop, Crystal::Annotation, Crystal::Alias,
         Crystal::ClassDef, Crystal::ModuleDef, Crystal::EnumDef
      true
    when Crystal::VisibilityModifier
      accept?(node.exp)
    when Crystal::Assign
      node.target.is_a?(Crystal::Path) # constants only
    when Crystal::TypeDeclaration
      field?(node)
    when Crystal::Call
      reader?(node)
    when Crystal::Def
      method?(node)
    else
      false # include/extend, class vars, macro code
    end
  end

  # `@x : T` (default value allowed).
  private def field?(node : Crystal::TypeDeclaration) : Bool
    var = node.var
    return false unless var.is_a?(Crystal::InstanceVar)
    add(var.name.lchop('@'), node.declared_type.to_s)
  end

  # `getter x : T` / `getter? x : T` without a lazy block.
  private def reader?(node : Crystal::Call) : Bool
    return false unless node.obj.nil? && READERS.includes?(node.name)
    return false if node.block || node.block_arg || node.args.empty?
    node.args.all? do |arg|
      arg.is_a?(Crystal::TypeDeclaration) &&
        (var = arg.var).is_a?(Crystal::Var) &&
        add(var.name, arg.declared_type.to_s)
    end
  end

  # A def keeps the class immutable unless it assigns an ivar outside
  # `initialize` or is a finalizer (a struct can't have one).
  private def method?(node : Crystal::Def) : Bool
    return false if node.receiver || node.name == "finalize"
    assigned = IvarAssigns.new.names(node)
    if node.name == "initialize"
      # `def initialize(@x : T)` parses as an arg `x : T` plus a body
      # statement `@x = x`: that pair declares the field.
      typed = node.args.compact_map { |a| a.restriction.try { |r| {a.name, r.to_s} } }.to_h
      statements(node.body).each do |stmt|
        next unless stmt.is_a?(Crystal::Assign)
        target, value = stmt.target, stmt.value
        next unless target.is_a?(Crystal::InstanceVar) && value.is_a?(Crystal::Var)
        name = target.name.lchop('@')
        next unless name == value.name && (type = typed[name]?)
        return false unless add(name, type)
      end
      @assigned.concat(assigned)
      true
    else
      assigned.empty?
    end
  end

  # Records a field; false when it conflicts with an earlier declaration.
  private def add(name : String, type : String) : Bool
    if existing = @fields[name]?
      existing == type
    else
      @fields[name] = type
      true
    end
  end
end
