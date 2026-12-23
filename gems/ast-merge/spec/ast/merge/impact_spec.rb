# frozen_string_literal: true

RSpec.describe Ast::Merge::Impact do
  def signature(required: 0, optional: 0, rest: false, required_keywords: [], optional_keywords: [], keyword_rest: false)
    Ast::Merge::Impact::CallableSignature.new(required, optional, rest, required_keywords, optional_keywords, keyword_rest)
  end

  def shape(positional, *keywords)
    Ast::Merge::Impact::CallShape.new(positional, keywords)
  end

  def method_record(id, fingerprint: "a", parameters: signature, exported: true, alias_of: nil)
    owner, separator, name = id.rpartition(/[#.]/)
    Ast::Merge::Impact::SymbolRecord.new(
      id: id, name: name, kind: (separator == ".") ? "singleton_method" : "method", owner: owner,
      singleton: separator == ".", signature: parameters.to_s, parameters: parameters,
      body_fingerprint: fingerprint, exported: exported, file: "dep.rb", line: 1, alias_of: alias_of
    )
  end

  def scope(id, superclass: nil, includes: [])
    Ast::Merge::Impact::ScopeRecord.new(
      id: id, kind: "class", superclass: superclass, includes: includes, extends: [], prepends: [],
      nesting: [], file: "dep.rb", line: 1
    )
  end

  def call(name, receiver_kind:, receiver_path: nil, owner: nil, self_scope: nil, arguments: shape(0))
    Ast::Merge::Impact::CallSite.new(
      name: name, qualifier: receiver_path, file: "app.rb", line: 1, offset: 0, target: nil,
      arguments: arguments, dispatch: "method", receiver_kind: receiver_kind, receiver_path: receiver_path,
      nesting: [], owner: owner, self_scope: self_scope, self_singleton: false, in_block: false
    )
  end

  def facts(symbols: [], scopes: [], calls: [], escapes: [], errors: [], file: "dep.rb")
    Ast::Merge::Impact::FileFacts.new(
      file: file, language: "ruby", symbols: symbols, calls: calls, dynamic_escapes: escapes,
      parse_errors: errors, scopes: scopes
    )
  end

  describe "CallableSignature" do
    it "renders a canonical signature" do
      full = signature(required: 2, optional: 1, rest: true, required_keywords: %w[b a], optional_keywords: %w[c], keyword_rest: true)
      expect(full.to_s).to eq("(_, _, _=?, *, a:, b:, c:?, **)")
      expect(signature.to_s).to eq("()")
    end

    it "checks positional arity" do
      sig = signature(required: 1, optional: 1)
      expect(sig.accepts?(shape(0))).to be(false)
      expect(sig.accepts?(shape(1))).to be(true)
      expect(sig.accepts?(shape(2))).to be(true)
      expect(sig.accepts?(shape(3))).to be(false)
      expect(signature(required: 1, rest: true).accepts?(shape(9))).to be(true)
    end

    it "checks keywords" do
      sig = signature(required_keywords: %w[a], optional_keywords: %w[b])
      expect(sig.accepts?(shape(0, "a"))).to be(true)
      expect(sig.accepts?(shape(0, "a", "b"))).to be(true)
      expect(sig.accepts?(shape(0, "b"))).to be(false)
      expect(sig.accepts?(shape(0, "a", "c"))).to be(false)
      expect(signature(required_keywords: %w[a], keyword_rest: true).accepts?(shape(0, "a", "c"))).to be(true)
    end

    it "treats keywords as a positional hash when the method takes no keywords" do
      expect(signature(required: 1).accepts?(shape(0, "a"))).to be(true)
      expect(signature.accepts?(shape(0, "a"))).to be(false)
    end
  end

  describe ".diff_symbol_facts" do
    it "classifies removed, signature, visibility and body changes" do
      before = [facts(symbols: [
        method_record("A.gone"), method_record("A.arity"), method_record("A.hidden"), method_record("A.body"),
        method_record("A.same")
      ])]
      after = [facts(symbols: [
        method_record("A.arity", parameters: signature(required: 1)), method_record("A.hidden", exported: false),
        method_record("A.body", fingerprint: "b"), method_record("A.same")
      ])]
      kinds = described_class.diff_symbol_facts(before, after).to_h { |change| [change.symbol_id, change.kind] }
      expect(kinds).to eq(
        "A.gone" => :removed, "A.arity" => :signature_changed, "A.hidden" => :visibility_restricted,
        "A.body" => :body_changed
      )
    end

    it "propagates through the dependency call graph to a fixed point, including cycles" do
      symbols = ->(fingerprint) { [method_record("A#f"), method_record("A#g"), method_record("A#h", fingerprint: fingerprint)] }
      calls = [
        call("g", receiver_kind: "self", owner: "A#f", self_scope: "A"),
        call("h", receiver_kind: "self", owner: "A#g", self_scope: "A"),
        call("f", receiver_kind: "self", owner: "A#g", self_scope: "A")
      ]
      before = [facts(symbols: symbols.call("a"), scopes: [scope("A")], calls: calls)]
      after = [facts(symbols: symbols.call("b"), scopes: [scope("A")], calls: calls)]
      changes = described_class.diff_symbol_facts(before, after).to_h { |change| [change.symbol_id, [change.kind, change.via]] }
      expect(changes).to eq(
        "A#h" => [:body_changed, nil],
        "A#g" => [:transitive_body_changed, "A#h"],
        "A#f" => [:transitive_body_changed, "A#g"]
      )
    end

    it "merges duplicate declarations instead of giving up" do
      before = [facts(symbols: [method_record("A.f", fingerprint: "a"), method_record("A.f", fingerprint: "b")])]
      same = [facts(symbols: [method_record("A.f", fingerprint: "b"), method_record("A.f", fingerprint: "a")])]
      changed = [facts(symbols: [method_record("A.f", fingerprint: "a"), method_record("A.f", fingerprint: "c")])]
      expect(described_class.diff_symbol_facts(before, same)).to be_empty
      expect(described_class.diff_symbol_facts(before, changed).map(&:kind)).to eq([:body_changed])
    end

    it "follows an alias to an inherited target" do
      symbols = ->(fingerprint) { [method_record("P#f", fingerprint: fingerprint), method_record("A#g", alias_of: "A#f")] }
      scopes = [scope("P"), scope("A", superclass: "P")]
      before = [facts(symbols: symbols.call("a"), scopes: scopes)]
      after = [facts(symbols: symbols.call("b"), scopes: scopes)]
      expect(described_class.diff_symbol_facts(before, after).map(&:symbol_id)).to contain_exactly("P#f", "A#g")
    end
  end

  describe ".analyze" do
    it "resolves a consumer call through a consumer subclass and a dependency mixin" do
      dependency = lambda do |symbols|
        [facts(symbols: symbols, scopes: [scope("M"), scope("A", includes: ["M"])])]
      end
      consumer = [facts(
        file: "app.rb", scopes: [scope("B", superclass: "A")],
        calls: [call("f", receiver_kind: "new", receiver_path: "B")]
      )]
      report = described_class.analyze(
        before: dependency.call([method_record("M#f")]), after: dependency.call([]), consumer: consumer
      )
      expect(report.verdict).to eq(:breaking)
      expect(report.affected_calls.map(&:matched_by)).to eq(["inherited"])
      expect(report.exit_code).to eq(2)
    end

    it "does not compare when a dependency side failed to parse" do
      broken = [facts(errors: ["unexpected end-of-input"])]
      report = described_class.analyze(before: [facts], after: broken, consumer: [facts(file: "app.rb")])
      expect(report.verdict).to eq(:unknown)
      expect(report.changed_symbols).to be_empty
      expect(report.parse_errors).to eq(["after/dep.rb: unexpected end-of-input"])
      expect(report.to_h.fetch(:coverage)).to eq("partial")
    end

    it "reports empty roles" do
      report = described_class.analyze(before: [], after: [facts], consumer: [facts])
      expect(report.uncertainties).to eq(["before: no supported files"])
      expect(report.exit_code).to eq(3)
    end
  end
end
