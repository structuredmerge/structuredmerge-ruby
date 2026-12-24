# frozen_string_literal: true

require "json"
require "optparse"
require "pathname"
require "ast/merge"
require "prism/merge"
require_relative "impact/corpus"
require_relative "impact/lockfile"

module Smorg
  module RB
    # Thin CLI shell for `smorg-rb impact`.
    #
    # All parsing, canonical AST fingerprinting, symbol extraction, diffing,
    # transitive callee propagation, and verdict classification live in the SM
    # toolkit (TreeHaver, Prism::Merge::FileAnalysis, Prism::Merge::NodeWrapper,
    # Prism::Merge::ImpactExtractor, Ast::Merge::Impact).
    module Impact
      # Skipped at any depth.
      IGNORED_DIRS = %w[.git node_modules].freeze
      # Skipped only directly under a scanned root, where they hold build output
      # or third-party code rather than the project's own sources.
      IGNORED_ROOT_DIRS = %w[target vendor tmp].freeze
      RUBY_EXTENSIONS = %w[.rb .rake .gemspec .ru].freeze
      RUBY_BASENAMES = %w[Rakefile Gemfile].freeze

      module_function

      def run(argv, stdout: $stdout, stderr: $stderr)
        opts = parse_options(argv, stdout: stdout)
        return 0 if opts == :help

        if opts[:mode] == :lockfile_diff || opts[:mode] == :outdated
          return run_lockfile_mode(opts, stdout: stdout)
        end
        return run_corpus_mode(opts, stdout: stdout) if opts[:mode] == :corpus
        return run_api_mode(opts, stdout: stdout) if opts[:mode] == :api

        before_facts = collect_facts(opts[:before])
        after_facts = collect_facts(opts[:after])
        consumer_facts = collect_facts(opts[:consumer])

        report = Ast::Merge::Impact.analyze(
          before: before_facts,
          after: after_facts,
          consumer: consumer_facts
        )

        if opts[:format] == "json"
          stdout.puts(JSON.pretty_generate(report.to_h))
        else
          print_text_report(report, stdout: stdout)
        end

        report.exit_code(strict: opts[:strict])
      rescue OptionParser::ParseError, ArgumentError, SystemCallError => e
        stderr.puts("smorg-rb impact: #{e.message}")
        4
      rescue => e
        # A crash must never look like a verdict: Ruby's default exit status for
        # an uncaught exception is 1, which is BEHAVIORAL.
        stderr.puts("smorg-rb impact: internal error: #{e.class}: #{e.message}")
        4
      end

      def run_lockfile_mode(opts, stdout:)
        batch_report = if opts[:mode] == :lockfile_diff
          Lockfile.analyze_lockfile_diff(
            before_path: opts[:lockfile_before],
            after_path: opts[:lockfile_after],
            consumer_path: opts[:consumer]
          )
        else
          Lockfile.analyze_outdated(
            lockfile_path: opts[:lockfile],
            consumer_path: opts[:consumer]
          )
        end

        if opts[:format] == "json"
          stdout.puts(JSON.pretty_generate(batch_report.to_h))
        else
          print_lockfile_text_report(batch_report, stdout: stdout)
        end

        batch_report.exit_code(strict: opts[:strict])
      end
      private_class_method :run_lockfile_mode

      # What changed in the public API between two versions, with no
      # consumer. Exit 0, or 3 when a file could not be parsed.
      def run_api_mode(opts, stdout:)
        report = Ast::Merge::Impact.api(
          before: collect_facts(opts[:before]), after: collect_facts(opts[:after]), internal: opts[:internal]
        )
        if opts[:format] == "json"
          stdout.puts(JSON.pretty_generate(report.to_h))
        else
          stdout.puts(report.summary)
          report.parse_errors.each { |error| stdout.puts("  #{error}") }
          report.facts.each do |fact|
            where = fact.file ? " (#{[fact.file, fact.line].compact.join(":")})" : ""
            moved = (fact.before || fact.after) ? "  #{fact.before || "-"} -> #{fact.after || "-"}" : ""
            stdout.puts("  #{fact.kind.ljust(26)} #{fact.symbol}#{where}#{moved}#{fact.detail && "  [#{fact.detail}]"}")
          end
        end
        report.parse_errors.empty? ? 0 : 3
      end
      private_class_method :run_api_mode

      def run_corpus_mode(opts, stdout:)
        entries = Corpus.load_manifest(opts[:corpus])
        tally = Corpus.run(entries, cache_dir: opts[:cache_dir])

        if opts[:format] == "json"
          stdout.puts(JSON.pretty_generate(tally.to_h))
        else
          stdout.puts(tally.to_text)
        end

        0
      end
      private_class_method :run_corpus_mode

      def analyze_paths(before:, after:, consumer:)
        Ast::Merge::Impact.analyze(
          before: collect_facts(before),
          after: collect_facts(after),
          consumer: collect_facts(consumer)
        )
      end

      def collect_facts_for_paths(paths)
        Array(paths).flat_map do |root_path|
          root = Pathname.new(root_path.to_s)
          raise ArgumentError, "path does not exist: #{root}" unless root.exist?

          files = collect_ruby_files(root).sort
          files.map do |file_path|
            rel = if root.file?
              file_path.basename.to_s
            else
              file_path.relative_path_from(root).to_s
            end
            Prism::Merge::ImpactExtractor.extract(file_path.read, file: rel)
          end
        end
      end

      def collect_facts(root_path)
        collect_facts_for_paths([root_path])
      end
      private_class_method :collect_facts

      def collect_ruby_files(path, root: true)
        return (ruby_file?(path) || root) ? [path] : [] if path.file?

        files = []
        path.each_child do |child|
          next if child.symlink?

          name = child.basename.to_s
          if child.directory?
            next if IGNORED_DIRS.include?(name) || (root && IGNORED_ROOT_DIRS.include?(name))

            files.concat(collect_ruby_files(child, root: false))
          elsif child.file? && ruby_file?(child)
            files << child
          end
        end
        files
      end
      private_class_method :collect_ruby_files

      def ruby_file?(path)
        RUBY_EXTENSIONS.include?(path.extname) || RUBY_BASENAMES.include?(path.basename.to_s)
      end
      private_class_method :ruby_file?

      def parse_options(argv, stdout:)
        opts = {format: "text", strict: false, outdated: false, api: false, internal: []}
        parser = OptionParser.new do |o|
          o.banner = <<~BANNER.chomp
            Usage:
              smorg-rb impact --before PATH --after PATH --consumer PATH [--lang ruby] [--json] [--strict]
              smorg-rb impact --api --before PATH --after PATH [--internal NAMESPACE]... [--json]
              smorg-rb impact --lockfile-before PATH --lockfile-after PATH [--consumer PATH] [--json] [--strict]
              smorg-rb impact --lockfile PATH --outdated [--consumer PATH] [--json] [--strict]
              smorg-rb impact --corpus MANIFEST [--cache-dir DIR] [--json]
          BANNER
          o.on("--before PATH", "--from PATH", "Dependency before-upgrade path") { |v| opts[:before] = v }
          o.on("--after PATH", "--to PATH", "Dependency after-upgrade path") { |v| opts[:after] = v }
          o.on("--api", "Report public API changes between --before and --after, with no consumer") { opts[:api] = true }
          o.on("--internal NAMESPACE", "With --api: a namespace that is not public API (repeatable)") { |v| opts[:internal] << v }
          o.on("--lockfile PATH", "Gemfile.lock path (for --outdated mode)") { |v| opts[:lockfile] = v }
          o.on("--lockfile-before PATH", "Base Gemfile.lock path (PR diff mode)") { |v| opts[:lockfile_before] = v }
          o.on("--lockfile-after PATH", "Head Gemfile.lock path (PR diff mode)") { |v| opts[:lockfile_after] = v }
          o.on("--outdated", "Analyze upgrades reported by `bundle outdated --parseable --filter-strict`") { opts[:outdated] = true }
          o.on("--corpus MANIFEST", "Run a pinned real-gem upgrade corpus manifest and tally uncertainty categories") { |v| opts[:corpus] = v }
          o.on("--cache-dir DIR", "Cache directory for downloaded .gem archives in --corpus mode") { |v| opts[:cache_dir] = v }
          o.on("--consumer PATH", "Consumer codebase path (defaults to lockfile directory in lockfile modes)") { |v| opts[:consumer] = v }
          o.on("--format FORMAT", "Output format: text or json") { |v| opts[:format] = v }
          o.on("--json", "Output JSON report") { opts[:format] = "json" }
          o.on("--strict", "Exit 3 (UNKNOWN) when anything could not be checked") { opts[:strict] = true }
          o.on("--lang LANG", %w[auto ruby], "Language (smorg-rb analyzes Ruby only)")
          o.on("-h", "--help", "Show help") do
            stdout.puts(o)
            return :help
          end
        end
        remaining = parser.parse!(argv.dup)
        raise ArgumentError, "unexpected arguments" unless remaining.empty?
        raise ArgumentError, "invalid format" unless %w[text json].include?(opts[:format])

        validate_mode_options!(opts)
        opts
      end
      private_class_method :parse_options

      def validate_mode_options!(opts)
        has_paths = !opts[:before].nil? || !opts[:after].nil?
        has_lockfile_diff = !opts[:lockfile_before].nil? || !opts[:lockfile_after].nil?
        has_outdated = opts[:outdated] || !opts[:lockfile].nil?
        has_corpus = !opts[:corpus].nil?

        modes = [has_paths, has_lockfile_diff, has_outdated, has_corpus].count(true)
        raise ArgumentError, "--api requires --before and --after" if opts[:api] && (has_lockfile_diff || has_outdated || has_corpus)
        raise ArgumentError, "cannot combine --before/--after, --lockfile-before/--lockfile-after, --lockfile/--outdated, and --corpus" if modes > 1

        if has_corpus
          opts[:mode] = :corpus
        elsif has_lockfile_diff
          raise ArgumentError, "missing required --lockfile-before <path>" unless opts[:lockfile_before]
          raise ArgumentError, "missing required --lockfile-after <path>" unless opts[:lockfile_after]

          opts[:mode] = :lockfile_diff
        elsif has_outdated
          raise ArgumentError, "--lockfile requires --outdated (or use --lockfile-before/--lockfile-after)" unless opts[:outdated]

          opts[:lockfile] ||= "Gemfile.lock"
          opts[:mode] = :outdated
        elsif opts[:api]
          raise ArgumentError, "--api takes no --consumer" if opts[:consumer]

          %i[before after].each do |key|
            raise ArgumentError, "missing required --#{key} <path>" unless opts[key]
          end
          opts[:mode] = :api
        else
          raise ArgumentError, "--internal requires --api" if opts[:internal].any?

          %i[before after consumer].each do |key|
            raise ArgumentError, "missing required --#{key} <path>" unless opts[key]
          end
          opts[:mode] = :paths
        end
      end
      private_class_method :validate_mode_options!

      SECTIONS = {
        breaks: ["🛑", "BREAKS"],
        changed: ["⚠️", "BEHAVIOR CHANGED"],
        unchecked: ["❓", "COULD NOT CHECK"],
        ruled_out: ["✅", "RULED OUT"]
      }.freeze
      HEADLINES = {
        breaking: "🛑 BREAKS", behavioral: "⚠️ BEHAVIOR CHANGED", safe: "✅ NO CHANGES FOUND", unknown: "❓ COULD NOT COMPARE"
      }.freeze
      # Call sites listed under one finding before the rest are counted.
      SITES_SHOWN = 5

      def print_lockfile_text_report(batch_report, stdout:)
        stdout.puts("Verdict: #{batch_report.verdict.to_s.upcase}")
        stdout.puts(batch_report.summary)
        stdout.puts(HEADLINES.fetch(batch_report.verdict))

        unless batch_report.results.empty?
          stdout.puts("")
          batch_report.results.each do |res|
            detail = res.note || res.report&.summary.to_s
            stdout.puts(format("  %-10s  %-24s  %s -> %s  %s", res.verdict.to_s.upcase, res.upgrade.name, res.upgrade.before, res.upgrade.after, detail).rstrip)
          end
        end

        stdout.puts("\nKnown limits:")
        batch_report.limits.each { |limit| stdout.puts("  - #{limit}") }
      end
      private_class_method :print_lockfile_text_report

      def print_text_report(report, stdout:)
        stdout.puts("Verdict: #{report.verdict.to_s.upcase}")
        stdout.puts(report.summary)
        unchecked = report.findings.count { |finding| finding.level == :unchecked }
        headline = HEADLINES.fetch(report.verdict)
        headline += ", ❓ #{unchecked} not checked" if unchecked.positive? && report.verdict != :unknown
        stdout.puts(headline)
        SECTIONS.each do |level, (mark, title)|
          found = report.findings.select { |finding| finding.level == level }
          stdout.puts("\n#{mark} #{title} (#{found.size})")
          found.each do |finding|
            stdout.puts("  - #{finding.message}")
            finding.sites.first(SITES_SHOWN).each { |site| stdout.puts("      #{site[:file]}:#{site[:line]}") }
            extra = finding.sites.size - SITES_SHOWN
            stdout.puts("      and #{extra} more") if extra.positive?
          end
        end
      end
      private_class_method :print_text_report
    end
  end
end
