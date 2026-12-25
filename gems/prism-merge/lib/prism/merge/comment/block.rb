# frozen_string_literal: true

module Prism
  module Merge
    module Comment
      # Ruby-specific comment block with magic comment detection.
      #
      # Extends the generic `Ast::Merge::Comment::Block` with Ruby-specific
      # features like detection and enumeration of magic comments.
      #
      # @example
      #   block = Block.new(children: [
      #     Line.new(text: "# frozen_string_literal: true", line_number: 1),
      #     Line.new(text: "# Regular comment", line_number: 2),
      #   ])
      #   block.contains_magic_comment? #=> true
      #   block.magic_comments.first.magic_comment_type #=> :frozen_string_literal
      #
      class Block < Ast::Merge::Comment::Block
        # Initialize a new Ruby comment Block.
        #
        # @param children [Array<Line, Ast::Merge::Comment::Empty>] Child nodes
        def initialize(children:)
          super(children: children, style: :hash_comment)
        end

        # Check if this block contains a magic comment.
        #
        # @return [Boolean] true if any child is a magic comment
        def contains_magic_comment?
          children.any? { |c| c.is_a?(Line) && c.magic_comment? }
        end

        # Alias for consistency with Line#magic_comment?
        alias_method :magic_comment?, :contains_magic_comment?

        # Get all magic comments in this block.
        #
        # @return [Array<Line>] Magic comment lines
        def magic_comments
          children.select { |c| c.is_a?(Line) && c.magic_comment? }
        end

        # Generate signature for matching.
        #
        # For blocks containing magic comments, uses the FIRST magic comment's
        # signature (by type) so that blocks with the same type of magic comment
        # will match regardless of value (e.g., true vs false).
        #
        # For non-magic blocks, uses the parent implementation.
        #
        # == NOT PART OF PRAGMA RESOLUTION
        #
        # This signature makes a comment-only file's magic comment matchable as a
        # top-level node. That is the mechanism by which a file-level pragma can be
        # treated as ordinary content and emitted at the wrong position: when the
        # destination is comment-only, its pragma becomes a node whose signature
        # cannot match the template's pragma (which is a leading comment of the
        # template's first statement, not a statement), so it lands after the last
        # template statement where Ruby ignores it.
        #
        # Do NOT extend pragma handling here. Which pragmas survive a merge, and
        # where they are placed, is decided by {Prism::Merge::PragmaMerger}, wired
        # in from {Prism::Merge::SmartMerger#apply_pragma_header} after this
        # resolver runs. This signature governs comment-block MATCHING only.
        #
        # @return [Array] Signature for matching
        def signature
          if children.first&.text.to_s.start_with?("=begin")
            # Every =begin comment starts alike. Its first line of text tells them apart.
            text = children[1..-2].to_a.map { |child| child.text.strip }.find { |line| !line.empty? }
            [:comment_block, "=begin #{text}"[0..120]]
          elsif contains_magic_comment?
            # Use the first magic comment's signature
            magic_comments.first.signature
          else
            super
          end
        end

        # @return [String] Human-readable representation
        def inspect
          magic = contains_magic_comment? ? " has_magic_comments" : ""
          "#<Prism::Merge::Comment::Block lines=#{location.start_line}..#{location.end_line}#{magic} children=#{children.size}>"
        end
      end
    end
  end
end
