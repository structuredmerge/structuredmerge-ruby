# frozen_string_literal: true

module Prism
  module Merge
    # Merges the `@example` blocks of two versions of a doc comment.
    #
    # The preferred version supplies the text. Blocks are paired by their tag line,
    # wherever they are in the comment. A pair keeps the preferred block. A block
    # with no counterpart is kept, added or dropped as the caller says.
    class DocExampleMerger
      # A tag line and the lines up to the next tag, with a count of earlier blocks
      # that have the same tag line.
      Block = Struct.new(:key, :start, :lines)

      # @param text [String] The preferred doc comment
      # @param other_text [String] The other side's
      # @param keep_own [Boolean] Whether to keep blocks only +text+ has
      # @param add_other [Boolean] Whether to add blocks only +other_text+ has
      def initialize(text, other_text, keep_own:, add_other:)
        @lines = text.lines(chomp: true)
        @other_lines = other_text.lines(chomp: true)
        @blocks = blocks_in(@lines)
        @other_blocks = blocks_in(@other_lines)
        @keep_own = keep_own
        @add_other = add_other
      end

      # @return [String]
      def merge
        own_keys = @blocks.map(&:key)
        other_keys = @other_blocks.map(&:key)
        dropped = @keep_own ? [] : own_keys - other_keys
        added = @add_other ? other_keys - own_keys : []
        return join(@lines) if dropped.empty? && added.empty?

        # Blocks to insert, by the line they go before.
        insertions = Hash.new { |hash, line| hash[line] = [] }
        added.each { |key| insertions[insertion_line(key, own_keys, other_keys)] << key }

        dropped_lines = @blocks.select { |block| dropped.include?(block.key) }
          .flat_map { |block| (block.start...(block.start + block.lines.length)).to_a }
        merged = []
        (0..@lines.length).each do |line|
          insertions[line].each { |key| insert(merged, key) } if insertions.key?(line)
          merged << @lines[line] if line < @lines.length && !dropped_lines.include?(line)
        end
        merged.pop while dropped.any? && merged.any? && bare?(merged.last)
        join(merged)
      end

      private

      def blocks_in(lines)
        entries = lines.each_with_index.map { |raw, index| {raw: raw, line: index + 1} }
        seen = Hash.new(0)
        Ruby::Merge::DocCommentSupport.example_blocks(entries).map do |block|
          title = block.fetch(:tag_text)
          Block.new(
            key: [title, seen[title] += 1],
            start: block.fetch(:tag_index),
            lines: lines[block.fetch(:tag_index)...block.fetch(:body_end_index)]
          )
        end
      end

      # After the closest earlier block both sides have, else before the closest later
      # one, else after the last block, else at the end.
      def insertion_line(key, own_keys, other_keys)
        position = other_keys.index(key)
        earlier = other_keys.first(position).reverse.find { |candidate| own_keys.include?(candidate) }
        if earlier
          block = @blocks[own_keys.index(earlier)]
          return block.start + block.lines.length
        end

        later = other_keys.drop(position + 1).find { |candidate| own_keys.include?(candidate) }
        return @blocks[own_keys.index(later)].start if later

        @blocks.any? ? @blocks.last.start + @blocks.last.lines.length : @lines.length
      end

      def insert(merged, key)
        block = @other_blocks.find { |candidate| candidate.key == key }
        separated = block.start.positive? && bare?(@other_lines[block.start - 1])
        merged << "#{indentation}#" if separated && merged.any? && !bare?(merged.last)
        lines = block.lines.dup
        lines.pop while bare?(lines.last)
        merged.concat(lines.map { |line| "#{indentation}#{line.lstrip}" })
      end

      def indentation
        @lines.first.to_s[/\A[ \t]*/]
      end

      def bare?(line)
        line.to_s.strip.delete("#").empty?
      end

      def join(lines)
        lines.empty? ? "" : "#{lines.join("\n")}\n"
      end
    end
  end
end
