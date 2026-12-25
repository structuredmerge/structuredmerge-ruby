# frozen_string_literal: true

module Go
  module Merge
    # Structural identity and source-range adapter for a top-level Go AST node.
    # rubocop:disable Metrics/AbcSize, Metrics/ClassLength, Metrics/CyclomaticComplexity, Metrics/MethodLength -- Go declaration forms share one structural identity boundary
    class NodeWrapper
      DECLARATION_TYPES = %w[
        const_declaration
        function_declaration
        import_declaration
        method_declaration
        package_clause
        type_declaration
        var_declaration
      ].freeze
      GROUP_SPEC_TYPES = %w[const_spec import_spec type_spec var_spec].freeze

      attr_reader :node, :source, :leading_comments, :trailing_comments

      # +signature+ and +end_node+ are given for the parts of a grouped import, which are
      # owners in their own right: +signature+ replaces the one derived from the node, and
      # +end_node+ is where the owner's source ends when that is before the end of +node+.
      def initialize(node, source:, leading_comments: [], signature: nil, end_node: nil)
        @node = node
        @source = source
        @leading_comments = leading_comments.freeze
        @trailing_comments = []
        @signature = signature&.freeze
        @end_node = end_node
      end

      # The parts of a grouped import that are each an owner: the +import (+ line, every spec,
      # and the +)+ line. Nil unless +import (+ is on one line and every spec sits on lines it
      # shares with no other spec and with neither parenthesis; such a declaration stays one
      # owner.
      def self.grouped_import_parts(node, source:, ordinal:, leading_comments: [])
        list = node.children.find { |child| child.type == "import_spec_list" }
        return unless list

        open = list.children.find { |child| child.type == "(" }
        close = list.children.reverse.find { |child| child.type == ")" }
        specs = list.children.select { |child| child.type == "import_spec" }
        return if open.nil? || close.nil? || specs.empty?

        line = ->(byte) { source.byteslice(0...byte).to_s.count("\n") }
        return unless line.call(node.start_byte) == line.call(open.start_byte)

        # A comment on the lines directly above a spec leads it, and one after it on its last
        # line trails it, as for a top-level declaration.
        parts = []
        pending = []
        shared_line = false
        previous_end = line.call(open.start_byte)
        list.children.each do |child|
          case child.type
          when "comment"
            if parts.any? && line.call(child.start_byte) == previous_end
              parts.last.attach_trailing_comment!(child)
            else
              pending << child
            end
          when "import_spec"
            cursor = line.call(child.start_byte)
            leading = pending.reverse.take_while do |comment|
              (line.call(comment.end_byte - 1) == cursor - 1).tap { cursor = line.call(comment.start_byte) }
            end.reverse
            start_line = line.call((leading.first || child).start_byte)
            break shared_line = true if start_line <= previous_end

            parts << new(child, source: source, leading_comments: leading,
              signature: [:import, import_member(child, source)])
            previous_end = line.call(child.end_byte - 1)
            pending.clear
          end
        end
        return if shared_line || previous_end >= line.call(close.start_byte)

        [
          new(node, source: source, leading_comments: leading_comments,
            signature: [:import_block, ordinal, :open], end_node: open),
          *parts,
          new(close, source: source, signature: [:import_block, ordinal, :close])
        ]
      end

      # The +[alias, path]+ identity of one import spec.
      def self.import_member(spec, source)
        text = ->(value) { source.byteslice(value.start_byte...value.end_byte).to_s }
        literal = spec.children.find do |child|
          %w[interpreted_string_literal raw_string_literal].include?(child.type)
        end
        raise ArgumentError, "import_spec has no import path" unless literal

        alias_node = spec.children.find do |child|
          %w[package_identifier dot blank_identifier].include?(child.type)
        end
        content = literal.children.find do |child|
          %w[interpreted_string_literal_content raw_string_literal_content].include?(child.type)
        end
        path = content ? text.call(content) : text.call(literal).byteslice(1...-1).to_s
        [alias_node ? text.call(alias_node) : nil, path]
      end

      def signature
        return @signature if @signature

        case node.type
        when "package_clause"
          [:package, required_descendant_text(node, "package_identifier")]
        when "import_declaration"
          import_signature
        when "function_declaration"
          [:function, required_direct_child_text(node, "identifier")]
        when "method_declaration"
          [:method, receiver_type_name, required_direct_child_text(node, "field_identifier")]
        when "type_declaration"
          declaration_signature(:type, "type_spec", "type_identifier")
        when "const_declaration"
          declaration_signature(:const, "const_spec", "identifier")
        when "var_declaration"
          declaration_signature(:var, "var_spec", "identifier")
        else
          raise ArgumentError, "Unsupported top-level Go node #{node.type.inspect}"
        end.freeze
      end

      def grouped?
        return false if @signature

        case node.type
        when "import_declaration"
          !find_descendant(node, ["import_spec_list"]).nil?
        when "type_declaration", "const_declaration"
          node.children.any? { |child| child.type == "(" }
        when "var_declaration"
          !find_descendant(node, ["var_spec_list"]).nil?
        else
          false
        end
      end

      def start_byte
        leading_comments.first&.start_byte || node.start_byte
      end

      def attach_trailing_comment!(comment)
        trailing_comments << comment
      end

      def end_byte = trailing_comments.last&.end_byte || (@end_node || node).end_byte
      def start_line = line_for_byte(start_byte)
      def end_line = line_for_byte(end_byte.zero? ? 0 : end_byte - 1)
      def source_text = source.byteslice(start_byte...end_byte).to_s

      def semantic_tree
        # The +import (+ owner is the keyword and the parenthesis, not the specs inside.
        return ["import_block_open", source_text] if @end_node

        semantic_node(node)
      end

      private

      def import_signature
        specs = descendants(node, "import_spec")
        values = specs.map { |spec| self.class.import_member(spec, source) }
        return [:import_group, values.sort_by { |value| value.map(&:to_s) }.freeze] if grouped?

        [:import, values.fetch(0)]
      end

      def receiver_type_name
        receiver = node.children.find { |child| child.type == "parameter_list" }
        parameter = required_descendant(receiver, "parameter_declaration")
        required_descendant_text(parameter, "type_identifier")
      end

      def declaration_signature(kind, spec_type, identifier_type)
        spec_types = [spec_type]
        spec_types << "type_alias" if kind == :type
        specs = spec_types.flat_map { |type| descendants(node, type) }.sort_by(&:start_byte)
        member_names = specs.map do |spec|
          names = spec.children.select { |child| child.type == identifier_type }.map { |child| text(child) }
          names = names.take(1) if kind == :type
          names
        end
        raise ArgumentError, "#{node.type} has no declared name" if member_names.flatten.empty?
        return [:"#{kind}_group", member_names.map(&:freeze).freeze] if grouped?

        names = member_names.flatten
        [kind, (names.length == 1) ? names.first : names.freeze]
      end

      def required_direct_child_text(parent, type)
        child = parent.children.find { |candidate| candidate.type == type }
        raise ArgumentError, "#{parent.type} has no #{type}" unless child

        text(child)
      end

      def required_descendant_text(parent, *types)
        text(required_descendant(parent, *types))
      end

      def required_descendant(parent, *types)
        found = find_descendant(parent, types)
        raise ArgumentError, "#{parent.type} has no #{types.join(" or ")}" unless found

        found
      end

      def find_descendant(parent, types)
        return parent if types.include?(parent.type)

        parent.children.each do |child|
          found = find_descendant(child, types)
          return found if found
        end
        nil
      end

      def descendants(parent, type, found = [])
        found << parent if parent.type == type
        parent.children.each { |child| descendants(child, type, found) }
        found
      end

      def semantic_node(value)
        children = value.children
        return [value.type, text(value)] if children.empty?

        [value.type, children.select(&:named?).map { |child| semantic_node(child) }]
      end

      def text(value)
        source.byteslice(value.start_byte...value.end_byte).to_s
      end

      def line_for_byte(byte)
        source.byteslice(0...byte).to_s.count("\n") + 1
      end
    end
    # rubocop:enable Metrics/AbcSize, Metrics/ClassLength, Metrics/CyclomaticComplexity, Metrics/MethodLength
  end
end
