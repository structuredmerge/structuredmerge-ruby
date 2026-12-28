# frozen_string_literal: true

require "digest"
require "json"

module Markdown
  module Merge
    # Parser adapter used by the Markdown provider's analysis. Backends supply
    # native AST facts; the provider owns all source ranges.
    # rubocop:disable Metrics/AbcSize, Metrics/ClassLength, Metrics/CyclomaticComplexity, Metrics/MethodLength, Metrics/PerceivedComplexity -- backend ASTs expose materially different heading facts
    class ProviderBackend
      Heading = Data.define(:level, :text, :start_line, :end_line, :style)

      attr_reader :id, :package, :dialects

      def initialize(id:, package:, dialects:, parser:, headings:)
        @id = id.to_sym
        @package = package
        @dialects = dialects.map(&:to_sym).freeze
        @parser = parser
        @headings = headings
      end

      def parse(source)
        tree = @parser.call(source)
        root = tree.root_node
        raise TreeHaver::NotAvailable, "Markdown parser returned no root node" unless root
        if root.respond_to?(:has_error?) && root.has_error?
          raise TreeHaver::NotAvailable, "Markdown parser reported a syntax error"
        end

        [root, @headings.call(root, source)]
      end

      class << self
        def native_headings(root, source, kramdown: false)
          root.children.filter_map do |node|
            next unless node.type.to_s == "heading"

            start_line = point_row(node.start_point)
            end_line = point_row(node.end_point)
            level = node.header_level.to_i
            text = node.text.to_s.chomp
            style = if kramdown
              kramdown_atx?(node, source, start_line, level, text) ? :atx : :setext
            else
              (start_line == end_line) ? :atx : :setext
            end
            Heading.new(level: level, text: text, start_line: start_line, end_line: end_line, style: style)
          end
        end

        def tree_sitter_headings(root, _source)
          document_section_headings(root).filter_map do |node|
            type = node.type.to_s
            level = atx_level(node)
            if level
              Heading.new(
                level: level,
                text: heading_inline_text(node),
                start_line: point_row(node.start_point),
                end_line: point_row(node.end_point),
                style: :atx
              )
            elsif type.start_with?("setext_") && type.end_with?("_heading")
              Heading.new(
                level: type.include?("h1") ? 1 : 2,
                text: heading_inline_text(node),
                start_line: point_row(node.start_point),
                end_line: point_row(node.end_point),
                style: :setext
              )
            end
          end
        end

        private

        def document_section_headings(root)
          output = []
          visit = lambda do |node|
            node.children.each do |child|
              type = child.type.to_s
              if type == "atx_heading" || (type.start_with?("setext_") && type.end_with?("_heading"))
                output << child
              elsif type == "section"
                visit.call(child)
              end
            end
          end
          visit.call(root)
          output
        end

        def atx_level(node)
          return unless node.type.to_s == "atx_heading"

          marker = node.children.first&.type.to_s
          {
            "atx_h1_marker" => 1,
            "atx_h2_marker" => 2,
            "atx_h3_marker" => 3,
            "atx_h4_marker" => 4,
            "atx_h5_marker" => 5,
            "atx_h6_marker" => 6
          }[marker]
        end

        def heading_inline_text(node)
          inline = node.children.find { |child| child.type.to_s == "inline" }
          inline&.text.to_s
        end

        def point_row(point)
          point.respond_to?(:row) ? point.row : point.fetch(:row)
        end

        def kramdown_atx?(node, source, line, level, text)
          options = node.inner_node.options
          return false unless options[:location].to_i == line + 1
          return false unless options[:raw_text].to_s == text

          source_line = source.each_line.with_index.find { |_value, index| index == line }&.first.to_s
          bytes = source_line.bytes
          return false unless level.between?(1, 6) && bytes.first(level).all? { |byte| byte == 35 }
          return false unless [9, 32].include?(bytes[level])

          true
        end
      end
    end
    # rubocop:enable Metrics/AbcSize, Metrics/ClassLength, Metrics/CyclomaticComplexity, Metrics/MethodLength, Metrics/PerceivedComplexity

    # Analyzes and diffs documents partitioned by unique, same-level ATX
    # headings, with the configured backend. The core walk merges whole
    # documents, whichever backend is configured.
    # rubocop:disable Metrics/AbcSize, Metrics/ClassLength, Metrics/CyclomaticComplexity, Metrics/MethodLength, Metrics/PerceivedComplexity -- parsing and section ownership are one safety boundary
    class SourcePreservingProvider
      DEFAULT_PROFILE = :source_preserving
      # This provider's own names for its dialect, backend and profile, not core's.
      SELECTORS = %i[provider_id dialect backend profile_id].freeze
      Owner = Data.define(:id, :signature, :fingerprint, :start_byte, :end_byte, :role)
      Document = Data.define(:owners, :by_id)

      attr_reader :backend, :provider_id

      def initialize(provider_id:, role:, backend:)
        @provider_id = provider_id
        @role = role.to_sym
        @backend = backend
      end

      def family = "markdown"

      def capabilities
        {
          operations: Ast::Merge::ProviderContract::OPERATIONS,
          dialects: backend.dialects,
          backends: [backend.id],
          profiles: [DEFAULT_PROFILE],
          role: @role,
          ast_ownership: :unique_same_level_atx_heading_sections,
          source_preservation: %i[exact_source byte_spans reparse]
        }.freeze
      end

      def analyze(request)
        document = parse_document(:analyze, request, :source)
        return document if provider_failure?(document)

        result(
          :analyze,
          request,
          analysis: {
            backend: backend.id,
            delegated_backend: backend.id,
            valid: true,
            owners: document.owners.map { |owner| owner_description(owner) }
          },
          verification: {source_parsed: true, ast_headings_verified: true}
        )
      end

      def diff2(request)
        before = parse_document(:diff2, request, :before)
        return before if provider_failure?(before)

        after = parse_document(:diff2, request, :after)
        return after if provider_failure?(after)

        changes = diff_documents(before, after)
        result(
          :diff2,
          request,
          diff: {changes: changes},
          changes: changes,
          verification: {before_parsed: true, after_parsed: true, ast_headings_verified: true}
        )
      end

      def merge2(request) = core_merge(:merge2, request)
      def merge3(request) = core_merge(:merge3, request)

      private

      def core_merge(operation, request)
        merged = Markdown::Merge.typed_core_provider.public_send(operation, request.except(*SELECTORS))
        merged.merge(envelope(request))
      end

      def parse_document(operation, request, role)
        key = (role == :source) ? :source : :"#{role}_source"
        parsed = parse_source(request.fetch(key), role)
        return parse_failure(operation, request, role, parsed) if provider_failure?(parsed)

        parsed
      end

      def parse_source(source, role)
        parsed = parse_ast(source, role)
        return parsed if provider_failure?(parsed)

        headings = parsed.fetch(:headings)
        return {unsafe: :headingless_document, source_role: role} if headings.empty?
        return {unsafe: :setext_heading, source_role: role} unless headings.all? { |heading| heading.style == :atx }

        headings = independently_ownable_headings(headings)
        return {unsafe: :nested_heading_hierarchy, source_role: role} if headings.empty?

        starts = headings.map(&:start_line).map { |line| line_start_byte(source, line) }
        if starts.any?(&:nil?) || starts != starts.sort.uniq
          return {unsafe: :invalid_heading_start, source_role: role}
        end
        unless starts.first.zero? || heading_only_prefix?(source, parsed.fetch(:headings), starts.first)
          return {unsafe: :source_before_first_section, source_role: role}
        end

        owners = headings.each_with_index.map do |heading, index|
          signature = [heading.level, heading.text].freeze
          start_byte = starts.fetch(index)
          end_byte = starts[index + 1] || source.bytesize
          return {unsafe: :overlapping_heading_sections, source_role: role} unless end_byte > start_byte

          Owner.new(
            id: owner_id(signature),
            signature: signature,
            fingerprint: fingerprint(source.byteslice(start_byte...end_byte).to_s),
            start_byte: start_byte,
            end_byte: end_byte,
            role: role
          )
        end
        duplicate = owners.group_by(&:id).find { |_id, matches| matches.length > 1 }
        return {ambiguous: duplicate.first, source_role: role} if duplicate

        Document.new(
          owners: owners.freeze,
          by_id: owners.to_h { |owner| [owner.id, owner] }.freeze
        )
      rescue => e
        {parse_error: e.message, source_role: role}
      end

      # A nested heading is ownable when it has no descendant headings. Ancestor
      # headings remain unmanaged framing, so edits to them still fail closed.
      def independently_ownable_headings(headings)
        headings.each_with_index.reject do |heading, index|
          headings[(index + 1)..].any? do |candidate|
            candidate.level > heading.level &&
              headings[(index + 1)..].take_while { |item| item.level > heading.level }.include?(candidate)
          end
        end.map(&:first)
      end

      def heading_only_prefix?(source, headings, first_owner_start)
        prefix = source.byteslice(0...first_owner_start).to_s
        heading_lines = headings.select { |heading| line_start_byte(source, heading.start_line) < first_owner_start }
        heading_lines.any? && prefix.lines.all? do |line|
          line.strip.empty? || heading_lines.any? do |heading|
            line.strip.match?(/\A\#{1,6}\s+#{Regexp.escape(heading.text.to_s)}\s*\z/)
          end
        end
      end

      def parse_ast(source, role)
        return {parse_error: "Markdown source must be a String", source_role: role} unless source.is_a?(String)

        parser_source = source.dup.force_encoding(Encoding::UTF_8)
        return {parse_error: "Markdown source must be valid UTF-8", source_role: role} unless
          parser_source.valid_encoding?
        return {parse_error: "Markdown source contains a NUL byte", source_role: role} if source.include?("\0")

        _root, headings = backend.parse(parser_source)
        {headings: headings}
      rescue => e
        {parse_error: e.message, source_role: role}
      end

      def line_start_byte(source, line)
        return if line.negative?
        return 0 if line.zero?

        offset = 0
        source.each_line.with_index do |text, index|
          return offset if index == line

          offset += text.bytesize
        end
        nil
      end

      def owner_id(signature)
        fingerprint(JSON.generate(Ast::Merge.json_ready(signature)))
      end

      def fingerprint(value)
        Digest::SHA256.hexdigest(value)
      end

      def diff_documents(before, after)
        ordered_ids(before, after).filter_map do |id|
          left = before.by_id[id]
          right = after.by_id[id]
          next if equivalent?(left, right)

          {
            path: owner_path(left || right),
            before: owner_state(left),
            after: owner_state(right),
            change: change_kind(left, right)
          }.freeze
        end.freeze
      end

      def ordered_ids(*documents)
        documents.flat_map { |document| document.owners.map(&:id) }.uniq
      end

      def equivalent?(left, right)
        return true if left.nil? && right.nil?
        return false unless left && right

        left.fingerprint == right.fingerprint
      end

      def change_kind(before, after)
        return :added unless before
        return :deleted unless after

        :edited
      end

      def owner_state(owner)
        {present: !owner.nil?, fingerprint: owner&.fingerprint, source_role: owner&.role}
      end

      def owner_path(owner)
        owner ? owner.signature.inspect : "<document>"
      end

      def owner_description(owner)
        {
          path: owner_path(owner),
          signature: owner.signature,
          source_role: owner.role,
          byte_range: [owner.start_byte, owner.end_byte]
        }
      end

      def parse_failure(operation, request, role, parsed)
        category = if parsed[:parse_error]
          :parse_error
        else
          parsed[:ambiguous] ? :ambiguous_owner : :unsafe_source_range
        end
        failure(
          operation,
          request,
          category: category,
          message: "#{role} Markdown parse error: #{failure_detail(parsed)}",
          source_role: role
        )
      end

      def failure_detail(parsed)
        parsed[:parse_error] || parsed[:ambiguous]&.inspect || parsed[:unsafe]&.inspect
      end

      def provider_failure?(value)
        value.is_a?(Hash) &&
          (value[:ok] == false || value.key?(:parse_error) || value.key?(:ambiguous) || value.key?(:unsafe))
      end

      def result(operation, request, changes: [], verification: {}, **payload)
        Ast::Merge::ProviderResult.build(
          operation: operation,
          success: true,
          envelope: envelope(request, changes: changes, verification: verification),
          **payload
        )
      end

      def failure(operation, request, category:, message:, **payload)
        Ast::Merge::ProviderResult.build(
          operation: operation,
          success: false,
          envelope: envelope(
            request,
            diagnostics: [{category: category, severity: :error, message: message, blocking: true}]
          ),
          **payload
        )
      end

      def envelope(request, **fields)
        {
          provider: {
            provider_id: provider_id,
            family: family,
            dialect: request[:dialect] || backend.dialects.first,
            backend: request[:backend] || backend.id,
            package: backend.package
          },
          profile: {profile_id: request[:profile_id] || DEFAULT_PROFILE}
        }.merge(fields)
      end
    end
    # rubocop:enable Metrics/AbcSize, Metrics/ClassLength, Metrics/CyclomaticComplexity, Metrics/MethodLength, Metrics/PerceivedComplexity
  end
end
