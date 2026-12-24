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

  it "reads the block of Class.new and Module.new as a class or module body" do
    facts = extract("module Outer\n  Named = Class.new(Base) do\n    include Mixin\n    def go; end\n  end\n  Class.new do\n    extend Macros\n    macro :a\n  end\n  Module.new { def help; end }\n  def build\n    Class.new { def inner; end }\n  end\nend\n")
    scopes = facts.scopes.to_h { |scope| [scope.id, scope] }
    expect(scopes.keys).to contain_exactly(
      "Outer", "Outer::Named", "<class x.rb Outer 1>", "<module x.rb Outer 2>"
    )
    expect(scopes["Outer::Named"].to_h).to include(kind: "class", superclass: "Base", includes: ["Mixin"], nesting: ["Outer"])
    expect(scopes["<class x.rb Outer 1>"].to_h).to include(kind: "class", superclass: nil, extends: ["Macros"])
    expect(scopes["<module x.rb Outer 2>"].kind).to eq("module")
    expect(facts.symbols.map(&:id)).to include("Outer::Named#go", "<module x.rb Outer 2>#help")
    macro = facts.calls.find { |call| call.name == "macro" }
    expect([macro.self_scope, macro.self_singleton, macro.nesting]).to eq(["<class x.rb Outer 1>", true, ["Outer"]])
    # Inside a method the block is not read as a class body.
    expect(facts.symbols.map(&:id)).to include("Outer#inner")
  end

  it "records what a file loads, and what it loads by a name it computes" do
    facts = extract("require \"a/b\"\nrequire_relative \"c\"\nKernel.require \"d\"\nrequire name\nload \"e.rb\"\nBundler.require(:default)\nmodule Dep\n  autoload :One, \"dep/one\"\n  Other.autoload(\"Two\", \"dep/two\")\n  autoload name, \"dep/x\"\n  loader = Zeitwerk::Loader.for_gem\n  const_get(:Fixed)\n  const_get(name)\nend\nautoload :Top, \"top\"\nKernel.load(\"\#{__dir__}/lib/v.rb\", mod)\nrequire \"\#{__dir__}/\#{name}\"\n")
    expect(facts.requires.map { |record| [record.path, record.relative] }).to eq([["a/b", false], ["c", true], ["d", false], ["lib/v.rb", true]])
    expect(facts.autoloads.map { |record| [record.const, record.path] })
      .to eq([["Dep::One", "dep/one"], ["Other::Two", "dep/two"], ["Top", "top"]])
    expect(facts.dynamic_loads).to eq([
      "require at x.rb:4", "load at x.rb:5", "Bundler.require at x.rb:6", "autoload at x.rb:10", "Zeitwerk at x.rb:11",
      "const_get at x.rb:13", "require at x.rb:17"
    ])
  end

  it "records the global variables a file reads and assigns" do
    facts = extract("$seen = 1\n$count += 1\n$memo ||= {}\n$first, rest = list\nputs $stderr, $seen, $-w, $!\nalias $new $old\n")
    expect(facts.global_writes).to eq(%w[$count $first $memo $seen])
    expect(facts.global_reads).to eq(%w[$! $-w $new $old $seen $stderr])
  end

  it "records what comments and private_constant say about declarations" do
    facts = extract("# Kept apart.\n\n# @api private\nmodule Lib\n  # Sizes things.\n  # @deprecated use {#count}\n  def size; end\n\n  def b; end # :nodoc:\n\n  # @privateer is not a tag\n  def c; end\n  LIMIT = 1 # @private\n  class Inner; end\n  class Shown; end\n  private_constant :Inner, :Shown\n  public_constant :Shown\nend\n")
    expect(facts.tags.map { |record| [record.id, record.tag] }).to eq([["Lib", "private"], ["Lib#b", "private"], ["Lib#size", "deprecated"], ["Lib::Inner", "private"], ["Lib::LIMIT", "private"]])
  end

  it "types described_class and locals that hold a class" do
    facts = extract("RSpec.describe Dep::Base do\n  context 'built' do\n    it { described_class.make }\n    it { described_class.new.run }\n  end\nend\nklass = Dep::Base\nklass.hold\nsub = Class.new(Dep::Base)\nsub.new.go\nbuilt = Class.new { def own; end }\nbuilt.name\ndescribed_class.stray\n")
    typed = facts.calls.to_h { |call| [call.name, [call.name, call.receiver_kind, call.receiver_path]] }
    expect(typed.values_at("make", "run", "hold", "go", "name", "stray")).to eq([
      ["make", "const", "Dep::Base"],
      ["run", "new", "Dep::Base"],
      ["hold", "const", "Dep::Base"],
      ["go", "new", "Dep::Base"],
      ["name", "const", "::<class x.rb main 1>"],
      ["stray", "unknown", nil]
    ])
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

  it "records the calls Ruby makes on its own" do
    facts = extract(<<~'RUBY')
      class C < Base
        include Mixin

        def run(list, other)
          text = "#{Dep.new}"
          for item in list do item end
          total = Dep.new
          total += 1
          list.map(&:name)
          [*other, text != other]
        end
      end
    RUBY
    implicit = facts.calls.map { |call| [call.name, call.receiver_kind, call.receiver_path] }
    expect(implicit).to include(
      ["inherited", "const", "Base"], ["included", "const", "Mixin"], ["to_s", "new", "Dep"],
      ["each", "unknown", nil], ["+", "new", "Dep"], ["name", "unknown", nil], ["to_a", "unknown", nil],
      ["==", "unknown", nil]
    )
  end

  it "fingerprints load-time statements and marks protected methods" do
    facts = extract(<<~RUBY)
      setup!
      class C
        attr_reader :name
        register :c
        LIMIT = compute

        protected

        def peer; end
      end
    RUBY
    bodies = facts.scopes.to_h { |scope| [scope.id, scope.body_fingerprint] }
    expect(bodies.keys).to contain_exactly("C", "<main>")
    expect(bodies.values).to all(be_a(String))
    expect(extract("class C\n  attr_reader :name\n  LIMIT = 1\nend\n").scopes.first.body_fingerprint).to be_nil
    expect(facts.symbols.find { |symbol| symbol.id == "C#peer" }.body_fingerprint).to end_with(":protected")
    expect(facts.calls.find { |call| call.name == "compute" }.owner).to eq("C::LIMIT")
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
      "unknown" => ["unknown", nil], "upcase" => ["literal", "::String"], "configure" => ["const", "Dep"],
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
