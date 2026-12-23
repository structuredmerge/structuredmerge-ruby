# frozen_string_literal: true

RSpec.describe TreeHaver::Backends::Prism::Node do
  before { skip "Prism unavailable" unless TreeHaver::Backends::Prism.available? }

  def fingerprint(source)
    described_class.new(Prism.parse(source).value, source).canonical_ast_fingerprint
  end

  it "ignores comments, whitespace and locations" do
    expect(fingerprint("def f(a)\n  # note\n  a   +   1 # why\nend\n")).to eq(fingerprint("def f(a); a + 1; end"))
  end

  {
    "an operator" => ["a + b", "a - b"],
    "safe navigation" => ["a.b", "a&.b"],
    "range exclusivity" => ["(1..3)", "(1...3)"],
    "a regexp flag" => ["/a/", "/a/i"],
    "a literal" => ["' x'", "'x'"],
    "a loop form" => ["i += 1 while i < 0", "begin; i += 1; end while i < 0"]
  }.each do |label, (before, after)|
    it "distinguishes #{label}" do
      expect(fingerprint(before)).not_to eq(fingerprint(after))
    end
  end

  {
    "call parentheses" => ["foo(1)", "foo 1"],
    "string quoting" => ["'x'", '"x"'],
    "block delimiters" => ["a { |x| x }", "a do |x| x end"],
    "a modifier conditional" => ["x = 1 if y", "if y\n  x = 1\nend"],
    "statement separators" => ["a\nb", "a; b"]
  }.each do |label, (before, after)|
    it "ignores #{label}" do
      expect(fingerprint(before)).to eq(fingerprint(after))
    end
  end

  it "renders Prism fields and flags, without locations or source slices" do
    node = described_class.new(Prism.parse("a&.b").value, "a&.b")
    expect(node.canonical_ast_sexp).to include("CallNode", "name::b", "flags:")
    expect(node.canonical_ast_sexp).not_to include("_loc", "location", "&.")
  end
end
