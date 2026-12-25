# frozen_string_literal: true

module Prism
  module Merge
    # Selects and emits the leading/trailing comments attached to a node.
    #
    # == PRAGMAS ARE NOT PLACED HERE
    #
    # prefix_comment_line_numbers_for_comments is consulted to avoid re-emitting
    # header comments already claimed as prefix lines. That is comment dedup within
    # one side's header, NOT pragma resolution: it does not decide which pragmas
    # survive a merge, nor where they are placed.
    #
    # File-level pragmas are resolved by {Prism::Merge::PragmaMerger} and pinned by
    # {Prism::Merge::SmartMerger#apply_pragma_header} after the merge completes.
    # Do not add pragma retention or placement logic to this class.
    class WrapperCommentSupport
      include Prism::Merge::SourceLineLookup

      attr_reader :merger

      def initialize(merger:)
        @merger = merger
      end

      def filtered_leading_comments_for(node, source)
        analysis = (source == :destination) ? merger.dest_analysis : merger.template_analysis
        all_leading_comments = analysis.respond_to?(:leading_comments_for) ? analysis.leading_comments_for(node) : []
        last_skipped_line = nil
        dest_prefix_comment_lines = merger.instance_variable_get(:@dest_prefix_comment_lines)
        prefix_line_numbers = Prism::Merge::MagicCommentSupport.prefix_comment_line_numbers_for_comments(all_leading_comments)

        # Lines claimed by promoted BlockDirective nodes (e.g. freeze/nocov markers
        # that Prism hoisted onto this node as leading_comments). Skip them so they
        # are not re-emitted after already appearing inside the BlockDirective's lines.
        dest_claimed = merger.dest_analysis.respond_to?(:claimed_lines) ? merger.dest_analysis.claimed_lines : Set.new
        template_claimed = merger.template_analysis.respond_to?(:claimed_lines) ? merger.template_analysis.claimed_lines : Set.new
        source_claimed = (source == :destination) ? dest_claimed : template_claimed

        comments = if source == :destination
          all_leading_comments.reject do |comment|
            ln = comment.location.start_line
            if dest_prefix_comment_lines&.include?(ln)
              last_skipped_line = ln
              true
            elsif source_claimed.include?(ln)
              last_skipped_line = ln
              true
            end
          end
        elsif dest_prefix_comment_lines&.any?
          all_leading_comments.reject do |comment|
            ln = comment.location.start_line
            if prefix_line_numbers.include?(ln)
              last_skipped_line = ln
              true
            elsif source_claimed.include?(ln)
              last_skipped_line = ln
              true
            end
          end
        else
          all_leading_comments.reject do |comment|
            ln = comment.location.start_line
            if source_claimed.include?(ln)
              last_skipped_line = ln
              true
            end
          end
        end

        comments = merge_doc_examples(comments, node, source)

        {comments: comments, last_skipped_line: last_skipped_line}
      end

      # Replaces the lines of a doc comment whose `@example` blocks were merged with
      # the other side's.
      #
      # @param comments [Array] The leading comments of +node+ to emit
      # @param node [Prism::Node]
      # @param source [Symbol] The side +comments+ and +node+ come from
      # @return [Array]
      def merge_doc_examples(comments, node, source)
        return comments if comments.empty?

        analysis = (source == :destination) ? merger.dest_analysis : merger.template_analysis
        operation = runtime_doc_comment_operation_for(node, source: source, analysis: analysis)
        return comments unless operation&.result&.metadata&.fetch(:examples_merged, false)
        return comments unless operation.result.metadata[:selected_source] == source

        line_numbers = operation.options[:"#{source}_surface"].metadata[:line_numbers]
        # Not when part of it was already emitted elsewhere.
        return comments unless (line_numbers - comments.map { |comment| comment_node_line(comment) }).empty?

        before, rest = comments.partition { |comment| comment_node_line(comment) < line_numbers.first }
        after = rest.reject { |comment| line_numbers.include?(comment_node_line(comment)) }
        merged_doc_lines(source).merge(line_numbers)
        # Added lines have no line of their own; the last one's keeps them in order.
        merged = operation.result.replacement_text.lines(chomp: true).each_with_index.map do |line, index|
          Prism::Merge::Comment::RuntimeLine.new(text: line, line_number: line_numbers[index] || line_numbers.last)
        end
        before + merged + after
      end

      # Source lines of doc comments that were replaced as a whole.
      def merged_doc_lines(source)
        @merged_doc_lines ||= {template: Set.new, destination: Set.new}
        @merged_doc_lines.fetch(source)
      end

      def comment_attachment_for(node, source:, analysis: nil)
        attachment = cached_comment_augmenter_for(source)&.attachment_for(node)
        attachment ||= analysis.comment_attachment_for(node) if analysis.respond_to?(:comment_attachment_for)
        attachment
      end

      def orphan_regions_for(node, source:, analysis: nil)
        attachment = comment_attachment_for(node, source: source, analysis: analysis)
        Array(attachment&.orphan_regions)
      end

      def orphan_line_numbers_for(source)
        Array(cached_comment_augmenter_for(source)&.orphan_regions)
          .flat_map { |region| Array(region.nodes) }
          .filter_map { |comment_node| comment_node_line(comment_node) }
          .uniq
      end

      def emit_leading_comments(result, comments, analysis:, source:, decision:, prev_comment_line: nil)
        dest_prefix_comment_lines = merger.instance_variable_get(:@dest_prefix_comment_lines)

        comments.each do |comment|
          line_num = comment.location.start_line

          if prev_comment_line && line_num > prev_comment_line + 1
            ((prev_comment_line + 1)...line_num).each do |blank_line_num|
              next if dest_prefix_comment_lines&.include?(blank_line_num)
              next if merged_doc_lines(source).include?(blank_line_num)

              line = required_source_line(
                analysis,
                blank_line_num,
                context: "emitting blank line between leading comments"
              )
              if source == :template
                result.add_line(line, decision: decision, template_line: blank_line_num)
              else
                result.add_line(line, decision: decision, dest_line: blank_line_num)
              end
            end
          end

          line = required_comment_line(
            analysis,
            comment,
            context: "emitting leading comment"
          )
          line = runtime_comment_line(comment, fallback: line)
          if source == :template
            result.add_line(line, decision: decision, template_line: line_num)
          else
            result.add_line(line, decision: decision, dest_line: line_num)
          end

          prev_comment_line = line_num
        end
      end

      def emit_blank_lines_between(result, last_comment_line:, next_content_line:, analysis:, source:, decision:)
        return if next_content_line <= last_comment_line + 1

        dest_prefix_comment_lines = merger.instance_variable_get(:@dest_prefix_comment_lines)
        last_emitted_line = nil

        ((last_comment_line + 1)...next_content_line).each do |line_num|
          next if dest_prefix_comment_lines&.include?(line_num)

          line = required_source_line(
            analysis,
            line_num,
            context: "emitting blank line between comment region and content"
          )
          next unless line.strip.empty?

          if source == :template
            result.add_line(line, decision: decision, template_line: line_num)
          else
            result.add_line(line, decision: decision, dest_line: line_num)
          end

          last_emitted_line = line_num
        end

        last_emitted_line
      end

      def emit_comment_region(result, region, analysis:, source:, decision:, previous_line: nil)
        return unless region.respond_to?(:nodes)
        return if region.respond_to?(:empty?) && region.empty?

        last_emitted_line = nil

        region.nodes.each do |comment_node|
          line_num = comment_node_line(comment_node)
          next unless line_num

          if previous_line
            gap_line = emit_blank_lines_between(
              result,
              last_comment_line: previous_line,
              next_content_line: line_num,
              analysis: analysis,
              source: source,
              decision: decision
            )
          end
          last_emitted_line = gap_line || last_emitted_line

          line = required_source_line(
            analysis,
            line_num,
            context: "emitting comment-region node"
          )
          if source == :template
            result.add_line(line, decision: decision, template_line: line_num)
          else
            result.add_line(line, decision: decision, dest_line: line_num)
          end

          previous_line = line_num
          last_emitted_line = line_num
        end

        last_emitted_line
      end

      def emit_orphan_regions(result, regions, analysis:, source:, decision:, previous_line: nil)
        last_emitted_line = nil
        current_previous_line = previous_line

        Array(regions).sort_by do |region|
          region.respond_to?(:start_line) ? region.start_line.to_i : 0
        end.each do |region|
          emitted_line = emit_comment_region(
            result,
            region,
            analysis: analysis,
            source: source,
            decision: decision,
            previous_line: current_previous_line
          )
          next unless emitted_line

          current_previous_line = region.respond_to?(:end_line) ? region.end_line : emitted_line
          last_emitted_line = emitted_line
        end

        last_emitted_line
      end

      def emit_external_trailing_comments(result, comments, source_node:, analysis:, source:, decision:)
        merger.send(:node_emission_support).track_emitted_comments(comments, source: source, trailing: true)
        previous_line = source_node.location.end_line
        last_emitted_line = nil

        comments.each do |comment|
          line_num = comment.location.start_line
          gap_line = emit_blank_lines_between(
            result,
            last_comment_line: previous_line,
            next_content_line: line_num,
            analysis: analysis,
            source: source,
            decision: decision
          )
          last_emitted_line = gap_line || last_emitted_line

          line = required_comment_line(
            analysis,
            comment,
            context: "emitting external trailing comment"
          )
          if source == :template
            result.add_line(line, decision: decision, template_line: line_num)
          else
            result.add_line(line, decision: decision, dest_line: line_num)
          end

          previous_line = line_num
          last_emitted_line = line_num
        end

        last_emitted_line
      end

      def append_inline_comment_entries(line, entries)
        normalized_entries = Array(entries).filter_map do |entry|
          raw = entry[:raw].to_s.lstrip
          next if raw.empty?

          entry.merge(raw: raw)
        end
        return line if normalized_entries.empty?

        normalized_entries.each_with_index.reduce(line) do |memo, (entry, index)|
          separator = if memo.empty?
            ""
          elsif index.zero?
            entry[:separator].to_s.empty? ? " " : entry[:separator]
          else
            " "
          end

          memo + separator + entry[:raw]
        end
      end

      def inline_comment_entries_by_line(entries)
        entries.each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |entry, by_line|
          by_line[entry[:line]] << entry
        end
      end

      def line_inline_comment_entries(analysis, line_num)
        line = analysis.line_at(line_num).to_s
        return [] if line.strip.empty? || line.lstrip.start_with?("#")
        return [] unless analysis.respond_to?(:parse_result) && analysis.parse_result.respond_to?(:comments)

        Array(analysis.parse_result.comments).filter_map do |comment|
          next unless comment.location.start_line == line_num

          raw = comment.slice.chomp
          {
            line: line_num,
            raw: raw,
            separator: inline_comment_separator_for(line, raw)
          }
        end
      end

      def wrapper_inline_comment_entries_by_line(analysis, node)
        owner_entries = analysis.send(:owner_inline_comment_entries, node)
        wrapper_lines = merger.send(:begin_node_boundary_lines, node)
        raw_entries = wrapper_lines.flat_map { |line_num| line_inline_comment_entries(analysis, line_num) }
        inline_comment_entries_by_line((owner_entries + raw_entries).uniq { |entry| [entry[:line], entry[:raw]] })
      end

      # Returns trailing comments that fall outside the node's own line range.
      #
      # @param node [Prism::Node] The node whose trailing comments to examine
      # @param claimed_lines [Set<Integer>] Line numbers claimed by promoted BlockDirective
      #   nodes. Trailing comments at claimed lines are excluded to prevent duplication
      #   when those lines are already emitted as part of a BlockDirective node's source.
      def external_trailing_comments_for(node, analysis: nil, claimed_lines: Set.new)
        trailing_comments = analysis.respond_to?(:trailing_comments_for) ? analysis.trailing_comments_for(node) : []
        node_line_range = node.location.start_line..node.location.end_line
        prism_trailing_comments = trailing_comments.reject do |comment|
          ln = comment.location.start_line
          node_line_range.cover?(ln) || claimed_lines.include?(ln)
        end

        # Where the comments are the statements, none of them trails another.
        inferred_trailing_comments = if analysis && !node.is_a?(Ast::Merge::AstNode)
          inferred_external_trailing_comments_for(node, analysis, claimed_lines)
        else
          []
        end
        (prism_trailing_comments + inferred_trailing_comments).uniq do |comment|
          [comment.location.start_line, comment.slice]
        end
      end

      # Whether a statement taken from the template keeps the destination's trailing
      # comments: the template has none, or the destination has the same and then more.
      def keep_dest_trailing_comments?(template_comments, dest_comments)
        return true if template_comments.empty?
        return false if merger.remove_template_missing_nodes
        return false unless dest_comments.length > template_comments.length

        dest_comments.first(template_comments.length).map { |comment| comment.slice.strip } ==
          template_comments.map { |comment| comment.slice.strip }
      end

      def inline_comment_separator_for(line_text, raw_comment)
        return if line_text.to_s.empty? || raw_comment.to_s.empty?

        prefix, separator, = line_text.sub(/\r?\n\z/, "").rpartition(raw_comment)
        return unless separator == raw_comment

        prefix[/[ \t]+\z/]
      end

      private

      def inferred_external_trailing_comments_for(node, analysis, claimed_lines)
        return [] unless analysis.respond_to?(:parse_result) && analysis.respond_to?(:line_at)

        line_number = node.location.end_line + 1
        comments = []
        comments_by_line = Array(analysis.parse_result.comments).each_with_object({}) do |comment, by_line|
          by_line[comment.location.start_line] = comment
        end

        while (comment = comments_by_line[line_number])
          break if claimed_lines.include?(line_number)
          break unless full_line_comment_at?(analysis, line_number)

          comments << comment
          line_number += 1
        end

        return [] if comments.empty?
        return [] unless trailing_comment_boundary_after?(analysis, comments.last.location.start_line)

        comments
      end

      def full_line_comment_at?(analysis, line_number)
        analysis.line_at(line_number).to_s.lstrip.start_with?("#")
      end

      def trailing_comment_boundary_after?(analysis, line_number)
        next_line = analysis.line_at(line_number + 1)
        next_line.nil? || next_line.strip.empty?
      end

      def runtime_doc_comment_operation_for(node, source:, analysis:)
        return unless analysis && merger.runtime_session

        owner_signature = analysis.generate_signature(node)
        owner_span = "#{node.location.start_line}-#{node.location.end_line}"

        merger.runtime_session.operations.find do |operation|
          next false unless operation.surface.surface_kind == :ruby_doc_comment
          next false unless operation.completed? && operation.result.is_a?(Ast::Merge::Runtime::ChildResult)

          candidate_surface = (source == :template) ? operation.options[:template_surface] : operation.options[:destination_surface]
          next false unless candidate_surface

          candidate_surface.metadata[:owner_signature] == owner_signature &&
            candidate_surface.metadata[:owner_span] == owner_span
        end
      end

      def runtime_comment_line(comment, fallback:)
        return fallback unless comment.respond_to?(:runtime_override?) && comment.runtime_override?

        comment.slice.to_s.sub(/\r?\n\z/, "")
      end

      def cached_comment_augmenter_for(source)
        ivar = (source == :template) ? :@template_comment_augmenter : :@dest_comment_augmenter
        merger.instance_variable_get(ivar)
      end

      def comment_node_line(comment_node)
        return comment_node.line_number if comment_node.respond_to?(:line_number)
        return comment_node.location.start_line if comment_node.respond_to?(:location) && comment_node.location

        nil
      end

      def comment_node_text(comment_node)
        if comment_node.respond_to?(:slice)
          comment_node.slice.to_s.chomp
        elsif comment_node.respond_to?(:text)
          comment_node.text.to_s.chomp
        else
          comment_node.to_s.chomp
        end
      end
    end
  end
end
