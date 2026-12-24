# frozen_string_literal: true

require "fileutils"
require "json"
require "stringio"
require "tmpdir"

RSpec.describe Smorg::RB::Impact::Lockfile do
  def write_tree(root, files)
    files.each do |rel, content|
      path = File.join(root, rel)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, content)
    end
  end

  let(:base_lock) do
    <<~LOCK
      GIT
        remote: https://github.com/example/git_gem.git
        revision: 1111111111111111111111111111111111111111
        specs:
          git_gem (1.0.0)

      PATH
        remote: vendor/local_gem
        specs:
          local_gem (0.1.0)

      GEM
        remote: https://rubygems.org/
        specs:
          alpha (1.0.0)
          beta (2.0.0)
          gamma (3.0.0)
          native_ext (1.0.0)
          unchanged (1.0.0)

      PLATFORMS
        ruby

      DEPENDENCIES
        alpha
        beta
        gamma
        git_gem!
        local_gem!
        native_ext
        unchanged

      BUNDLED WITH
         4.1.4
    LOCK
  end

  let(:head_lock) do
    <<~LOCK
      GIT
        remote: https://github.com/example/git_gem.git
        revision: 2222222222222222222222222222222222222222
        specs:
          git_gem (1.1.0)

      PATH
        remote: vendor/local_gem
        specs:
          local_gem (0.2.0)

      GEM
        remote: https://rubygems.org/
        specs:
          alpha (1.1.0)
          beta (2.1.0)
          gamma (3.1.0)
          native_ext (1.1.0)
          unchanged (1.0.0)

      PLATFORMS
        ruby

      DEPENDENCIES
        alpha
        beta
        gamma
        git_gem!
        local_gem!
        native_ext
        unchanged

      BUNDLED WITH
         4.1.4
    LOCK
  end

  describe "gems the analysis cannot vouch for" do
    def upgrade(name, after: "1.1.0")
      described_class::Upgrade.new(name: name, before: "1.0.0", after: after, source_kind: :rubygems, source_uri: nil)
    end

    it "never puts an unsafe gem name or version in a path or a command" do
      resolver = ->(*, **) { raise "resolved" }
      upgrades = [upgrade("../../evil"), upgrade("--config-file=x"), upgrade("a/b"), upgrade("alpha", after: "--source=x")]
      report = described_class.analyze_upgrades(upgrades, mode: :lockfile_diff, consumer_path: __FILE__, source_resolver: resolver)

      expect(report.verdict).to eq(:unknown)
      expect(report.results.map(&:note)).to all(include("invalid gem name or version"))
    end

    it "treats a prebuilt gem as native, though it lists no extensions" do
      Dir.mktmpdir("smorg-rb-native") do |root|
        write_tree(root, "lib/alpha.rb" => "")
        plain = Gem::Specification.new("alpha", "1.0.0")
        built = Gem::Specification.new("alpha", "1.0.0") { |spec| spec.platform = "x86_64-linux" }

        expect(described_class.native_extension?(plain, root)).to be(false)
        expect(described_class.native_extension?(built, root)).to be(true)
        write_tree(root, "lib/alpha/alpha.so" => "")
        expect(described_class.native_extension?(plain, root)).to be(true)
      end
    end
  end

  describe ".diff_lockfiles" do
    it "returns upgrades sorted by gem name with classified sources and skips unchanged gems" do
      Dir.mktmpdir("smorg-rb-lock-diff") do |dir|
        before_path = File.join(dir, "base.lock")
        after_path = File.join(dir, "Gemfile.lock")
        File.write(before_path, base_lock)
        File.write(after_path, head_lock)

        upgrades = described_class.diff_lockfiles(before_path, after_path)

        expect(upgrades.map { |u| [u.name, u.before, u.after, u.source_kind] }).to eq([
          ["alpha", "1.0.0", "1.1.0", :rubygems],
          ["beta", "2.0.0", "2.1.0", :rubygems],
          ["gamma", "3.0.0", "3.1.0", :rubygems],
          ["git_gem", "1.0.0", "1.1.0", :git],
          ["local_gem", "0.1.0", "0.2.0", :path],
          ["native_ext", "1.0.0", "1.1.0", :rubygems]
        ])
      end
    end
  end

  describe ".parse_outdated and .outdated_upgrades" do
    it "parses `bundle outdated --parseable --filter-strict` output and preserves lockfile source metadata" do
      Dir.mktmpdir("smorg-rb-outdated") do |dir|
        lock_path = File.join(dir, "Gemfile.lock")
        File.write(lock_path, base_lock)
        File.write(File.join(dir, "Gemfile"), "source 'https://rubygems.org'\n")

        outdated_output = <<~OUT
          Fetching gem metadata from https://rubygems.org/..

          alpha (newest 1.2.0, installed 1.0.0, requested ~> 1.0)
          git_gem (newest 1.1.0, installed 1.0.0)
          unchanged (newest 1.0.0, installed 1.0.0)
        OUT

        calls = []
        runner = lambda do |env, *argv, chdir:|
          calls << [env, argv, chdir]
          [outdated_output, "", instance_double(Process::Status, exitstatus: 1)]
        end

        upgrades = described_class.outdated_upgrades(lockfile_path: lock_path, command_runner: runner)

        expect(calls.first[1]).to eq(%w[bundle outdated --parseable --filter-strict])
        expect(calls.first[0]["BUNDLE_GEMFILE"]).to eq(File.expand_path(File.join(dir, "Gemfile")))
        expect(upgrades.map { |u| [u.name, u.before, u.after, u.source_kind] }).to eq([
          ["alpha", "1.0.0", "1.2.0", :rubygems],
          ["git_gem", "1.0.0", "1.1.0", :git]
        ])
      end
    end

    it "raises ArgumentError when bundle outdated exits with an error status" do
      Dir.mktmpdir("smorg-rb-outdated-err") do |dir|
        lock_path = File.join(dir, "Gemfile.lock")
        File.write(lock_path, base_lock)
        runner = ->(_env, *_argv, chdir:) { ["", "Could not locate Gemfile", instance_double(Process::Status, exitstatus: 10)] }

        expect { described_class.outdated_upgrades(lockfile_path: lock_path, command_runner: runner) }
          .to raise_error(ArgumentError, /bundle outdated failed \(exit 10\)/)
      end
    end
  end

  describe ".analyze_lockfile_diff" do
    it "analyzes every upgrade using only require_paths, sorts by verdict, flags native/git/path limits, and reports worst exit code" do
      Dir.mktmpdir("smorg-rb-lock-analyze") do |dir|
        before_lock = File.join(dir, "base.lock")
        after_lock = File.join(dir, "Gemfile.lock")
        File.write(before_lock, base_lock)
        File.write(after_lock, head_lock)

        consumer = File.join(dir, "app")
        write_tree(consumer, {
          "app.rb" => <<~RUBY
            Alpha.call(1)
            Beta.run(1)
            Gamma.ok(1)
          RUBY
        })

        # Fake materialized gems:
        # - alpha: BREAKING (signature changed on called method)
        # - beta: BEHAVIORAL (body changed on called method)
        # - gamma: SAFE (only spec/ changed, which is outside require_paths)
        # - native_ext: UNKNOWN (native extension)
        # - git_gem / local_gem: UNKNOWN (out of scope git/path)
        gem_trees = {
          ["alpha", "1.0.0"] => {files: {"lib/alpha.rb" => "module Alpha; def self.call(a); a + 1; end; end\n"}, require_paths: ["lib"], native: false},
          ["alpha", "1.1.0"] => {files: {"lib/alpha.rb" => "module Alpha; def self.call(a, b:); a + b; end; end\n"}, require_paths: ["lib"], native: false},
          ["beta", "2.0.0"] => {files: {"lib/beta.rb" => "module Beta; def self.run(a); a + 1; end; end\n"}, require_paths: ["lib"], native: false},
          ["beta", "2.1.0"] => {files: {"lib/beta.rb" => "module Beta; def self.run(a); a * 2; end; end\n"}, require_paths: ["lib"], native: false},
          ["gamma", "3.0.0"] => {files: {"lib/gamma.rb" => "module Gamma; def self.ok(a); a; end; end\n", "spec/gamma_spec.rb" => "module Gamma; def self.ok(a); 1; end; end\n"}, require_paths: ["lib"], native: false},
          ["gamma", "3.1.0"] => {files: {"lib/gamma.rb" => "module Gamma; def self.ok(a); a; end; end\n", "spec/gamma_spec.rb" => "module Gamma; def self.ok(a, b:); 2; end; end\n"}, require_paths: ["lib"], native: false},
          ["native_ext", "1.0.0"] => {files: {"lib/native_ext.rb" => "module NativeExt; end\n"}, require_paths: ["lib"], native: true},
          ["native_ext", "1.1.0"] => {files: {"lib/native_ext.rb" => "module NativeExt; end\n"}, require_paths: ["lib"], native: true}
        }

        resolver = lambda do |name, version, source_uri:, workdir:|
          spec = gem_trees.fetch([name, version])
          root = File.join(workdir, "#{name}-#{version}")
          write_tree(root, spec[:files])
          described_class::MaterializedGem.new(
            root: root,
            require_paths: spec[:require_paths],
            native_extension: spec[:native]
          )
        end

        batch = described_class.analyze_lockfile_diff(
          before_path: before_lock,
          after_path: after_lock,
          consumer_path: consumer,
          source_resolver: resolver
        )

        expect(batch.verdict).to eq(:breaking)
        expect(batch.exit_code).to eq(2)
        expect(batch.limits).to eq(described_class::KNOWN_LIMITS)
        expect(batch.results.map { |r| [r.upgrade.name, r.verdict, r.status] }).to eq([
          ["alpha", :breaking, :analyzed],
          ["git_gem", :unknown, :skipped],
          ["local_gem", :unknown, :skipped],
          ["native_ext", :unknown, :skipped],
          ["beta", :behavioral, :analyzed],
          ["gamma", :safe, :analyzed]
        ])
        expect(batch.results.find { |r| r.upgrade.name == "native_ext" }.native_extension).to be(true)
        expect(batch.results.find { |r| r.upgrade.name == "gamma" }.report.verdict).to eq(:safe)
      end
    end
  end

  describe ".relative_require_paths" do
    it "prefers raw_require_paths and drops absolute extension directories added by RubyGems 4" do
      spec = instance_double(
        Gem::Specification,
        raw_require_paths: ["lib"],
        require_paths: ["lib", "/usr/lib/ruby/gems/4.0.0/extensions/x86_64-linux/4.0.0/cgi-0.4.1"]
      )
      expect(described_class.relative_require_paths(spec)).to eq(["lib"])

      fallback_spec = instance_double(Gem::Specification, require_paths: ["/abs/ext", "lib"])
      allow(fallback_spec).to receive(:respond_to?).with(:raw_require_paths).and_return(false)
      expect(described_class.relative_require_paths(fallback_spec)).to eq(["lib"])
    end
  end

  describe "CLI integration (Smorg::RB::Impact.run)" do
    it "runs --lockfile-before/--lockfile-after with --json and prints limits in text mode" do
      Dir.mktmpdir("smorg-rb-lock-cli") do |dir|
        before_lock = File.join(dir, "base.lock")
        after_lock = File.join(dir, "Gemfile.lock")
        File.write(before_lock, base_lock)
        File.write(after_lock, base_lock)

        out = StringIO.new
        err = StringIO.new
        status = Smorg::RB::Impact.run(
          ["--lockfile-before", before_lock, "--lockfile-after", after_lock, "--consumer", dir, "--json"],
          stdout: out,
          stderr: err
        )

        expect([status, err.string]).to eq([0, ""])
        payload = JSON.parse(out.string)
        expect(payload).to include(
          "mode" => "lockfile_diff",
          "verdict" => "SAFE",
          "gems" => [],
          "limits" => described_class::KNOWN_LIMITS
        )

        text_out = StringIO.new
        text_status = Smorg::RB::Impact.run(
          ["--lockfile-before", before_lock, "--lockfile-after", after_lock, "--consumer", dir],
          stdout: text_out,
          stderr: err
        )
        expect(text_status).to eq(0)
        expect(text_out.string).to include("Verdict: SAFE", "no gem upgrades found", "Known limits:", "Transitive upgrades:")
      end
    end

    it "rejects invalid lockfile flag combinations with exit 4" do
      err = StringIO.new
      status = Smorg::RB::Impact.run(["--lockfile", "Gemfile.lock"], stdout: StringIO.new, stderr: err)
      expect(status).to eq(4)
      expect(err.string).to include("--lockfile requires --outdated")

      err2 = StringIO.new
      status2 = Smorg::RB::Impact.run(["--before", "a", "--after", "b", "--lockfile-before", "c", "--lockfile-after", "d"], stdout: StringIO.new, stderr: err2)
      expect(status2).to eq(4)
      expect(err2.string).to include("cannot combine")
    end
  end
end
