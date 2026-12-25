# frozen_string_literal: true

module Prism
  module Merge
    # The full-line comments a merge has written so far.
    #
    # Prism can give one comment to two statements: it trails the first and leads the
    # second. A comment can also belong to different statements in the two files.
    # Either way it is written once.
    #
    # Within a file, text alone does not identify a comment. Two methods can both be
    # documented with `# @return [void]`. So a comment counts as written when it is
    # - the same line of the same file, or
    # - in a whole block that repeats one from the other file. A written block stands for
    #   one such block. A second one with the same text is another comment, or
    # - in a whole block that repeats the one that trailed the statement above, with no
    #   statement between them.
    class EmittedComments
      Block = Struct.new(:source, :texts, :lines, :trailing, :repeated_at)

      def initialize
        @lines = {template: Set.new, destination: Set.new}
        @kept_lines = {template: Set.new, destination: Set.new}
        @blocks = []
      end

      # These have their counterpart, which is left out for them. No other written
      # comment stands for them.
      def keep(comments, source:)
        @kept_lines.fetch(source).merge(lines_of(comments))
      end

      def track(comments, source:, trailing: false)
        contiguous_blocks(comments).each do |block|
          block.each { |comment| @lines.fetch(source) << comment.location.start_line }
          @blocks << Block.new(source: source, texts: texts_of(block), lines: lines_of(block), trailing: trailing)
        end
      end

      # @param leading [Array] All the comments above the statement
      # @return [Array] The comments among these that are written already
      def written(comments, source:, leading: comments)
        leading_lines = lines_of(leading)
        contiguous_blocks(comments).flat_map do |block|
          kept = @kept_lines.fetch(source).include?(block.first.location.start_line)
          repeated = kept ? 0 : repeated_count(block, source, leading_lines)
          block.first(repeated) + block.drop(repeated).select do |comment|
            @lines.fetch(source).include?(comment.location.start_line)
          end
        end
      end

      private

      # How many comments at the start of the block repeat a written one.
      def repeated_count(block, source, leading_lines)
        texts = texts_of(block)
        first_line = block.first.location.start_line
        count, emitted = @blocks.map do |candidate|
          other_file = candidate.source != source
          next [0, candidate] unless other_file ? [nil, first_line].include?(candidate.repeated_at) : doubled?(candidate, leading_lines)
          next [texts.length, candidate] if candidate.texts.each_cons(texts.length).any? { |part| part == texts }

          # Merging can put a trailing comment right above one from the other file.
          starts_alike = other_file && candidate.trailing && texts.first(candidate.texts.length) == candidate.texts
          [starts_alike ? candidate.texts.length : 0, candidate]
        end.max_by(&:first)
        return 0 unless count.to_i.positive?

        emitted.repeated_at = first_line if emitted.source != source
        count
      end

      # The written block trailed the statement above, and leads this one too.
      def doubled?(emitted, leading_lines)
        emitted.trailing && emitted.lines.any? { |line| leading_lines.include?(line) }
      end

      def contiguous_blocks(comments)
        comments.slice_when { |a, b| b.location.start_line > a.location.start_line + 1 }.to_a
      end

      def texts_of(block)
        block.map { |comment| comment.slice.strip }
      end

      def lines_of(comments)
        comments.map { |comment| comment.location.start_line }
      end
    end
  end
end
