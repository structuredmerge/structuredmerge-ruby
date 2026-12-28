# frozen_string_literal: true

module Toml
  module Merge
    # rubocop:disable Metrics/AbcSize, Metrics/ClassLength, Metrics/CyclomaticComplexity, Metrics/MethodLength, Metrics/ParameterLists, Metrics/PerceivedComplexity -- root mapping ownership and its safety checks form one boundary
    # Parses with the configured backend. Analysis and diffs cover root
    # mappings; the core walk merges whole documents.
    class SourcePreservingProvider
      DEFAULT_PROFILE = :source_preserving
      DIALECTS = %i[toml].freeze
      MERGE_FIELDS = %i[path_name labels conflict_marker_size].freeze

      Entry = Data.define(
        :key,
        :start_line,
        :end_line,
        :fragment,
        :semantic,
        :attributes,
        :role,
        :ownership_provable
      )
      Document = Data.define(
        :role,
        :source,
        :analysis,
        :entries,
        :by_key,
        :issues,
        :document_attributes
      )
      Decision = Data.define(:key, :base, :ours, :theirs, :selected_role, :classification, :conflict)

      def provider_id = self.class::PROVIDER_ID
      def family = "toml"
      def backend_reference = self.class::BACKEND
      def backend_id = backend_reference.id
      def package_name = self.class::PACKAGE_NAME
      def package_version = self.class::PACKAGE_VERSION
      def role = self.class.const_defined?(:ROLE, false) ? self.class::ROLE : :backend

      def capabilities
        {
          operations: Ast::Merge::ProviderContract::OPERATIONS,
          dialects: DIALECTS,
          backends: [backend_id.to_sym],
          profiles: [DEFAULT_PROFILE],
          role: role,
          source_preservation: %i[exact_source byte_spans reparse]
        }.freeze
      end

      def analyze(request)
        document = analyze_role(:source, request.fetch(:source))
        return invalid_document_failure(:analyze, request, [document]) unless document.issues.empty?

        result(
          :analyze,
          request,
          analysis: analysis_payload(document),
          verification: {source_parsed: true, structurally_unambiguous: true}
        )
      end

      def diff2(request)
        before = analyze_role(:before, request.fetch(:before_source))
        after = analyze_role(:after, request.fetch(:after_source))
        unsafe = [before, after].reject { |document| document.issues.empty? }
        return invalid_document_failure(:diff2, request, unsafe) unless unsafe.empty?

        changes = mapping_changes(before, after)
        result(
          :diff2,
          request,
          diff: {before: analysis_payload(before), after: analysis_payload(after), changes: changes},
          changes: changes,
          verification: {before_parsed: true, after_parsed: true}
        )
      end

      def merge2(request) = core_merge(:merge2, request, %i[incoming current])
      def merge3(request) = core_merge(:merge3, request, %i[base ours theirs])

      private

      # The core can merge source its parser rejects as plain text. This
      # provider refuses it instead and names the role that failed.
      def core_merge(operation, request, roles)
        roles.each do |role|
          document = analyze_role(role, request.fetch(:"#{role}_source"))
          next if document.analysis

          return invalid_document_failure(operation, request, [document])
        end

        merged = ::Toml::Merge.typed_core_provider.public_send(
          operation, request.slice(*roles.map { |role| :"#{role}_source" }, *MERGE_FIELDS)
        )
        merged.merge(envelope(request))
      end

      def analyze_role(role, source)
        analysis = TreeHaver.with_backend(backend_id) { ::Toml::Merge::FileAnalysis.new(source) }
        unless analysis.valid?
          message = analysis.errors.map(&:to_s).join("; ")
          return invalid_document(role, source, :parse_error, message.empty? ? "TOML parse failed" : message)
        end

        issues = []
        if (table = analysis.tables.find(&:table?))
          issues << issue(
            :table,
            "TOML tables are outside root mapping analysis",
            source_lines: [table.start_line, table.effective_end_line]
          )
        end
        if (table_array = analysis.tables.find(&:array_of_tables?))
          issues << issue(
            :array_of_tables,
            "TOML arrays of tables are outside root mapping analysis",
            source_lines: [table_array.start_line, table_array.effective_end_line]
          )
        end
        entries = mapping_entries(analysis, source, role)
        duplicate = entries.group_by(&:key).find { |_key, matches| matches.length > 1 }
        if duplicate
          issues << issue(
            :duplicate_key,
            "Duplicate TOML key #{duplicate.first}",
            key: duplicate.first,
            source_lines: duplicate.last.map { |entry| [entry.start_line, entry.end_line] }
          )
        end
        entries.each do |entry|
          if entry.key.include?(".")
            issues << issue(
              :dotted_key,
              "TOML key #{entry.key} has ambiguous ownership",
              key: entry.key,
              source_lines: [entry.start_line, entry.end_line]
            )
          end
          next if entry.ownership_provable

          issues << issue(
            :unprovable_range,
            "TOML key #{entry.key} has no provable source range",
            key: entry.key,
            source_lines: [entry.start_line, entry.end_line]
          )
        end

        Document.new(
          role: role,
          source: source,
          analysis: analysis,
          entries: entries.freeze,
          by_key: entries.to_h { |entry| [entry.key, entry] }.freeze,
          issues: issues.freeze,
          document_attributes: node_attributes(analysis.root_node)
        )
      rescue TreeHaver::Error => e
        invalid_document(role, source, :parse_error, e.message)
      rescue => e
        invalid_document(role, source, :structural_error, e.message)
      end

      def invalid_document(role, source, category, message)
        Document.new(
          role: role,
          source: source,
          analysis: nil,
          entries: [].freeze,
          by_key: {}.freeze,
          issues: [issue(category, message)].freeze,
          document_attributes: {}
        )
      end

      def mapping_entries(analysis, source, role)
        analysis.root_pairs.filter_map.with_index do |pair, index|
          build_entry(analysis, pair, source, role, index)
        end
      end

      def build_entry(analysis, pair, source, role, index)
        key = pair.key_name
        value = pair.value_node
        key_line = pair.start_line
        value_end = pair.end_line
        return unless key && value && key_line && value_end && value_end >= key_line

        leading_start = owned_leading_start(analysis, pair, index, key_line)
        fragment = source_lines(source, leading_start, value_end)
        Entry.new(
          key: key,
          start_line: leading_start,
          end_line: value_end,
          fragment: fragment,
          semantic: node_semantic(value),
          attributes: node_attributes(value),
          role: role,
          ownership_provable: ownership_provable?(analysis, pair, index, key_line, leading_start)
        )
      end

      def owned_leading_start(analysis, pair, index, key_line)
        return key_line if index.zero?

        region = analysis.comment_attachment_for(pair)&.leading_region
        return key_line unless region && region.end_line == key_line - 1
        return key_line if region.metadata[:floating]

        region.start_line
      end

      def ownership_provable?(analysis, pair, index, key_line, leading_start)
        return true if leading_start == key_line
        return false if index.zero?

        region = analysis.comment_attachment_for(pair)&.leading_region
        region && !region.metadata[:floating] && region.start_line == leading_start
      end

      def node_semantic(node)
        {
          type: node.canonical_type.to_s,
          source_value: node.text
        }.freeze
      end

      def node_attributes(node)
        return {} unless node

        {
          type: node.type.to_s,
          canonical_type: node.canonical_type.to_s,
          signature: public_value(node.signature)
        }.freeze
      end

      def public_value(value)
        case value
        when Array then value.map { |item| public_value(item) }
        when Hash then value.to_h { |key, item| [key.to_s, public_value(item)] }
        when String, Integer, Float, TrueClass, FalseClass, NilClass then value
        else value.to_s
        end
      end

      def analysis_payload(document)
        {
          dialect: "toml",
          backend: backend_id,
          document_attributes: document.document_attributes,
          entries: document.entries.map do |entry|
            {
              key: entry.key,
              value: entry.semantic,
              attributes: entry.attributes,
              source_role: document.role,
              source_lines: [entry.start_line, entry.end_line]
            }
          end,
          structurally_unambiguous: document.issues.empty?
        }
      end

      def entry_state(entry)
        entry && [entry.semantic, entry.attributes, entry.fragment]
      end

      def mapping_changes(before, after)
        ordered_keys(before, after).filter_map do |key|
          left = before.by_key[key]
          right = after.by_key[key]
          next if entry_state(left) == entry_state(right)

          {path: "/#{key}", ours: :unchanged, theirs: change_kind(left, right)}.freeze
        end.freeze
      end

      def ordered_keys(*documents)
        documents.flat_map { |document| document.entries.map(&:key) }.uniq
      end

      def change_kind(before, after)
        return :added unless before
        return :deleted unless after

        :edited
      end

      def source_lines(source, start_line, end_line)
        return "" if end_line < start_line

        source.lines.slice(start_line - 1, end_line - start_line + 1).to_a.join
      end

      def issue(category, message, **metadata)
        {category: category, message: message, **metadata}.freeze
      end

      def diagnostics_for(*documents)
        documents.flat_map do |document|
          document.issues.map do |item|
            item.merge(severity: :error, blocking: true, source_role: document.role).freeze
          end
        end.freeze
      end

      def invalid_document_failure(operation, request, documents)
        Ast::Merge::ProviderResult.build(
          operation: operation,
          success: false,
          envelope: envelope(request, diagnostics: diagnostics_for(*documents)),
          source_role: documents.first.role
        )
      end

      def result(operation, request, changes: [], verification: {}, **payload)
        Ast::Merge::ProviderResult.build(
          operation: operation,
          success: true,
          envelope: envelope(request, changes: changes, verification: verification),
          **payload
        )
      end

      def envelope(request, **fields)
        {
          provider: {
            provider_id: provider_id,
            family: family,
            dialect: request[:dialect] || :toml,
            backend: request[:backend] || backend_id.to_sym,
            package: package_name,
            package_version: package_version
          },
          profile: {profile_id: request[:profile_id] || DEFAULT_PROFILE}
        }.merge(fields)
      end
    end
    # rubocop:enable Metrics/AbcSize, Metrics/ClassLength, Metrics/CyclomaticComplexity, Metrics/MethodLength, Metrics/ParameterLists, Metrics/PerceivedComplexity
  end
end
