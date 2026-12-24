# frozen_string_literal: true

require "fileutils"
require "json"
require "stringio"
require "tmpdir"

RSpec.describe Smorg::RB::Impact do
  def with_dirs(before_files:, after_files:, consumer_files:)
    Dir.mktmpdir("smorg-rb-impact") do |root|
      %w[before after consumer].zip([before_files, after_files, consumer_files]).each do |sub, files|
        base = File.join(root, sub)
        FileUtils.mkdir_p(base)
        files.each do |rel, content|
          path = File.join(base, rel)
          FileUtils.mkdir_p(File.dirname(path))
          File.write(path, content)
        end
      end
      yield File.join(root, "before"), File.join(root, "after"), File.join(root, "consumer")
    end
  end

  def run_impact_json(before, after, consumer, extra = [])
    out = StringIO.new
    err = StringIO.new
    status = described_class.run(
      ["--before", before, "--after", after, "--consumer", consumer, "--format", "json", *extra],
      stdout: out,
      stderr: err
    )
    [status, JSON.parse(out.string), err.string]
  end

  it "returns SAFE when only unused methods or comments/formatting change" do
    with_dirs(
      before_files: {"lib/dep.rb" => "module Dep\n  def self.foo(a)\n    a + 1\n  end\n  def self.unused\n    1\n  end\nend\n"},
      after_files: {"lib/dep.rb" => "module Dep\n  # reformatted + comment\n  def self.foo(a)\n    a + 1\n  end\n  def self.unused(x)\n    x\n  end\nend\n"},
      consumer_files: {"app.rb" => "Dep.foo(42)\n"}
    ) do |before, after, consumer|
      status, report, err = run_impact_json(before, after, consumer)
      expect(err).to eq("")
      expect(status).to eq(0)
      expect(report["verdict"]).to eq("SAFE")
      expect(report["affected_calls"]).to be_empty
    end
  end

  it "returns BREAKING when a called method signature changes (including class << self and endless def)" do
    with_dirs(
      before_files: {"lib/dep.rb" => "module Dep\n  class << self\n    def foo(a) = a + 1\n  end\nend\n"},
      after_files: {"lib/dep.rb" => "module Dep\n  class << self\n    def foo(a, b:) = a + b\n  end\nend\n"},
      consumer_files: {"app.rb" => "Dep.foo(1)\n"}
    ) do |before, after, consumer|
      status, report, _err = run_impact_json(before, after, consumer)
      expect(status).to eq(2)
      expect(report["verdict"]).to eq("BREAKING")
      expect(report["affected_calls"].first["change"]["kind"]).to eq("signature_changed")
    end
  end

  it "propagates transitive behavioral changes through paren-free Ruby helper calls" do
    with_dirs(
      before_files: {"lib/dep.rb" => "module Dep\n  def self.helper(x)\n    x + 1\n  end\n  def self.foo(x)\n    helper x\n  end\nend\n"},
      after_files: {"lib/dep.rb" => "module Dep\n  def self.helper(x)\n    x * 2\n  end\n  def self.foo(x)\n    helper x\n  end\nend\n"},
      consumer_files: {"app.rb" => "Dep.foo(5)\n"}
    ) do |before, after, consumer|
      status, report, _err = run_impact_json(before, after, consumer)
      expect(status).to eq(1)
      expect(report["verdict"]).to eq("BEHAVIORAL")
      expect(report["affected_calls"].first["change"]["kind"]).to eq("transitive_body_changed")
      expect(report["affected_calls"].first["change"]["via"]).to eq("Dep.helper")
    end
  end

  it "returns UNKNOWN on dynamic dispatch when dependency changed, without false-positiving on string literals" do
    with_dirs(
      before_files: {"lib/dep.rb" => "module Dep\n  def self.foo = 1\n  def self.bar = 1\nend\n"},
      after_files: {"lib/dep.rb" => "module Dep\n  def self.foo = 1\n  def self.bar = 2\nend\n"},
      consumer_files: {"app.rb" => "msg = 'send eval const_get'\nDep.foo\n"}
    ) do |before, after, consumer|
      status, report, _err = run_impact_json(before, after, consumer)
      expect(status).to eq(0)
      expect(report["verdict"]).to eq("SAFE")
      expect(report["dynamic_escapes"]).to be_empty
    end

    with_dirs(
      before_files: {"lib/dep.rb" => "module Dep\n  def self.foo = 1\n  def self.bar = 1\nend\n"},
      after_files: {"lib/dep.rb" => "module Dep\n  def self.foo = 1\n  def self.bar = 2\nend\n"},
      consumer_files: {"app.rb" => "Dep.public_send(method_name)\n"}
    ) do |before, after, consumer|
      status, report, _err = run_impact_json(before, after, consumer)
      expect(status).to eq(0)
      expect(report["verdict"]).to eq("SAFE")
      expect(report["strict_verdict"]).to eq("UNKNOWN")
      expect(report["findings"].first).to include("level" => "unchecked", "check" => "dynamic_dispatch")
      expect(report["dynamic_escapes"].first["kind"]).to eq("public_send")

      strict_status, = run_impact_json(before, after, consumer, ["--strict"])
      expect(strict_status).to eq(3)
    end
  end

  it "reports the shared JSON shape" do
    with_dirs(
      before_files: {"dep.rb" => "class A; def self.f(a, b = 1, *r, k:, o: 2, **z); 1; end; end"},
      after_files: {"dep.rb" => "class A; def self.f(a, b = 1, *r, k:, o: 2, **z); 2; end; end"},
      consumer_files: {"app.rb" => "A.f(1, k: 2)\n"}
    ) do |before, after, consumer|
      _status, report, _err = run_impact_json(before, after, consumer)
      expect(report.keys).to eq(
        %w[verdict strict_verdict summary coverage findings uncertainties changed_symbols affected_calls dynamic_escapes parse_errors]
      )
      hit = report["affected_calls"].first
      expect(hit["matched_by"]).to eq("direct")
      expect(hit["call"]).to eq(
        "name" => "f", "qualifier" => "A", "file" => "app.rb", "line" => 1, "offset" => 0,
        "target" => "A.f", "arguments" => {"positional" => 1, "keywords" => ["k"]}
      )
      expect(hit["change"]).to eq(
        "symbol_id" => "A.f", "name" => "f", "kind" => "body_changed", "file" => "dep.rb",
        "before_signature" => "(_, _=?, *, k:, o:?, **)", "after_signature" => "(_, _=?, *, k:, o:?, **)",
        "via" => nil, "replaces" => nil
      )
    end
  end

  it "notes one hidden reach once, however many calls lead to it" do
    dep = ->(body) { {"lib/dep.rb" => "module Dep\n  def self.run(name) = send(name)\n  def self.a = #{body}\n  def self.one = run(:a)\n  def self.two = run(:a)\n  def self.three = run(:a)\n  def self.four = run(:a)\nend\n"} }
    consumer = {"app.rb" => "Dep.one\nDep.two\nDep.three\nDep.four\n"}
    with_dirs(before_files: dep.call(1), after_files: dep.call(2), consumer_files: consumer) do |before, after, app|
      _status, report, _err = run_impact_json(before, after, app)
      expect(report["uncertainties"]).to eq(
        ["dynamic dispatch (send) at lib/dep.rb:2 may reach changed code: called through Dep.one, Dep.two, Dep.three and 1 more"]
      )
    end
  end

  it "returns SAFE for an unchanged dependency that uses dynamic dispatch" do
    dep = {"lib/dep.rb" => "module Dep\n  def self.foo(m) = send(m)\n  define_method(:x) { 1 }\nend\n"}
    with_dirs(before_files: dep, after_files: dep, consumer_files: {"app.rb" => "Dep.foo(:x)\n"}) do |before, after, consumer|
      status, report, _err = run_impact_json(before, after, consumer)
      expect(status).to eq(0)
      expect(report["uncertainties"]).to be_empty
    end
  end

  it "scans nested vendor directories and non-.rb Ruby files, but not a root-level vendor directory" do
    with_dirs(
      before_files: {"lib/dep/vendor/x.rb" => "class A; def self.f; 1; end; end", "vendor/y.rb" => "class B; def self.g; 1; end; end"},
      after_files: {"lib/dep/vendor/x.rb" => "class A; def self.f; 2; end; end", "vendor/y.rb" => "class B; end"},
      consumer_files: {"Rakefile" => "A.f\n", "tasks/x.rake" => "B.g\n"}
    ) do |before, after, consumer|
      status, report, _err = run_impact_json(before, after, consumer)
      expect(status).to eq(1)
      expect(report["affected_calls"].map { |hit| hit.dig("call", "file") }).to eq(["Rakefile"])
    end
  end

  it "exits 4, not a verdict code, when the analysis itself fails" do
    allow(Ast::Merge::Impact).to receive(:analyze).and_raise(NoMethodError, "boom")
    with_dirs(before_files: {"a.rb" => "1"}, after_files: {"a.rb" => "1"}, consumer_files: {"a.rb" => "1"}) do |before, after, consumer|
      err = StringIO.new
      status = described_class.run(["--before", before, "--after", after, "--consumer", consumer], stdout: StringIO.new, stderr: err)
      expect(status).to eq(4)
      expect(err.string).to include("internal error: NoMethodError: boom")
    end
  end

  def self.shared_cases
    File.expand_path("../../../../../../fixtures/conformance/impact-v1/ruby_cases.json", __dir__)
  end

  JSON.parse(File.read(shared_cases)).each do |fixture|
    it "meets the shared Ruby contract for #{fixture.fetch("label")}" do
      with_dirs(
        before_files: {"dep.rb" => fixture.fetch("before")},
        after_files: {"dep.rb" => fixture.fetch("after")},
        consumer_files: {"consumer.rb" => fixture.fetch("consumer")}
      ) do |before, after, consumer|
        # The contract is the strict verdict: UNKNOWN whenever anything could not be checked.
        status, report, err = run_impact_json(before, after, consumer, ["--strict"])
        expect(err).to be_empty
        expect(report.fetch("strict_verdict")).to eq(fixture.fetch("expected"))
        expect(status).to eq(%w[SAFE BEHAVIORAL BREAKING UNKNOWN].index(fixture.fetch("expected")))
        # Without --strict, what could not be checked is listed and never decides the verdict.
        relaxed = report.fetch("verdict")
        unchecked = report.fetch("findings").select { |finding| finding.fetch("level") == "unchecked" }
        if relaxed == report.fetch("strict_verdict")
          expect(unchecked).to be_empty unless %w[BREAKING UNKNOWN].include?(relaxed)
        else
          expect(unchecked).not_to be_empty
          expect(relaxed).to eq(report.fetch("affected_calls").empty? ? "SAFE" : "BEHAVIORAL")
        end
        expect(report.fetch("findings").map { |finding| finding.fetch("level") })
          .to eq(report.fetch("findings").map { |finding| finding.fetch("level") }.sort_by { |level| %w[breaks changed unchecked ruled_out].index(level) })
        expect(report.fetch("affected_calls").size).to eq(fixture["expected_count"]) if fixture["expected_count"]
        if fixture["expected_kinds"]
          kinds = report.fetch("affected_calls").map { |hit| hit.dig("change", "kind") }.sort
          expect(kinds).to eq(fixture["expected_kinds"])
        end
        expect(unchecked.map { |finding| finding.fetch("check") }.sort).to eq(fixture["expected_unchecked"]) if fixture["expected_unchecked"]
        expect(report.fetch("coverage")).to eq(report.fetch("uncertainties").empty? ? "complete_within_model" : "partial")
      end
    end
  end

  it "takes a required file to load the files it requires" do
    inner = ->(n) { "module Dep\n  class Inner\n    LIST = []\n    LIST << #{n}\n  end\nend\n" }
    dep = ->(n) { {"dep.rb" => "require \"dep/outer\"\n", "dep/outer.rb" => "require_relative \"inner\"\n", "dep/inner.rb" => inner.call(n)} }
    with_dirs(before_files: dep.call(1), after_files: dep.call(2), consumer_files: {"app.rb" => "require \"dep\"\n"}) do |before, after, consumer|
      status, report, err = run_impact_json(before, after, consumer)
      expect([status, err]).to eq([0, ""])
      unchecked = report.fetch("findings").select { |finding| finding.fetch("level") == "unchecked" }
      expect(unchecked.map { |finding| finding.fetch("check") }).to eq(["load_time_required"])
    end
  end

  it "does not take reopening a loaded namespace to show an unloaded file ran" do
    extra = ->(n) { "$dep_extra = #{n}\nmodule Dep\n  module Extra\n  end\nend\n" }
    dep = ->(n) { {"dep.rb" => "module Dep\n  def self.hi = 1\nend\n", "dep/extra.rb" => extra.call(n)} }
    checks = lambda do |consumer_source|
      with_dirs(before_files: dep.call(1), after_files: dep.call(2), consumer_files: {"app.rb" => consumer_source}) do |before, after, consumer|
        status, report, err = run_impact_json(before, after, consumer)
        expect([status, err]).to eq([0, ""])
        report.fetch("findings").select { |finding| finding.fetch("level") == "unchecked" }.map { |finding| finding.fetch("check") }
      end
    end
    expect(checks.call("require \"dep\"\nDep.hi\n")).to eq(["load_time_unreached"])
    # Naming what only the unloaded file declares means it was loaded somehow.
    expect(checks.call("require \"dep\"\nDep::Extra\n")).to eq(["load_time_reached"])
    # With no require to go by, declaring the namespace is all there is.
    expect(checks.call("Dep.hi\n")).to eq(["load_time_reached"])
  end
end
