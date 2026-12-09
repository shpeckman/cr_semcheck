require "./spec_helper"

describe Awesome::Guards::HashInitialCapacity do
  it "flags an empty literal filled once per element by each" do
    issues = guard_issues(Awesome::Guards::HashInitialCapacity, <<-CODE)
      def f(users)
        index = {} of String => Int32
        users.each do |u|
          index[u] = 1
        end
      end
    CODE
    issues.size.should eq(1)
    issues[0].message.should contain("Hash(String, Int32).new(initial_capacity: users.size)")
  end

  it "flags Hash(K, V).new filled by n.times" do
    issues = guard_issues(Awesome::Guards::HashInitialCapacity, <<-CODE)
      def f(n)
        table = Hash(Int32, Int32).new
        n.times { |i| table[i] = i }
      end
    CODE
    issues.size.should eq(1)
    issues[0].message.should contain("initial_capacity: n)")
  end

  it "flags an ivar filled by each_with_index" do
    issues = guard_issues(Awesome::Guards::HashInitialCapacity, <<-CODE)
      class A
        def initialize(names : Array(String))
          @pos = {} of String => Int32
          names.each_with_index { |name, i| @pos[name] = i }
        end
      end
    CODE
    issues.size.should eq(1)
    issues[0].message.should contain("initial_capacity: names.size")
  end

  it "computes the size of a literal range" do
    issues = guard_issues(Awesome::Guards::HashInitialCapacity, <<-CODE)
      h = {} of Int32 => Int32
      (0...100).each { |i| h[i] = i }
    CODE
    issues[0].message.should contain("initial_capacity: 100")
  end

  it "skips literal counts below Hash's minimum capacity" do
    guard_issues(Awesome::Guards::HashInitialCapacity, <<-CODE).should be_empty
      h = {} of Int32 => Int32
      3.times { |i| h[i] = i }
      g = {} of Int32 => Int32
      (1..7).each { |i| g[i] = i }
    CODE
  end

  it "skips conditional stores, early exits and ||=" do
    guard_issues(Awesome::Guards::HashInitialCapacity, <<-CODE).should be_empty
      def f(xs)
        a = {} of String => Int32
        xs.each { |x| a[x] = 1 if x }

        b = {} of String => Int32
        xs.each do |x|
          next if x.empty?
          b[x] = 1
        end

        c = {} of String => Int32
        xs.each { |x| c[x] ||= 1 }
      end
    CODE
  end

  it "skips loops storing more than once per iteration" do
    guard_issues(Awesome::Guards::HashInitialCapacity, <<-CODE).should be_empty
      def f(xs)
        h = {} of String => Int32
        xs.each do |x|
          h[x] = 1
          h[x + "!"] = 2
        end
      end
    CODE
  end

  it "skips a hash with a default block or capacity, or a non-adjacent loop" do
    guard_issues(Awesome::Guards::HashInitialCapacity, <<-CODE).should be_empty
      def f(xs)
        a = Hash(String, Int32).new { |h, k| h[k] = 0 }
        xs.each { |x| a[x] = 1 }

        b = Hash(String, Int32).new(initial_capacity: xs.size)
        xs.each { |x| b[x] = 1 }

        c = {} of String => Int32
        puts "filling"
        xs.each { |x| c[x] = 1 }
      end
    CODE
  end

  it "skips receivers with arguments or blocks" do
    guard_issues(Awesome::Guards::HashInitialCapacity, <<-CODE).should be_empty
      def f(xs)
        h = {} of String => Int32
        xs.select(&.empty?).each { |x| h[x] = 1 }
        g = {} of String => Int32
        fetch(10).each { |x| g[x] = 1 }
      end
    CODE
  end
end
