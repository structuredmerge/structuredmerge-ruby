# frozen_string_literal: true

module Prism
  module Merge
    module Comment
      # One line of a `=begin`/`=end` comment.
      #
      # The merge emits, tracks and deduplicates comments by line. Prism reports
      # the whole block as one comment, so it is split into these.
      class EmbdocLine < Line
        class << self
          # @param comment [Prism::Comment, TreeHaver::Backends::Prism::Comment]
          # @param text [String] The source of the whole block
          # @return [Array<EmbdocLine>]
          def split(comment, text)
            text.lines(chomp: true).each_with_index.map do |line, index|
              new(text: line, line_number: comment.location.start_line + index, block: text)
            end
          end
        end

        def initialize(text:, line_number:, block:)
          @block = block
          super(text: text, line_number: line_number)
        end

        # Identifies the line for deduplication. It includes the whole block, so
        # a block is kept or dropped as a unit and two blocks never share lines.
        def slice
          "#{@block.chomp}\n#{text}"
        end
      end
    end
  end
end
