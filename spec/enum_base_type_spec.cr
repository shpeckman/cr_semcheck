require "./spec_helper"

describe Awesome::Guards::EnumBaseType do
  it "flags an enum of implicit values that fits in UInt8" do
    issues = guard_issues(Awesome::Guards::EnumBaseType, <<-CODE)
      enum Color
        Red
        Green
        Blue
      end
    CODE
    issues.size.should eq(1)
    issues[0].message.should contain("up to 2")
    issues[0].message.should contain("enum Color : UInt8")
  end

  it "suggests UInt16 when the largest literal exceeds 255" do
    issues = guard_issues(Awesome::Guards::EnumBaseType, <<-CODE)
      enum Limit
        Small = 10
        Large = 1000
      end
    CODE
    issues.size.should eq(1)
    issues[0].message.should contain("enum Limit : UInt16")
  end

  it "counts implicit values up from an explicit one" do
    issues = guard_issues(Awesome::Guards::EnumBaseType, <<-CODE)
      enum Code
        A = 254
        B
        C
      end
    CODE
    issues[0].message.should contain("up to 256")
    issues[0].message.should contain("UInt16")
  end

  it "models @[Flags] implicit values as bits, All included" do
    issues = guard_issues(Awesome::Guards::EnumBaseType, <<-CODE)
      @[Flags]
      enum Perm
        Read
        Write
        Exec
      end
    CODE
    issues[0].message.should contain("up to 7")
  end

  it "ORs explicit @[Flags] values" do
    issues = guard_issues(Awesome::Guards::EnumBaseType, <<-CODE)
      @[Flags]
      enum Perm
        Read  = 0x100
        Write = 0x200
      end
    CODE
    issues[0].message.should contain("up to 768")
  end

  it "skips enums that already name a base type" do
    guard_issues(Awesome::Guards::EnumBaseType, <<-CODE).should be_empty
      enum Color : UInt8
        Red
      end
    CODE
  end

  it "skips enums inside a lib (C ABI width)" do
    guard_issues(Awesome::Guards::EnumBaseType, <<-CODE).should be_empty
      lib LibX
        enum Mode
          A
          B
        end
      end
    CODE
  end

  it "skips negative, computed or too-large values" do
    guard_issues(Awesome::Guards::EnumBaseType, <<-CODE).should be_empty
      enum Neg
        A = -1
      end

      enum Computed
        A = 1 << 3
      end

      enum Big
        A = 70000
      end
    CODE
  end

  it "skips @[Flags] enums mixing implicit and explicit values" do
    guard_issues(Awesome::Guards::EnumBaseType, <<-CODE).should be_empty
      @[Flags]
      enum Perm
        Read
        Write = 4
      end
    CODE
  end

  it "skips enums with macro-generated members" do
    guard_issues(Awesome::Guards::EnumBaseType, <<-CODE).should be_empty
      enum Gen
        A
        {% for n in %w(B C) %}
          {{n.id}}
        {% end %}
      end
    CODE
  end

  it "ignores methods inside the enum" do
    issues = guard_issues(Awesome::Guards::EnumBaseType, <<-CODE)
      enum Status
        Ok
        Failed

        def ok?
          self == Ok
        end
      end
    CODE
    issues.size.should eq(1)
  end
end
