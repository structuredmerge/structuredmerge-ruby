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
    # - in a whole block that repeats one from the other file, or one that trailed a
    #   statement.
    class EmittedComments
      Block = Struct.new(:source, :texts, :trailing)

      def initialize
        @lines = {template: Set.new, destination: Set.new}
        @blocks = []
      end

      def track(comments, source:, trailing: false)
        contiguous_blocks(comments).each do |block|
          block.each { |comment| @lines.fetch(source) << comment.location.start_line }
          @blocks << Block.new(source: source, texts: texts_of(block), trailing: trailing)
        end
      end

      # @return [Array] The comments among these that are written already
      def written(comments, source:)
        contiguous_blocks(comments).flat_map do |block|
          repeated = repeated_count(block, source)
          block.first(repeated) + block.drop(repeated).select do |comment|
            @lines.fetch(source).include?(comment.location.start_line)
          end
        end
      end

      private

      # How many comments at the start of the block repeat a written one.
      def repeated_count(block, source)
        texts = texts_of(block)
        @blocks.map do |emitted|
          other_file = emitted.source != source
          next 0 unless other_file || emitted.trailing
          next texts.length if emitted.texts.each_cons(texts.length).any? { |candidate| candidate == texts }

          # Merging can put a trailing comment right above one from the other file.
          starts_alike = other_file && emitted.trailing && texts.first(emitted.texts.length) == emitted.texts
          starts_alike ? emitted.texts.length : 0
        end.max.to_i
      end

      def contiguous_blocks(comments)
        comments.slice_when { |a, b| b.location.start_line > a.location.start_line + 1 }.to_a
      end

      def texts_of(block)
        block.map { |comment| comment.slice.strip }
      end
    end
  end
end
