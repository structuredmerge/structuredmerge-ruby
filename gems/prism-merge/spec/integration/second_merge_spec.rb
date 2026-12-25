# frozen_string_literal: true

require "prism/merge"

# A merge's own output is final. Merging the template into it again changes nothing.
RSpec.describe "Prism merges run twice" do
  def merge(template, destination, preference)
    Prism::Merge::SmartMerger.new(
      template,
      destination,
      preference: preference,
      add_template_only_nodes: true
    ).merge.to_s
  end

  # The cases of https://github.com/structuredmerge/structuredmerge-ruby/issues/290
  {
    "destination comments deleted" => [:template, "a 1\n# tail\n", "# mine\n"],
    "destination comments deleted other statement" => [:template, "if c\nend\n# tail\n", "# one\n\n# two\n"],
    "comment repeated at the end" => [:destination, "a 1\n# note\n\nb 1\n", "a 1\n\n# tail\n"],
    "comment repeated after class" => [:destination, "class C\nend\n# note\n\nattr_reader :c\n", "class C\nrescue E\nend\n=begin\n=end\n"],
    "nested statement added late" => [:template, "a do\nend\nX = 1\n", "a do\n  X = 1\nend\n"],
    "nested class added late" => [:template, "if b\nend\nclass B < C\n  b.freeze\nend\n", "if b\n  class B\n  end\nend\n"],
    "example without counterpart moves" => [:template, "# @example T\n#   foo\n# @return [X]\nX = 0\n", "# @example U\n#   foo\nX = 2\n"],
    "blank added after tail" => [:destination, "a 1\n\n# tail\n", "b 1\n"],
    "blank added over three runs" => [:destination, "\nb 1\n\n# tail\n", "# frozen_string_literal: true\n\n\na 1\n"],
    "blank added after only comment" => [:template, "# Head\n\n\n", ""],
    "blank removed below trailing comment" => [:template, "a 1\n# note\n", "a 1\n\nb 1\n"],
    "blank removed at the end" => [:template, "a 1\n\n", "# frozen_string_literal: true\n\n"],
    "blank removed before end" => [:template, "begin\n  a 1\n\nend\n", ""]
  }.each do |name, (preference, template, destination)|
    it "is stable: #{name}" do
      first = merge(template, destination, preference)

      expect(merge(template, first, preference)).to eq(first)
    end
  end

  context "when the destination ends with a comment and the template has another statement" do
    let(:template) { "a 1\n# e\nb 1\n" }
    let(:merged) { "a 1\n\n# tail\n\n# e\nb 1\n" }

    it "keeps the comment apart from those of the statement" do
      expect(merge(template, "a 1\n\n# tail\n", :template)).to eq(merged)
      expect(merge(template, merged, :template)).to eq(merged)
    end
  end

  it "keeps a floating comment above a matched block" do
    template = "# e\ng0 do\n  a 1\nend\n"
    destination = "# mine\n\n# e\ng0 do\n  a 1\nend\n"

    expect(merge(template, destination, :template)).to eq(destination)
  end

  it "replaces an older version of the template's comment" do
    destination = "# old title\n# e\nb 1\n"

    expect(merge("# e\nb 1\n", destination, :template)).to eq("# e\nb 1\n")
  end

  it "removes a floating comment when template-missing statements are removed" do
    merged = Prism::Merge::SmartMerger.new(
      "# e\nb 1\n",
      "# mine\n\n# e\nb 1\n",
      preference: :template,
      remove_template_missing_nodes: true
    ).merge.to_s

    expect(merged).to eq("# e\nb 1\n")
  end

  it "does not add a template's only comment again on every run" do
    template = "# frozen_string_literal: true\n# note\n"
    first = merge(template, "a 1\n", :template)

    expect(first).to eq("# frozen_string_literal: true\n\n# note\na 1\n")
    expect(merge(template, first, :template)).to eq(first)
  end

  it "keeps what follows the last statement of a begin body" do
    source = "begin\n  a 1\n  # why\n\nend\n"

    expect(merge(source, source, :template)).to eq(source)
    expect(merge(source, source, :destination)).to eq(source)
  end

  it "keeps the blank line between a trailing comment and the next statement" do
    template = "a 1\n# note\n"
    destination = "a 1\n# note\n\nb 1\n"

    expect(merge(template, destination, :template)).to eq(destination)
  end

  it "keeps each of the destination's comments with the same text" do
    template = "x 1\n"
    destination = "x 1\n# mine\n\na 0\n\n# mine\ng2 do\nend\n"

    expect(merge(template, destination, :destination)).to eq(destination)
    expect(merge(template, destination, :template)).to eq(destination)
  end

  it "keeps comments the destination adds after the template's, below a block" do
    template = "g0 do\n  a 1\nend\n# note\n"
    destination = "g0 do\n  a 1\nend\n# note\n# mine\n"

    expect(merge(template, destination, :template)).to eq(destination)
  end
end
