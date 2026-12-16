# frozen_string_literal: true

require "parslet"
require "strscan"

module Ast
  module Merge
    module Comment
      # Parses single source lines for hash-style comments while respecting
      # quoted regions. This is intended for ambiguous inline `#` syntaxes
      # where a simple regex becomes brittle.
      class QuotedHashLineParser
        # Matches a full-line hash comment (optional leading whitespace, `#`, optional single space, text).
        FULL_LINE_COMMENT_REGEX = /\A(\s*)# ?(.*)\z/m
        NON_SPECIAL_CHARS_REGEX = /[^"'\\#]+/
        DOUBLE_QUOTED_REGEX = /"(?:\\.|[^"])*"/m
        SINGLE_QUOTED_REGEX = /'[^']*'/m
        LEADING_WHITESPACE_REGEX = /\A\s*/

        # Normalized result from parsing a line.
        Result = Struct.new(:kind, :indent, :text, :raw, :column, keyword_init: true) do
          def full_line?
            kind == :full_line
          end

          def inline?
            kind == :inline
          end
        end

        # Parslet grammar for finding the first `#` outside quoted segments.
        # Kept for backwards compatibility; {#parse} uses a single-pass scanner
        # with identical semantics to avoid per-line Parslet overhead.
        class Grammar < Parslet::Parser
          root :line

          rule(:line) { full_line_comment.as(:full_line) | inline_candidate.as(:inline) | any.repeat.as(:text) }

          rule(:full_line_comment) do
            whitespace.repeat.as(:indent) >> str("#") >> str(" ").maybe >> any.repeat.as(:comment_text)
          end

          rule(:inline_candidate) do
            prefix.as(:prefix) >> str("#") >> str(" ").maybe >> any.repeat.as(:comment_text)
          end

          rule(:prefix) do
            (double_quoted | single_quoted | escaped_char | non_hash_char).repeat(1)
          end

          rule(:double_quoted) do
            str('"') >> (escaped_char | str('"').absent? >> any).repeat >> str('"')
          end

          rule(:single_quoted) do
            str("'") >> (str("'").absent? >> any).repeat >> str("'")
          end

          rule(:escaped_char) { str("\\") >> any }
          rule(:non_hash_char) { str("#").absent? >> any }
          rule(:whitespace) { match('\s') }
        end

        def initialize
          @grammar = nil
        end

        # Parse a line into a normalized comment result.
        #
        # @param line [String]
        # @return [Result, nil]
        def parse(line)
          source = line.to_s
          return unless source.include?("#")

          if (match = FULL_LINE_COMMENT_REGEX.match(source))
            indent = match[1].length
            return Result.new(
              kind: :full_line,
              indent: indent,
              text: match[2].rstrip,
              raw: source,
              column: indent
            )
          end

          scan_inline_comment(source)
        end

        private

        def scan_inline_comment(source)
          scanner = StringScanner.new(source)
          until scanner.eos?
            next if scanner.skip(NON_SPECIAL_CHARS_REGEX)

            char = scanner.peek(1)
            case char
            when '"'
              scanner.skip(DOUBLE_QUOTED_REGEX) || scanner.getch
            when "'"
              scanner.skip(SINGLE_QUOTED_REGEX) || scanner.getch
            when "\\"
              scanner.getch
              scanner.getch unless scanner.eos?
            when "#"
              return build_inline_result(source, scanner.pos)
            else
              scanner.getch
            end
          end

          nil
        end

        def build_inline_result(source, hash_byte_pos)
          return if hash_byte_pos.zero?

          prefix = source.byteslice(0, hash_byte_pos)
          return if prefix.strip.empty?
          return unless prefix[-1]&.match?(/\s/)

          column = prefix.length
          raw = source.byteslice(hash_byte_pos, source.bytesize - hash_byte_pos)
          comment_text = raw.byteslice(1, raw.bytesize - 1)
          comment_text = comment_text.byteslice(1, comment_text.bytesize - 1) if comment_text.start_with?(" ")

          Result.new(
            kind: :inline,
            indent: source[LEADING_WHITESPACE_REGEX].to_s.length,
            text: comment_text.rstrip,
            raw: raw,
            column: column
          )
        end
      end
    end
  end
end
