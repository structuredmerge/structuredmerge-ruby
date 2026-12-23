# frozen_string_literal: true

RSpec.describe Prism::Merge::ImpactExtractor do
  def extract(source)
    described_class.extract(source, file: "x.rb")
  end

  def symbols(source)
    extract(source).symbols.to_h { |symbol| [symbol.id, symbol] }
  end

  it "records scopes with their lexical nesting and ancestry" do
    facts = extract(<<~RUBY)
      module Outer
        class Inner < Base
          include Mixin
          extend self
          prepend ::Top
          class << self
            include Singleton
          end
        end
      end
    RUBY
    inner = facts.scopes.find { |scope| scope.id == "Outer::Inner" }
    expect(inner.to_h).to include(
      kind: "class", superclass: "Base", includes: ["Mixin"], extends: ["::Outer::Inner", "Singleton"],
      prepends: ["::Top"], nesting: ["Outer"]
    )
    expect(facts.scopes.map(&:id)).to contain_exactly("Outer", "Outer::Inner")
  end

  it "records methods with visibility and canonical signatures" do
    found = symbols(<<~RUBY)
      class A
        def initialize(a, b = 1, *rest, k:, o: 2, **opts, &blk); end
        def self.build(...) = new(...)
        private
        def hidden; end
        public def shown; end
        private_class_method def self.secret; end
        class << self
          def meta; end
          private
          def meta_hidden; end
        end
      end
      def top; end
    RUBY
    expect(found.transform_values(&:signature)).to include(
      "A#initialize" => "(_, _=?, *, k:, o:?, **)", "A.build" => "(*, **)", "A#hidden" => "()"
    )
    expect(found.transform_values(&:exported)).to eq(
      "A#initialize" => false, "A.build" => true, "A#hidden" => false, "A#shown" => true,
      "A.secret" => false, "A.meta" => true, "A.meta_hidden" => false, "top" => false
    )
  end

  it "models declaration macros instead of treating them as dynamic" do
    facts = extract(<<~RUBY)
      module U
        module_function
        def helper; end
      end
      class A
        X = 1
        private_constant :X
        attr_accessor :name
        private attr_reader :secret
        alias_method :title, :name
        alias label name
        define_method(:made) { |x| x }
        def_delegators :@list, :size, :each
        if RUBY_VERSION > "3"
          def conditional; end
        end
      end
      P = Struct.new(:a) do
        def extra; end
      end
      D = Data.define(:b)
    RUBY
    found = facts.symbols.to_h { |symbol| [symbol.id, symbol] }
    expect(facts.dynamic_escapes).to be_empty
    expect(found.keys).to include(
      "U#helper", "U.helper", "A::X", "A#name", "A#name=", "A#secret", "A#title", "A#label", "A#made",
      "A#size", "A#each", "A#conditional", "P", "P#a", "P#a=", "P#extra", "D", "D#b"
    )
    expect(found.keys).not_to include("D#b=", "extra")
    expect(found["U.helper"].alias_of).to eq("U#helper")
    expect(found["U#helper"].exported).to be(false)
    expect(found["A::X"].exported).to be(false)
    expect(found["A#secret"].exported).to be(false)
    expect(found["A#title"].alias_of).to eq("A#name")
    expect(found["A#made"].signature).to eq("(_)")
    expect(found["A#size"].parameters).to be_nil
  end

  it "classifies call receivers" do
    facts = extract(<<~RUBY)
      class C < Base
        def initialize
          @client = Dep::Client.new
        end

        def run(arg)
          local = Dep::Worker.new(1)
          local.work
          @client.get
          helper
          arg.unknown
          "text".upcase
          Dep.configure(a: 1)
          Dep::Client.new.close
          super
        end
      end
    RUBY
    calls = facts.calls.select { |call| call.owner == "C#run" }.to_h { |call| [call.name, call] }
    expect(calls.transform_values { |call| [call.receiver_kind, call.receiver_path] }).to include(
      "work" => ["new", "Dep::Worker"], "get" => ["new", "Dep::Client"], "helper" => ["self", nil],
      "unknown" => ["unknown", nil], "upcase" => ["literal", nil], "configure" => ["const", "Dep"],
      "close" => ["new", "Dep::Client"], "run" => ["self", nil]
    )
    expect(calls["run"].dispatch).to eq("super")
    expect(calls["configure"].arguments.to_h).to eq(positional: 0, keywords: ["a"])
    helper = calls["helper"]
    expect([helper.self_scope, helper.self_singleton, helper.nesting]).to eq(["C", false, ["C"]])
  end

  it "records constant references once per path, not for call receivers or declarations" do
    facts = extract("class A < Dep::Base; rescue_from Dep::Error; Dep::Util.call; end")
    constants = facts.calls.select { |call| call.dispatch == "constant" }.map(&:receiver_path)
    expect(constants).to eq(["Dep::Base", "Dep::Error"])
  end

  it "resolves literal sends and flags only unresolvable dynamic dispatch" do
    facts = extract(<<~RUBY)
      class A
        def run(name)
          send(:literal, 1)
          public_send(name)
          instance_eval { helper }
          eval("code")
          Object.const_get(:Known)
          Object.const_get(name)
        end
        names.each { |n| define_method(n) {} }
        def method_missing(name, *args) = super
      end
    RUBY
    expect(facts.calls.find { |call| call.name == "literal" }.arguments.positional).to eq(1)
    expect(facts.dynamic_escapes.map { |escape| [escape.kind, escape.owner, escape.scope] }).to eq([
      ["public_send", "A#run", "A"], ["eval", "A#run", "A"], ["const_get", "A#run", "A"],
      ["define_method", nil, "A"], ["method_missing", nil, "A"]
    ])
  end

  it "returns parse errors and no facts for invalid source" do
    facts = extract("class A; def")
    expect(facts.parse_errors).not_to be_empty
    expect(facts.symbols).to be_empty
    expect(facts.calls).to be_empty
  end

  it "fingerprints bodies without comments or formatting" do
    plain = symbols("class A; def f(a); a + 1; end; end")["A#f"]
    noisy = symbols("class A\n  # doc\n  def f(a)\n    a + 1 # why\n  end\nend\n")["A#f"]
    other = symbols("class A; def f(a); a&.+(1); end; end")["A#f"]
    expect(noisy.body_fingerprint).to eq(plain.body_fingerprint)
    expect(other.body_fingerprint).not_to eq(plain.body_fingerprint)
  end
end
