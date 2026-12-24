# frozen_string_literal: true

require "digest"
require "fileutils"
require "json"
require "open3"
require "pathname"
require "rubygems/package"
require "tmpdir"

module Smorg
  module RB
    module Impact
      # Runs a pinned manifest of real gem upgrade pairs (name, before/after
      # versions, SHA-256 digests, and small consumer snippets) and tallies
      # verdicts and uncertainty categories.
      module Corpus
        Entry = Data.define(:name, :before, :before_sha256, :after, :after_sha256, :consumer) do
          def to_h
            {
              name: name,
              before: before,
              before_sha256: before_sha256,
              after: after,
              after_sha256: after_sha256,
              consumer: consumer
            }
          end
        end

        EntryResult = Data.define(:name, :before, :after, :verdict, :strict_verdict, :affected_calls_count, :unchecked_checks, :elapsed_ms) do
          def to_h
            {
              name: name,
              before: before,
              after: after,
              verdict: verdict.to_s.upcase,
              strict_verdict: strict_verdict.to_s.upcase,
              affected_calls_count: affected_calls_count,
              unchecked_checks: unchecked_checks,
              elapsed_ms: elapsed_ms
            }
          end
        end

        Tally = Data.define(:total, :verdict_counts, :strict_verdict_counts, :uncertainty_counts, :results) do
          def to_h
            {
              total: total,
              verdict_counts: verdict_counts,
              strict_verdict_counts: strict_verdict_counts,
              uncertainty_counts: uncertainty_counts,
              results: results.map(&:to_h)
            }
          end

          def to_text
            lines = ["Corpus: #{total} gem upgrade pair(s)"]
            lines << "Verdicts: #{format_counts(verdict_counts)}"
            lines << "Strict verdicts: #{format_counts(strict_verdict_counts)}"
            lines << "Uncertainty categories:"
            if uncertainty_counts.empty?
              lines << "  (none)"
            else
              uncertainty_counts.each { |check, count| lines << "  #{check}: #{count}" }
            end
            lines << ""
            results.each do |res|
              checks = res.unchecked_checks.empty? ? "" : " [#{res.unchecked_checks.join(", ")}]"
              lines << format("  %-10s %-10s %-20s %s -> %s%s", res.verdict.to_s.upcase, res.strict_verdict.to_s.upcase, res.name, res.before, res.after, checks)
            end
            lines.join("\n")
          end

          private

          def format_counts(counts)
            %w[BREAKING UNKNOWN BEHAVIORAL SAFE].filter_map do |key|
              val = counts[key]
              "#{key}=#{val}" if val&.positive?
            end.join(", ")
          end
        end

        module_function

        def load_manifest(path)
          data = JSON.parse(File.read(path.to_s))
          entries = data.is_a?(Hash) ? data.fetch("entries") : data
          entries.map do |raw|
            Entry.new(
              name: raw.fetch("name"),
              before: raw.fetch("before"),
              before_sha256: raw.fetch("before_sha256"),
              after: raw.fetch("after"),
              after_sha256: raw.fetch("after_sha256"),
              consumer: raw.fetch("consumer")
            )
          end
        end

        def run(entries, cache_dir: nil, source_resolver: nil)
          resolver = source_resolver || method(:fetch_and_verify_gem)
          results = Dir.mktmpdir("smorg-rb-impact-corpus") do |workdir|
            gem_cache = cache_dir || File.join(workdir, "cache")
            FileUtils.mkdir_p(gem_cache)
            entries.map do |entry|
              evaluate_entry(entry, workdir: workdir, cache_dir: gem_cache, resolver: resolver)
            end
          end

          tally_results(results)
        end

        def tally_results(results)
          verdict_counts = Hash.new(0)
          strict_counts = Hash.new(0)
          uncertainty_counts = Hash.new(0)

          results.each do |res|
            verdict_counts[res.verdict.to_s.upcase] += 1
            strict_counts[res.strict_verdict.to_s.upcase] += 1
            res.unchecked_checks.each { |check| uncertainty_counts[check] += 1 }
          end

          sorted_uncertainties = uncertainty_counts.sort_by { |check, count| [-count, check] }.to_h
          Tally.new(
            total: results.size,
            verdict_counts: verdict_counts,
            strict_verdict_counts: strict_counts,
            uncertainty_counts: sorted_uncertainties,
            results: results
          )
        end

        def evaluate_entry(entry, workdir:, cache_dir:, resolver:)
          started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
          before_gem = resolver.call(
            entry.name, entry.before,
            expected_sha256: entry.before_sha256,
            cache_dir: cache_dir,
            workdir: File.join(workdir, "#{entry.name}-#{entry.before}")
          )
          after_gem = resolver.call(
            entry.name, entry.after,
            expected_sha256: entry.after_sha256,
            cache_dir: cache_dir,
            workdir: File.join(workdir, "#{entry.name}-#{entry.after}")
          )

          before_facts = collect_require_path_facts(before_gem)
          after_facts = collect_require_path_facts(after_gem)
          consumer_facts = [Prism::Merge::ImpactExtractor.extract(entry.consumer, file: "consumer.rb")]

          report = Ast::Merge::Impact.analyze(
            before: before_facts,
            after: after_facts,
            consumer: consumer_facts
          )
          elapsed_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000.0).round(1)
          unchecked_checks = report.findings
            .select { |finding| finding.level == :unchecked }
            .map { |finding| finding.check.to_s }
            .uniq
            .sort

          EntryResult.new(
            name: entry.name,
            before: entry.before,
            after: entry.after,
            verdict: report.verdict,
            strict_verdict: report.strict_verdict,
            affected_calls_count: report.affected_calls.size,
            unchecked_checks: unchecked_checks,
            elapsed_ms: elapsed_ms
          )
        end
        private_class_method :evaluate_entry

        def collect_require_path_facts(materialized)
          roots = Array(materialized.require_paths).map do |rel|
            File.join(materialized.root.to_s, rel.to_s)
          end.select { |dir| File.exist?(dir) }
          roots = [materialized.root.to_s] if roots.empty?
          Impact.collect_facts_for_paths(roots, base_root: materialized.root.to_s)
        end
        private_class_method :collect_require_path_facts

        def fetch_and_verify_gem(name, version, expected_sha256:, cache_dir:, workdir:, command_runner: method(:default_capture))
          gem_filename = "#{name}-#{version}.gem"
          cached_gem = File.join(cache_dir, gem_filename)

          unless File.file?(cached_gem)
            _out, err, status = command_runner.call({}, "gem", "fetch", name, "-v", version, chdir: cache_dir)
            unless status_success?(status)
              raise "gem fetch #{name} #{version} failed: #{err.to_s.strip}"
            end
          end

          raise "missing fetched gem archive: #{cached_gem}" unless File.file?(cached_gem)

          actual_sha256 = Digest::SHA256.file(cached_gem).hexdigest
          if expected_sha256 && !expected_sha256.empty? && actual_sha256 != expected_sha256
            raise ArgumentError, "SHA-256 mismatch for #{gem_filename}: expected #{expected_sha256}, got #{actual_sha256}"
          end

          spec = Gem::Package.new(cached_gem).spec
          FileUtils.mkdir_p(workdir)
          _u_out, u_err, u_status = command_runner.call({}, "gem", "unpack", cached_gem, "--target", workdir, chdir: workdir)
          unless status_success?(u_status)
            raise "gem unpack #{name} #{version} failed: #{u_err.to_s.strip}"
          end

          unpacked_root = Dir.children(workdir).map { |child| File.join(workdir, child) }.find { |p| File.directory?(p) }
          raise "gem unpack #{name} #{version} produced no directory" unless unpacked_root

          Lockfile::MaterializedGem.new(
            root: unpacked_root,
            require_paths: spec.require_paths.empty? ? ["lib"] : spec.require_paths,
            native_extension: !spec.extensions.empty?
          )
        end

        def status_success?(status)
          status.respond_to?(:success?) ? status.success? : status.to_i.zero?
        end
        private_class_method :status_success?

        def default_capture(env, *argv, chdir:)
          Open3.capture3(env, *argv, chdir: chdir)
        end
        private_class_method :default_capture
      end
    end
  end
end
