require "./spec_helper"

# docs/guards/<guard>.md mirrors each guard's GOOD_EXAMPLE / BAD_EXAMPLE
# (the constants are the source of truth, shown by `awesome doc`), and
# the README guard table mirrors its KIND and LEVEL. The examples must
# also behave as documented: Good stays clean, Bad fires.

# Bad examples that can't fire on their own, with the reason.
private NEEDS_CONTEXT = {
  "CliStdoutEpipe"      => "a binary entry point only fires via shard.yml `binaries:`",
  "GodClass"            => "the class body is elided (`# ...`)",
  "HardcodedDependency" => "the seam's implementations live elsewhere in the project",
}

private DOCS_DIR = File.expand_path("../docs/guards", __DIR__)
private README   = File.read(File.expand_path("../README.md", __DIR__))

# Returns the first ```crystal block under each "Good" / "Bad" label.
private def doc_examples(path : String) : Hash(String, String)
  examples = {} of String => String
  label = nil.as(String?)
  block = nil.as(Array(String)?)
  File.each_line(path) do |line|
    if lines = block
      if line.starts_with?("```")
        examples[label.not_nil!] ||= lines.join('\n')
        block = nil
      else
        lines << line
      end
    elsif line.starts_with?("Good")
      label = "Good"
    elsif line.starts_with?("Bad")
      label = "Bad"
    elsif line.starts_with?("## ")
      label = nil
    elsif label && line.starts_with?("```crystal")
      block = [] of String
    end
  end
  examples
end

# Strips the heredoc's common indentation and trailing blanks.
private def dedent(code : String) : String
  lines = code.lines.map(&.rstrip)
  indent = lines.reject(&.empty?).min_of? { |l| l.size - l.lstrip.size } || 0
  lines.map { |l| l[Math.min(indent, l.size)..] }.join('\n').strip('\n')
end

private def issue_count(guard : Awesome::Guard.class, code : String) : Int32
  source = Awesome::Source.new("(doc)", code)
  config = Awesome::GuardConfig.new(nil)
  guard.new.test(source, config).size + guard.new.test_project([source], config).size
end

describe "docs/guards" do
  Awesome::Guard.all.each do |guard|
    path = File.join(DOCS_DIR, "#{guard.name.underscore}.md")

    describe guard.name do
      it "has a page whose examples mirror the guard's constants" do
        File.exists?(path).should be_true
        examples = doc_examples(path)
        examples["Good"]?.should eq(dedent(guard.good_example))
        examples["Bad"]?.should eq(dedent(guard.bad_example))
      end

      it "has a README row with its kind, level and page" do
        row = /^\|\s*#{guard.name}\s*\|\s*#{guard.kind}\s*\|\s*#{guard.level}\s*\|/m
        README.matches?(row).should be_true
        README.includes?("(docs/guards/#{guard.name.underscore}.md)").should be_true
      end

      it "stays clean on the Good example" do
        issue_count(guard, guard.good_example).should eq(0)
      end

      unless NEEDS_CONTEXT.has_key?(guard.name)
        it "fires on the Bad example" do
          issue_count(guard, guard.bad_example).should be > 0
        end
      end
    end
  end
end
