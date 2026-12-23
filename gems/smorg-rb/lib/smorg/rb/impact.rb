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
      IGNORED_DIRS = %w[.git node_modules target vendor tmp].freeze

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

        opts[:exit_code] ? report.exit_code : 0
      rescue OptionParser::ParseError, ArgumentError, SystemCallError => e
        stderr.puts("smorg-rb impact: #{e.message}")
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

      def collect_ruby_files(path)
        return path.extname == ".rb" ? [path] : [] if path.file?

        files = []
        path.each_child do |child|
          next if child.symlink?
          next if IGNORED_DIRS.include?(child.basename.to_s)

          if child.directory?
            files.concat(collect_ruby_files(child))
          elsif child.file? && child.extname == ".rb"
            files << child
          end
        end
        files
      end
      private_class_method :collect_ruby_files

      def parse_options(argv, stdout:)
        opts = {format: "text", exit_code: true}
        parser = OptionParser.new do |o|
          o.banner = "Usage: smorg-rb impact --before <path> --after <path> --consumer <path> [--format text|json]"
          o.on("--before PATH", "--from PATH", "Dependency before-upgrade path") { |v| opts[:before] = v }
          o.on("--after PATH", "--to PATH", "Dependency after-upgrade path") { |v| opts[:after] = v }
          o.on("--consumer PATH", "Consumer codebase path") { |v| opts[:consumer] = v }
          o.on("--format FORMAT", "Output format: text or json") { |v| opts[:format] = v }
          o.on("--json", "Output JSON report") { opts[:format] = "json" }
          o.on("--lang LANG", %w[auto ruby], "Language (auto or ruby)") { |lang| opts[:lang] = lang }
          o.on("--exit-code", "Exit with verdict code") { opts[:exit_code] = true }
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

      def print_text_report(report, stdout:)
        stdout.puts("Verdict: #{report.verdict.to_s.upcase}")
        stdout.puts(report.summary)
        report.uncertainties.each { |reason| stdout.puts("  - #{reason}") }
        unless report.affected_calls.empty?
          stdout.puts("\nAffected call sites:")
          report.affected_calls.each do |a|
            via = a.change.via ? " (via #{a.change.via})" : ""
            stdout.puts(
              "  - #{a.call.file}:#{a.call.line} calls #{a.call.name} -> " \
              "#{a.change.kind} on #{a.change.symbol_id}#{via} [#{a.matched_by}]"
            )
          end
        end
        unless report.dynamic_escapes.empty?
          stdout.puts("\nDynamic escapes:")
          report.dynamic_escapes.each do |e|
            stdout.puts("  - #{e.file}:#{e.line} [#{e.kind}] #{e.snippet}")
          end
        end
      end
      private_class_method :print_text_report
    end
  end
end
