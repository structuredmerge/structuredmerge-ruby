# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "tmpdir"

RSpec.describe Smorg::RB::Impact::Corpus do
  let(:manifest_path) { File.expand_path("../../../fixtures/impact_corpus.json", __dir__) }

  def write_tree(root, files)
    files.each do |rel, content|
      path = File.join(root, rel)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, content)
    end
  end

  describe ".load_manifest" do
    it "loads the pinned 20-pair real-gem manifest with SHA-256 digests and consumer snippets" do
      entries = described_class.load_manifest(manifest_path)

      expect(entries.size).to be >= 20
      entries.each do |entry|
        expect(entry.name).not_to be_empty
        expect(entry.before).not_to be_empty
        expect(entry.after).not_to be_empty
        expect(entry.before).not_to eq(entry.after)
        expect(entry.before_sha256).to match(/\A[0-9a-f]{64}\z/)
        expect(entry.after_sha256).to match(/\A[0-9a-f]{64}\z/)
        expect(entry.consumer).not_to be_empty
      end
    end
  end

  describe ".fetch_and_verify_gem" do
    it "rejects a cached gem whose SHA-256 does not match the pinned manifest" do
      Dir.mktmpdir("smorg-rb-corpus-sha") do |dir|
        cache = File.join(dir, "cache")
        FileUtils.mkdir_p(cache)
        File.write(File.join(cache, "demo-1.0.0.gem"), "corrupted-bytes")

        expect {
          described_class.fetch_and_verify_gem(
            "demo", "1.0.0",
            expected_sha256: "0" * 64,
            cache_dir: cache,
            workdir: File.join(dir, "work")
          )
        }.to raise_error(ArgumentError, /SHA-256 mismatch for demo-1\.0\.0\.gem/)
      end
    end
  end

  describe ".run and .tally_results" do
    it "tallies verdicts, strict verdicts, and uncertainty categories across entries" do
      entries = [
        described_class::Entry.new(
          name: "alpha", before: "1.0.0", before_sha256: "a" * 64,
          after: "1.1.0", after_sha256: "b" * 64,
          consumer: "Alpha.call(1)\n"
        ),
        described_class::Entry.new(
          name: "beta", before: "1.0.0", before_sha256: "c" * 64,
          after: "1.1.0", after_sha256: "d" * 64,
          consumer: "Beta.public_send(m)\n"
        )
      ]

      trees = {
        ["alpha", "1.0.0"] => {"lib/alpha.rb" => "module Alpha; def self.call(x); x + 1; end; end\n"},
        ["alpha", "1.1.0"] => {"lib/alpha.rb" => "module Alpha; def self.call(x, y:); x + y; end; end\n"},
        ["beta", "1.0.0"] => {"lib/beta.rb" => "module Beta; def self.foo; 1; end; end\n"},
        ["beta", "1.1.0"] => {"lib/beta.rb" => "module Beta; def self.foo; 2; end; end\n"}
      }

      resolver = lambda do |name, version, expected_sha256:, cache_dir:, workdir:|
        root = File.join(workdir, "#{name}-#{version}")
        write_tree(root, trees.fetch([name, version]))
        Smorg::RB::Impact::Lockfile::MaterializedGem.new(root: root, require_paths: ["lib"], native_extension: false)
      end

      tally = described_class.run(entries, source_resolver: resolver)

      expect(tally.total).to eq(2)
      expect(tally.verdict_counts).to eq("BREAKING" => 1, "SAFE" => 1)
      expect(tally.strict_verdict_counts).to eq("BREAKING" => 1, "UNKNOWN" => 1)
      expect(tally.uncertainty_counts).to eq("dynamic_dispatch" => 1)
      expect(tally.to_text).to include("Corpus: 2 gem upgrade pair(s)", "dynamic_dispatch: 1", "alpha", "beta")
    end
  end

  describe "CLI integration (--corpus)" do
    it "runs --corpus in text and --json modes and rejects combining --corpus with other modes" do
      fake_tally = described_class::Tally.new(
        total: 1,
        verdict_counts: {"SAFE" => 1},
        strict_verdict_counts: {"SAFE" => 1},
        uncertainty_counts: {},
        results: [
          described_class::EntryResult.new(
            name: "addressable", before: "2.8.6", after: "2.8.7",
            verdict: :safe, strict_verdict: :safe,
            affected_calls_count: 0, unchecked_checks: [], elapsed_ms: 12.3
          )
        ]
      )
      allow(described_class).to receive(:run).and_return(fake_tally)

      out = StringIO.new
      err = StringIO.new
      status = Smorg::RB::Impact.run(["--corpus", manifest_path, "--json"], stdout: out, stderr: err)
      expect([status, err.string]).to eq([0, ""])
      expect(JSON.parse(out.string)).to include("total" => 1, "verdict_counts" => {"SAFE" => 1})

      text_out = StringIO.new
      text_status = Smorg::RB::Impact.run(["--corpus", manifest_path], stdout: text_out, stderr: err)
      expect(text_status).to eq(0)
      expect(text_out.string).to include("Corpus: 1 gem upgrade pair(s)", "addressable")

      bad_err = StringIO.new
      bad_status = Smorg::RB::Impact.run(["--corpus", manifest_path, "--outdated"], stdout: StringIO.new, stderr: bad_err)
      expect(bad_status).to eq(4)
      expect(bad_err.string).to include("cannot combine")
    end
  end

  describe "file naming" do
    # `require "dep"` names `dep.rb` on the gem's require path, wherever in
    # the gem that path is. concurrent-ruby's is `lib/concurrent-ruby`.
    it "names gem files from their require path so a consumer's require finds them" do
      inner = ->(n) { "module Dep\n  class Inner\n    LIST = []\n    LIST << #{n}\n  end\nend\n" }
      trees = {
        "1.0.0" => {
          "lib/dep-ruby/dep.rb" => "require \"dep/inner\"\nmodule Dep; def self.a = 1; end\n",
          "lib/dep-ruby/dep/inner.rb" => inner.call(1)
        },
        "1.1.0" => {
          "lib/dep-ruby/dep.rb" => "require \"dep/inner\"\nrequire \"dep/helper\"\nmodule Dep; def self.a = 1; end\n",
          "lib/dep-ruby/dep/inner.rb" => inner.call(2),
          "lib/dep-ruby/dep/helper.rb" => "module Dep; module Helper; end; end\n"
        }
      }
      resolver = lambda do |name, version, expected_sha256:, cache_dir:, workdir:|
        root = File.join(workdir, "#{name}-#{version}")
        write_tree(root, trees.fetch(version))
        Smorg::RB::Impact::Lockfile::MaterializedGem.new(root: root, require_paths: ["lib/dep-ruby"], native_extension: false)
      end
      entry = described_class::Entry.new(
        name: "dep", before: "1.0.0", before_sha256: "a" * 64, after: "1.1.0", after_sha256: "b" * 64,
        consumer: "require \"dep\"\nDep.a\n"
      )

      result = described_class.run([entry], source_resolver: resolver).results.first

      # The changed file is one the consumer requires, so its load-time code
      # is a change in behaviour. The new require names a file of the gem,
      # not an outside library.
      expect([result.verdict, result.unchecked_checks]).to eq([:behavioral, []])
    end
  end

  # Opt in with SMORG_IMPACT_CORPUS=1: this downloads 40 gems. The bounds are
  # loose on purpose. They hold the corpus to "mostly decided", not to a
  # verdict per gem. SMORG_IMPACT_CORPUS_RUST names a `smorg` binary to hold
  # to the same answers.
  if ENV["SMORG_IMPACT_CORPUS"] == "1"
    describe "live pinned corpus" do
      it "fetches, verifies SHA-256, and analyzes every manifest entry within loose bounds" do
        entries = described_class.load_manifest(manifest_path)
        Dir.mktmpdir("smorg-rb-corpus-spec") do |dir|
          cache = ENV["SMORG_IMPACT_CORPUS_CACHE"] || File.join(dir, "cache")
          FileUtils.mkdir_p(cache)
          gems = {}
          resolver = lambda do |name, version, expected_sha256:, **|
            gems[[name, version]] ||= described_class.fetch_and_verify_gem(
              name, version, expected_sha256: expected_sha256, cache_dir: cache, workdir: File.join(dir, "#{name}-#{version}")
            )
          end
          tally = described_class.run(entries, source_resolver: resolver)

          expect(tally.total).to eq(entries.size)
          expect(tally.verdict_counts.values.sum).to eq(entries.size)
          expect(tally.uncertainty_counts.keys - Ast::Merge::Impact::CHECKS.keys.map(&:to_s)).to be_empty
          # Unchecked code never decides the default verdict, so it is always an answer.
          expect(tally.verdict_counts.fetch("UNKNOWN", 0)).to eq(0)
          expect(tally.verdict_counts.fetch("SAFE", 0)).to be >= entries.size / 4
          # Strict mode must not answer UNKNOWN for every gem.
          expect(tally.strict_verdict_counts.fetch("UNKNOWN", 0)).to be <= entries.size * 9 / 10

          rust = ENV["SMORG_IMPACT_CORPUS_RUST"]
          next unless rust

          compared = entries.filter_map do |entry|
            roots = [entry.before, entry.after].map do |version|
              gem = gems.fetch([entry.name, version])
              paths = gem.require_paths.map { |rel| File.join(gem.root, rel) }.select { |path| File.directory?(path) }
              paths.first if paths.size == 1
            end
            # The Rust CLI takes one directory a side.
            next unless roots.all?

            consumer = File.join(dir, "#{entry.name}-consumer")
            FileUtils.mkdir_p(consumer)
            File.write(File.join(consumer, "consumer.rb"), entry.consumer)
            out, err, _status = Open3.capture3(rust, "impact", "--before", roots[0], "--after", roots[1], "--consumer", consumer, "--lang", "ruby", "--json")
            report = JSON.parse(out, symbolize_names: false)
            unchecked = report.fetch("findings").select { |finding| finding.fetch("level") == "unchecked" }.map { |finding| finding.fetch("check") }.uniq.sort
            ruby = tally.results.find { |result| result.name == entry.name }
            expect([entry.name, report.fetch("verdict"), report.fetch("strict_verdict"), unchecked, err[/panicked.*/]])
              .to eq([entry.name, ruby.verdict.to_s.upcase, ruby.strict_verdict.to_s.upcase, ruby.unchecked_checks, nil])
            entry.name
          end
          expect(compared.size).to be >= entries.size / 2
        end
      end
    end
  end
end
