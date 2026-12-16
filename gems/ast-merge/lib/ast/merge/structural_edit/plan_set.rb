# frozen_string_literal: true

module Ast
  module Merge
    module StructuralEdit
      # Passive batch of non-overlapping structural edit plans against one source.
      #
      # `PlanSet` makes the existing line-based structural edit primitives usable
      # as a general-purpose replacement API for downstream callers that need to
      # apply more than one exact source-preserving edit without falling back to
      # ad hoc line-array surgery.
      #
      # Each plan must be splice-compatible, meaning it either is a
      # `SplicePlan` itself or responds to `#to_splice_plan` (for example
      # `RemovePlan`). All plans must reference the same original source and must
      # not overlap.
      class PlanSet
        attr_reader :source, :plans, :metadata

        def initialize(source:, plans:, metadata: {}, **options)
          @source = source.to_s
          @plans = Array(plans).compact.freeze
          @metadata = metadata.merge(options).freeze

          validate_plans!
        end

        # Return all plans normalized to {SplicePlan} instances.
        #
        # @return [Array<SplicePlan>]
        def splice_plans
          @splice_plans ||= plans.map { |plan| normalize_plan(plan) }.freeze
        end

        # Apply all splice plans and return merged source content.
        #
        # @return [String]
        def merged_content
          ordered = ordered_splice_plans
          return source if ordered.empty?
          return ordered.first.merged_content if ordered.length == 1

          chunks = source.lines
          ordered.each do |splice_plan|
            apply_splice_plan_to_chunks!(chunks, splice_plan)
          end
          chunks.join
        end

        def changed?
          merged_content != source
        end

        # Return all promoted rehome plans emitted by member plans.
        #
        # @return [Array<RehomePlan>]
        def rehome_plans
          plans.filter_map do |plan|
            next unless plan.respond_to?(:rehome_plans)

            Array(plan.rehome_plans)
          end.flatten.freeze
        end

        # Return all promoted comment regions across member plans.
        #
        # @return [Array<Comment::Region>]
        def promoted_comment_regions
          plans.filter_map do |plan|
            next unless plan.respond_to?(:promoted_comment_regions)

            Array(plan.promoted_comment_regions)
          end.flatten.freeze
        end

        # Return all promoted layout gaps across member plans.
        #
        # @return [Array<Layout::Gap>]
        def promoted_layout_gaps
          plans.filter_map do |plan|
            next unless plan.respond_to?(:promoted_layout_gaps)

            Array(plan.promoted_layout_gaps)
          end.flatten.freeze
        end

        # Return a concise debug representation of the plan set.
        #
        # @return [String]
        def inspect
          "#<#{self.class.name} plans=#{plans.size} changed=#{changed?}>"
        end

        private

        def ordered_splice_plans
          @ordered_splice_plans ||= splice_plans
            .sort_by do |plan|
            [
              -plan.replace_start_line, -plan.replace_end_line
            ]
          end
            .freeze
        end

        def apply_splice_plan_to_chunks!(chunks, plan)
          start_idx = plan.replace_start_line - 1
          end_idx = plan.replace_end_line - 1
          removed_chunks = chunks[start_idx..end_idx] || []
          replacement_chunks = plan.replacement.lines
          tail_start = end_idx + 1
          tail_present = tail_start < chunks.length

          preserved = preserved_blank_chunks_for(plan, removed_chunks, replacement_chunks, chunks, tail_start, tail_present)
          spliced = replacement_chunks + preserved

          if tail_present
            before_blanks = trailing_blank_count_in_chunks(chunks, start_idx)
            replacement_blanks = trailing_blank_count_in_array(replacement_chunks)
            trailing_run = if spliced.empty?
              before_blanks
            else
              spliced_blanks = trailing_blank_count_in_array(spliced)
              (spliced_blanks == spliced.length) ? (before_blanks + spliced_blanks) : spliced_blanks
            end

            if trailing_run.positive?
              leading_run = leading_blank_count_in_chunks(chunks, tail_start)
              allowed = [before_blanks, replacement_blanks, preserved.length, leading_run].max
              excess = (trailing_run + leading_run) - allowed
              if excess.positive?
                pop_from_spliced = [excess, spliced.length].min
                spliced.pop(pop_from_spliced) if pop_from_spliced.positive?
                remaining = excess - pop_from_spliced
                start_idx -= remaining if remaining.positive?
              end
            end
          end

          chunks[start_idx..end_idx] = spliced
        end

        def preserved_blank_chunks_for(plan, removed_chunks, replacement_chunks, chunks, tail_start, tail_present)
          return [] unless plan.preserve_removed_trailing_blank_lines
          return [] if plan.replacement.empty? || !tail_present
          return [] if chunks[tail_start].start_with?("\n")

          removed_blanks = trailing_blank_count_in_array(removed_chunks)
          return [] if removed_blanks.zero?

          kept_blanks = trailing_blank_count_in_array(replacement_chunks)
          return [] if kept_blanks >= removed_blanks

          removed_chunks[(removed_chunks.length - removed_blanks + kept_blanks)..]
        end

        def trailing_blank_count_in_array(arr)
          count = 0
          idx = arr.length - 1
          while idx >= 0 && arr[idx].strip.empty?
            count += 1
            idx -= 1
          end
          count
        end

        def trailing_blank_count_in_chunks(chunks, exclusive_end)
          count = 0
          idx = exclusive_end - 1
          while idx >= 0 && chunks[idx].strip.empty?
            count += 1
            idx -= 1
          end
          count
        end

        def leading_blank_count_in_chunks(chunks, start_idx)
          count = 0
          idx = start_idx
          while idx < chunks.length && chunks[idx].strip.empty?
            count += 1
            idx += 1
          end
          count
        end

        def normalize_plan(plan)
          candidate = plan.respond_to?(:to_splice_plan) ? plan.to_splice_plan : plan
          return candidate if candidate.is_a?(SplicePlan)

          raise ArgumentError, "All plans must be SplicePlan instances or respond to #to_splice_plan"
        end

        def validate_plans!
          previous_range = nil

          splice_plans.sort_by { |plan| [plan.replace_start_line, plan.replace_end_line] }.each do |splice_plan|
            validate_plan_source!(splice_plan)

            current_range = splice_plan.line_range
            if previous_range && ranges_overlap?(previous_range, current_range)
              raise ArgumentError,
                "Structural edit plans must not overlap: #{previous_range.begin}..#{previous_range.end} overlaps #{current_range.begin}..#{current_range.end}"
            end

            previous_range = current_range
          end
        end

        def validate_plan_source!(splice_plan)
          return if splice_plan.source == source

          raise ArgumentError, "All plans in a PlanSet must share the same source"
        end

        def ranges_overlap?(left, right)
          left.begin <= right.end && right.begin <= left.end
        end
      end
    end
  end
end
