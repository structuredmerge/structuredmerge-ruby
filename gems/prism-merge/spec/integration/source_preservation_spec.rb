# frozen_string_literal: true

require "prism/merge"

RSpec.describe Prism::Merge::SmartMerger do
  def merge(template, destination, **options)
    options = {add_template_only_nodes: true}.merge(options)
    merged = described_class.new(template, destination, **options).merge
    expect(Prism.parse(merged)).to be_success, "invalid Ruby:\n#{merged}"
    again = described_class.new(template, merged, **options).merge
    expect(again).to eq(merged), "not idempotent:\n#{merged}\n---\n#{again}"
    merged
  end

  describe "the data after __END__" do
    let(:destination) { "a 1\n\n__END__\nkeep # me\n\n  it's data\n" }

    it "survives when only the destination has it" do
      expect(merge("a 1\nb 1\n", destination)).to end_with("\n__END__\nkeep # me\n\n  it's data\n")
      expect(merge("a 1\n", destination, preference: :template)).to end_with("\n__END__\nkeep # me\n\n  it's data\n")
    end

    it "is dropped with other destination-only content when asked" do
      expect(merge("a 1\n", destination, remove_template_missing_nodes: true)).not_to include("__END__")
    end

    it "follows the preference when both sides have it" do
      template = "a 1\n__END__\nours\n"

      expect(merge(template, destination)).to include("it's data").and(satisfy { |merged| !merged.include?("ours") })
      expect(merge(template, destination, preference: :template)).to eq("a 1\n\n__END__\nours\n")
    end

    it "is added from the template only with template-only nodes" do
      template = "a 1\n__END__\nours\n"

      expect(merge(template, "a 1\n")).to eq("a 1\n__END__\nours\n")
      expect(merge(template, "a 1\n", add_template_only_nodes: false)).to eq("a 1\n")
    end

    it "survives in a file with only comments" do
      expect(merge("# a\n", "# a\n__END__\nkeep\n")).to eq("# a\n__END__\nkeep\n")
    end

    it "is not confused by __END__ in a heredoc" do
      source = "a <<~X\n  __END__\nX\nb 1\n"

      expect(merge(source, source)).to eq(source)
    end
  end

  describe "a class or module body with its own rescue or ensure" do
    let(:template) { "class A\n  a 1\nrescue E\n  b 1\nend\n" }
    let(:destination) { "class A\n  a 1\nrescue E\n  b 2\nend\n" }

    it "keeps the preferred body" do
      expect(merge(template, destination)).to eq(destination)
      expect(merge(template, destination, preference: :template)).to eq(template)
      expect(merge("class A\n  a 1\nend\n", destination)).to eq(destination)
    end

    it "does so for modules, singleton classes and ensure" do
      source = "module A\n  class << self\n    a 1\n  ensure\n    b 1\n  end\nensure\n  c 1\nend\n"

      expect(merge(source, source)).to eq(source)
    end
  end

  describe "a class body with only comments" do
    it "keeps the comments" do
      source = "class A\n  # keep\n\n  # me\nend\n"

      expect(merge("class A\nend\n", source)).to eq(source)
      expect(merge(source, source)).to eq(source)
      expect(merge("class A\nend\n", source, preference: :template)).to eq(source)
    end

    it "keeps them next to what the template adds" do
      merged = merge("class A\n  def a = 1\nend\n", "class A\n  # keep\nend\n")

      expect(merged).to include("  # keep\n").and(include("  def a = 1\n"))
    end
  end

  describe "headers over several lines" do
    it "keeps every line of a call's arguments" do
      expect(merge("foo(\n  1\n) do\n  a 1\nend\n", "foo(\n  1\n) do\n  b 1\nend\n"))
        .to eq("foo(\n  1\n) do\n  a 1\n  b 1\nend\n")
    end

    it "keeps a chained call" do
      expect(merge("a\n  .b do\n    c 1\n  end\n", "a\n  .b do\n    d 1\n  end\n"))
        .to eq("a\n  .b do\n    c 1\n    d 1\n  end\n")
    end

    it "takes a superclass on its own line from the preferred side" do
      template = "class A <\n    B\n  def a = 1\nend\n"
      destination = "class A <\n    C\n  def c = 1\nend\n"

      expect(merge(template, destination)).to eq("class A <\n    C\n  def a = 1\n  def c = 1\nend\n")
      expect(merge(template, destination, preference: :template))
        .to eq("class A <\n    B\n  def a = 1\n  def c = 1\nend\n")
    end

    it "keeps a superclass that is itself a block" do
      source = "class A < Struct.new(:a) do\n  def b = 1\nend\n\n  def c = 1\nend\n"

      expect(merge(source, source)).to eq(source)
    end

    it "keeps block parameters over several lines and a first statement on the header line" do
      expect(merge("a do |b,\n      c|\n  x 1\nend\n", "a do |b,\n      c|\n  y 1\nend\n"))
        .to eq("a do |b,\n      c|\n  x 1\n  y 1\nend\n")
      expect(merge("foo(\n  1) do a 1\nend\n", "foo(\n  1) do b 1\nend\n")).to include("foo(\n  1) do")
    end

    it "keeps a heredoc argument" do
      destination = "foo(<<~X) do\n  text\nX\n  b 1\nend\n"

      expect(merge("foo(<<~X) do\n  text\nX\n  a 1\nend\n", destination)).to eq(destination)
    end
  end

  describe "bodies that do not parse on their own" do
    it "merges blocks with next, break and redo" do
      %w[next break redo].each do |jump|
        expect(merge("a do |x|\n  #{jump} if x\n  b 1\nend\n", "a do |x|\n  #{jump} if x\n  c 1\nend\n"))
          .to eq("a do |x|\n  #{jump} if x\n  b 1\n  c 1\nend\n")
      end
    end

    it "keeps the preferred clause when it has retry" do
      source = "begin\n  a 1\nrescue E\n  b 1\n  retry\nend\n"

      expect(merge(source, source)).to eq(source)
    end

    it "still rejects a file with a stray jump" do
      expect { described_class.new("next\n", "a 1\n").merge }.to raise_error(Prism::Merge::TemplateParseError)
    end
  end

  describe "=begin comments" do
    let(:ours) { "=begin\nours\n\nmore\n=end\nb 1\n" }
    let(:theirs) { "=begin\ntheirs\n=end\nb 1\n" }

    it "keeps every line, from either side" do
      expect(merge(ours, theirs)).to eq(theirs)
      expect(merge(ours, theirs, preference: :template)).to eq(ours)
      expect(merge("a 1\n#{ours}", "a 1\n")).to eq("a 1\n#{ours}")
      expect(merge("b 1\n", theirs, preference: :template)).to eq(theirs)
    end

    it "keeps them inside a body and after the last statement" do
      source = "class A\n=begin\ndoc\n=end\n  def a = 1\nend\n=begin\ntail\n=end\n"

      expect(merge(source, source)).to eq(source)
      expect(merge(source, source, preference: :template)).to eq(source)
    end

    it "keeps two of them with shared lines" do
      source = "=begin\nsame\none\n=end\na 1\n=begin\nsame\ntwo\n=end\nb 1\n"

      expect(merge(source, source)).to eq(source)
      expect(merge(source, source, preference: :template)).to eq(source)
      expect(merge(source, "z 1\n")).to include(source)
    end

    it "keeps the comments of a removed statement" do
      expect(merge("a 1\n", "a 1\n#{theirs}", remove_template_missing_nodes: true)).to include("=begin\ntheirs\n=end\n")
    end
  end

  describe "destructured parameters" do
    it "matches methods by their destructuring" do
      template = "def a((b, c), d, (e, *f)) = 1\n"
      destination = "def a((b, c), d, (e, *f)) = 2\n"

      expect(merge(template, destination)).to eq(destination)
      expect(merge(template, destination, preference: :template)).to eq(template)
    end
  end

  describe "a file with only comments, merged with code" do
    let(:comments) { "# keep\n\n# me\n\n# too\n" }

    it "keeps every block once" do
      expect(merge("", comments)).to eq(comments)
      expect(merge("x 1\n", comments)).to eq("x 1\n#{comments}")
      expect(merge(comments, "x 1\n")).to eq("#{comments}x 1\n")
    end
  end

  describe "two files with only comments" do
    it "keeps blocks apart" do
      expect(merge("# Head\n\n# t1\n", "# t1\n")).to eq("# Head\n\n# t1\n")
    end

    it "keeps =begin comments whole" do
      theirs = "=begin\nm2\n\nn\n=end\n"
      expect(merge("# tail\n", theirs)).to eq("# tail\n\n#{theirs}")
      expect(merge(theirs, theirs)).to eq(theirs)
      expect(merge("=begin\nm1\n=end\n", theirs)).to include(theirs)
      expect(merge("# tail\n#{theirs}", "# tail\n#{theirs}")).to eq("# tail\n#{theirs}")
    end
  end

  describe "a comment that starts with the template's text" do
    it "is kept whole" do
      expect(merge("# A\ndef a = 1\n", "# A\n# B\ndef a = 2\n")).to eq("# A\n# B\ndef a = 2\n")
    end

    it "loses only repeats" do
      expect(merge("# A\ndef a = 1\n", "# A\n# A\n# A\n# B\ndef a = 2\n")).to eq("# A\n# B\ndef a = 2\n")
    end
  end

  describe "comments above the first statement of a begin body" do
    it "are kept" do
      source = "begin\n  # one\n\n  # two\n  a 1\nrescue E\n  b 1\nend\n"

      expect(merge(source, source)).to eq(source)
      expect(merge(source, source, preference: :template)).to eq(source)
      expect(merge(source.sub("a 1", "a 2"), source)).to include("  # one\n\n  # two\n")
    end
  end

  describe "two methods documented alike" do
    let(:methods) do
      "# A.\n# @return [void]\ndef a\n  1\nend\n\n# @return [void]\ndef b\n  2\nend\n\n# @return [void]\nc 1\n"
    end

    it "keep a comment each" do
      %i[template destination].each do |preference|
        expect(merge(methods, methods, preference: preference)).to eq(methods)
        expect(merge(methods, "z 1\n", preference: preference)).to include(methods)
        expect(merge("z 1\n", methods, preference: preference)).to include(methods)
      end
    end
  end

  describe "an example added to a comment below another comment" do
    it "goes after it" do
      template = "# @example T\n#   foo\nclass B\nend\n"
      expect(merge(template, "c 1\n# f2\n\n# g0\nclass B\n  a 1\nend\n"))
        .to eq("c 1\n# f2\n\n# g0\n# @example T\n#   foo\nclass B\n  a 1\nend\n")
    end
  end

  describe "operator assignments to a call or an index" do
    it "are matched by what they assign" do
      expect(merge("a.b ||= 1\nh[:a] += 1\nh[:c] = 1\n", "h[:a] += 2\na.c ||= 2\na.b ||= 2\n"))
        .to eq("h[:a] += 2\na.c ||= 2\na.b ||= 2\nh[:c] = 1\n")
    end
  end

  describe "comments both files have for the same place" do
    it "are those of the preferred file, whatever they say" do
      {"# ours\n" => "# mine\n", "# ours\n# too\n" => "# mine\n", "# mine\n" => "# mine\n# more\n"}.each do |ours, mine|
        ["%sa 1\n", "a 1\n%s", "a do\n  b 1\nend\n%s"].each do |source|
          template = format(source, ours)
          destination = format(source, mine)
          expect(merge(template, destination, preference: :template)).to eq(template)
          expect(merge(template, destination, preference: :destination)).to eq(destination)
        end
      end
    end

    it "are those of the preferred file when the destination has only comments" do
      expect(merge("a 1\n# ours\n", "# mine\n\n# more\n", preference: :template)).to eq("a 1\n# ours\n")
      expect(merge("a 1\n# ours\n", "# mine\n", preference: :destination)).to eq("a 1\n# ours\n# mine\n")
    end

    it "are kept when only one file has them" do
      %i[template destination].each do |preference|
        expect(merge("a 1\n", "a 1\n# mine\n", preference: preference)).to eq("a 1\n# mine\n")
        expect(merge("a 1\n", "# mine\n", preference: preference)).to eq("a 1\n# mine\n")
      end
    end

    it "never replace a frozen block" do
      frozen = "# prism-merge:freeze\n# mine\n# prism-merge:unfreeze\n"
      expect(merge("a 1\n# ours\n", frozen, preference: :template)).to include(frozen)
    end
  end

  describe "a comment of the destination above an added statement" do
    it "stays apart from the comment of that statement" do
      expect(merge("a 1\n# ours\nb 1\n", "a 1\n# mine\n", preference: :template))
        .to eq("a 1\n# mine\n\n# ours\nb 1\n")
    end
  end

  describe "a template statement the destination has nested" do
    it "is added when the nested one is dropped" do
      expect(merge("a do\nend\nX = 1\n", "a do\n  X = 1\nend\n", preference: :template)).to eq("a do\nend\nX = 1\n")
      expect(merge("if b\nend\nclass B < C\n  c 1\nend\n", "if b\n  class B\n  end\nend\n", preference: :template))
        .to eq("if b\nend\nclass B < C\n  c 1\nend\n")
    end

    it "is added when the nested one is dropped further down" do
      template = "a do\n  y 1\n  if b\n  end\nend\nX = 1\n"
      expect(merge(template, "a do\n  y 1\n  if b\n    X = 1\n  end\nend\n", preference: :template)).to eq(template)
    end

    it "is not added when the nested one stays" do
      nested = "a do\n  y 1\n  X = 1\nend\n"
      %i[template destination].each do |preference|
        expect(merge("a do\n  y 1\nend\nX = 1\n", nested, preference: preference)).to eq(nested)
        expect(merge("z 1\nX = 1\n", "z 1\n#{nested}", preference: preference)).to eq("z 1\n#{nested}")
      end
    end
  end

  describe "a template body with only comments" do
    it "is added once" do
      expect(merge("class B\n  # f1\n\n  # g0\nend\n", "class B\n  a 1\nend\n"))
        .to eq("class B\n  # f1\n\n  # g0\n  a 1\nend\n")
    end
  end

  describe "comments after the last statement" do
    it "are the destination's, not replaced by the template's" do
      expect(merge("a 1\n\n# ours\n", "a 1\n# one\n\n# two\n")).to eq("a 1\n# one\n\n# two\n")
      expect(merge("a 1\n\n# ours\n", "a 1\n")).to eq("a 1\n\n# ours\n")
    end

    it "are not repeated when they also lead the next statement" do
      source = "class A\n  b 1\nend\n# note\n\nc 1\n"

      expect(merge(source, source)).to eq(source)
      expect(merge(source, source, preference: :template)).to eq(source)
    end

    it "are not added again above a comment of the destination" do
      %i[template destination].each do |preference|
        merged = "a 1\n\n# tail\n\n# head\n\nb 1\n"
        expect(merge("a 1\n\n# tail\n", merged, preference: preference)).to eq(merged)
      end
    end

    it "do not add a blank line at the end" do
      source = "a 1\n\n# tail\n"

      expect(merge(source, source)).to eq(source)
      expect(merge(source, source, preference: :template)).to eq(source)
    end
  end

  describe "assignments with an operator" do
    it "pairs them by what they assign, not by line" do
      expect(merge("@a ||= 1\n", "\n\n@a ||= 2\n")).to eq("\n@a ||= 2\n")
      expect(merge("h[:a] += 1\n", "x 1\nh[:a] += 2\n")).to eq("x 1\nh[:a] += 2\n")
      expect(merge("A::B ||= 1\n", "x 1\nA::B ||= 2\n")).to eq("x 1\nA::B ||= 2\n")
      expect(merge("@a ||= 1\n", "@b ||= 1\n", preference: :template)).to include("@a ||= 1\n", "@b ||= 1\n")
    end

    it "pairs BEGIN and END blocks by source" do
      expect(merge("END { a }\n", "x 1\nEND { a }\n")).to eq("x 1\nEND { a }\n")
    end
  end

  describe "a doc comment only the destination has" do
    it "is kept with template preference, whatever its length" do
      template = "class A\n  x 1\nend\n"
      destination = "z 1\n\n# One\n\n# Two\n# three\n# four\n\nclass A\n  y 1\nend\n"

      expect(merge(template, destination, preference: :template))
        .to eq("z 1\n\n# One\n\n# Two\n# three\n# four\n\nclass A\n  x 1\n  y 1\nend\n")
    end
  end

  describe "YARD @example blocks" do
    let(:documented) { "# Adds.\n#\n# @example\n#   a(1)\n#\n# @return [Integer]\ndef a(x) = x\n" }

    it "adds one only the template has" do
      expect(merge(documented, "# Mine.\ndef a(x) = x + 1\n"))
        .to eq("# Mine.\n#\n# @example\n#   a(1)\ndef a(x) = x + 1\n")
    end

    it "does not add it without template-only nodes" do
      destination = "# Mine.\ndef a(x) = x + 1\n"

      expect(merge(documented, destination, add_template_only_nodes: false)).to eq(destination)
    end

    it "keeps one only the destination has" do
      merged = merge("# Adds.\ndef a(x) = x\n", documented, preference: :template)

      expect(merged).to eq("# Adds.\n#\n# @example\n#   a(1)\ndef a(x) = x\n")
      expect(merge("# Adds.\ndef a(x) = x\n", documented)).to eq(documented)
    end

    it "pairs them by title, wherever they are" do
      template = "# @example One\n#   a(1)\n# @example Two\n#   a(2)\ndef a(x) = x\n"
      destination = "# Mine.\n# More.\n# @example Two\n#   a(22)\ndef a(x) = x\n"

      expect(merge(template, destination))
        .to eq("# Mine.\n# More.\n# @example One\n#   a(1)\n# @example Two\n#   a(22)\ndef a(x) = x\n")
    end

    it "does not mix up statements that share a name" do
      template = "# @example\n#   a\nattr_reader :a\n\n# Plain.\n# Text.\nattr_reader :b\n"
      destination = "# Mine.\nattr_reader :a\n\n# Plain.\n# Text.\nattr_reader :b\n"

      expect(merge(template, destination))
        .to eq("# Mine.\n# @example\n#   a\nattr_reader :a\n\n# Plain.\n# Text.\nattr_reader :b\n")
    end

    it "keeps indentation, and works for a class" do
      template = "class A\n    # @example\n    #   b\n    def b = 1\nend\n"
      destination = "class A\n  # Mine.\n  def b = 1\nend\n"
      expect(merge(template, destination)).to eq("class A\n  # Mine.\n  # @example\n  #   b\n  def b = 1\nend\n")

      template = "# @example\n#   A.new\nclass A\n  def b = 1\nend\n"
      destination = "# Mine.\nclass A\n  def b = 1\nend\n"
      expect(merge(template, destination)).to eq("# Mine.\n# @example\n#   A.new\nclass A\n  def b = 1\nend\n")
    end

    it "is stable below a magic comment" do
      template = "# frozen_string_literal: true\n# @example\n#   a\nattr_reader :a\n"

      expect(merge(template, template, preference: :template))
        .to eq("# frozen_string_literal: true\n\n# @example\n#   a\nattr_reader :a\n")
    end
  end
end
