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
      expect(report["affected_calls"].first["change"]["via"]).to eq("helper")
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
      expect(status).to eq(3)
      expect(report["verdict"]).to eq("UNKNOWN")
      expect(report["dynamic_escapes"].first["kind"]).to eq("public_send")
    end
  end

  JSON.parse(File.read(File.join(__dir__, "ruby_cases.json"))).each do |fixture|
    it "meets the shared Ruby contract for #{fixture.fetch("label")}" do
      with_dirs(
        before_files: {"dep.rb" => fixture.fetch("before")},
        after_files: {"dep.rb" => fixture.fetch("after")},
        consumer_files: {"consumer.rb" => fixture.fetch("consumer")}
      ) do |before, after, consumer|
        status, report, err = run_impact_json(before, after, consumer)
        expect(err).to be_empty
        expect(report.fetch("verdict")).to eq(fixture.fetch("expected"))
        expect(status).to eq(%w[SAFE BEHAVIORAL BREAKING UNKNOWN].index(fixture.fetch("expected")))
        expect(report.fetch("affected_calls").size).to eq(fixture["expected_count"]) if fixture["expected_count"]
      end
    end
  end
end
