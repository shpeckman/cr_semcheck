require "./spec_helper"

describe Awesome::Guards::ClassForImmutableValue do
  it "flags a small class with read-only fields" do
    issues = guard_project_issues(Awesome::Guards::ClassForImmutableValue, [<<-CODE])
      class Point
        getter x : Float64
        getter y : Float64

        def initialize(@x, @y)
        end

        def length
          Math.sqrt(x * x + y * y)
        end
      end
      CODE
    issues.size.should eq(1)
    issues[0].message.should contain("class Point")
    issues[0].message.should contain("16 bytes")
    issues[0].message.should contain("Point?")
  end

  it "accepts typed initialize ivars and reference fields" do
    issues = guard_project_issues(Awesome::Guards::ClassForImmutableValue, [<<-CODE])
      class Label
        def initialize(@text : String, @tags : Array(String))
        end
      end
      CODE
    issues.size.should eq(1)
    issues[0].message.should contain("text : String, tags : Array(String)")
  end

  it "pads fields in declaration order" do
    issues = guard_project_issues(Awesome::Guards::ClassForImmutableValue, [<<-CODE])
      class Rec
        getter a : Bool
        getter b : Int64
        getter c : Bool

        def initialize(@a, @b, @c)
        end
      end
      CODE
    issues[0].message.should contain("24 bytes")
  end

  it "skips classes over max_bytes" do
    code = <<-CODE
      class Big
        getter a : Int64
        getter b : Int64
        getter c : Int64
        getter d : Int64
        getter e : Int64

        def initialize(@a, @b, @c, @d, @e)
        end
      end
      CODE
    guard_project_issues(Awesome::Guards::ClassForImmutableValue, [code]).should be_empty
    guard_project_issues(Awesome::Guards::ClassForImmutableValue, [code],
      "ClassForImmutableValue:\n  max_bytes: 40\n").size.should eq(1)
  end

  it "skips mutable classes" do
    guard_project_issues(Awesome::Guards::ClassForImmutableValue, [<<-CODE]).should be_empty
      class A
        property x : Int32

        def initialize(@x)
        end
      end

      class B
        getter x : Int32 = 0

        def bump
          @x += 1
        end
      end

      class C
        getter! x : Int32
      end

      class D
        @@count = 0
        getter x : Int32

        def initialize(@x)
        end
      end
      CODE
  end

  it "skips classes with parents, subclasses, mixins or type vars" do
    guard_project_issues(Awesome::Guards::ClassForImmutableValue, [<<-CODE]).should be_empty
      class Base
        getter x : Int32

        def initialize(@x)
        end
      end

      class Derived < Base
      end

      class Mixed
        include Comparable(Mixed)
        getter x : Int32

        def initialize(@x)
        end
      end

      class Box(T)
        getter x : Int32

        def initialize(@x)
        end
      end

      abstract class Shape
        getter x : Int32

        def initialize(@x)
        end
      end
      CODE
  end

  it "skips classes reopened in another file" do
    guard_project_issues(Awesome::Guards::ClassForImmutableValue, [<<-A, <<-B]).should be_empty
      class Point
        getter x : Int32

        def initialize(@x)
        end
      end
      A
      class Point
        def move
          @x = 0
        end
      end
      B
  end

  it "skips fields of unknown size, self-reference and untyped ivars" do
    guard_project_issues(Awesome::Guards::ClassForImmutableValue, [<<-CODE]).should be_empty
      class Node
        getter next_node : Node?

        def initialize(@next_node)
        end
      end

      class User
        getter account : Account

        def initialize(@account)
        end
      end

      class Untyped
        def initialize(@x)
        end
      end
      CODE
  end

  it "skips classes with a finalizer or lazy getter" do
    guard_project_issues(Awesome::Guards::ClassForImmutableValue, [<<-CODE]).should be_empty
      class Handle
        getter fd : Int32

        def initialize(@fd)
        end

        def finalize
        end
      end

      class Lazy
        getter x : Int32 { 42 }
      end
      CODE
  end
end
