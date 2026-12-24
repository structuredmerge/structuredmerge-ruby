# frozen_string_literal: true

require "json"
require "optparse"
require "pathname"
require "ast/merge"
require "prism/merge"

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

      def analyze_paths(before:, after:, consumer:)
        Ast::Merge::Impact.analyze(
          before: collect_facts(before),
          after: collect_facts(after),
          consumer: collect_facts(consumer)
        )
      end

      def collect_facts(root_path)
        root = Pathname.new(root_path.to_s)
        raise ArgumentError, "path does not exist: #{root}" unless root.exist?

        files = collect_ruby_files(root).sort
        files.map do |file_path|
          rel = root.file? ? file_path.basename.to_s : file_path.relative_path_from(root).to_s
          Prism::Merge::ImpactExtractor.extract(file_path.read, file: rel)
        end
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
        opts = {format: "text", strict: false}
        parser = OptionParser.new do |o|
          o.banner = "Usage: smorg-rb impact --before PATH --after PATH --consumer PATH [--lang ruby] [--json] [--strict]"
          o.on("--before PATH", "--from PATH", "Dependency before-upgrade path") { |v| opts[:before] = v }
          o.on("--after PATH", "--to PATH", "Dependency after-upgrade path") { |v| opts[:after] = v }
          o.on("--consumer PATH", "Consumer codebase path") { |v| opts[:consumer] = v }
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

        %i[before after consumer].each do |key|
          raise ArgumentError, "missing required --#{key} <path>" unless opts[key]
        end

        opts
      end
      private_class_method :parse_options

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
