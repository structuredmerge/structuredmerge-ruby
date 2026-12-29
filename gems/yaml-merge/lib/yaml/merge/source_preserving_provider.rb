# frozen_string_literal: true

module Yaml
  # Parser-neutral YAML structural merge provider integration.
  module Merge
    # Analyzes and diffs top-level YAML mappings with the configured backend.
    # The core walk merges whole documents, whichever backend is configured.
    class SourcePreservingProvider
      DEFAULT_PROFILE = :source_preserving
      DIALECTS = %i[yaml].freeze
      # This provider's own names for its backend and profile, not core's.
      SELECTORS = %i[provider_id backend profile_id].freeze

      Entry = Data.define(
        :key,
        :start_line,
        :end_line,
        :semantic,
        :attributes,
        :role
      )
      Document = Data.define(
        :role,
        :analysis,
        :entries,
        :by_key,
        :issues,
        :document_attributes
      )

      def provider_id = self.class::PROVIDER_ID
      def family = "yaml"
      def backend_reference = self.class::BACKEND
      def backend_id = backend_reference.id.to_sym
      def package_name = self.class::PACKAGE_NAME
      def package_version = self.class::PACKAGE_VERSION
      def role = self.class.const_defined?(:ROLE, false) ? self.class::ROLE : :backend

      def capabilities
        {
          operations: Ast::Merge::ProviderContract::OPERATIONS,
          dialects: DIALECTS,
          backends: [backend_id],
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
          extensions: analysis_extensions(document),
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

      def merge2(request) = core_merge(:merge2, request)
      def merge3(request) = core_merge(:merge3, request)

      private

      def core_merge(operation, request)
        merged = ::Yaml::Merge.typed_core_provider.public_send(operation, request.except(*SELECTORS))
        merged.merge(envelope(request))
      end

      def analyze_role(_role, _source)
        raise NotImplementedError, "#{self.class} must implement #analyze_role"
      end

      def invalid_document(role, category, message)
        Document.new(
          role: role,
          analysis: nil,
          entries: [].freeze,
          by_key: {}.freeze,
          issues: [issue(category, message)].freeze,
          document_attributes: {}
        )
      end

      def analysis_payload(document)
        {
          dialect: "yaml",
          backend: backend_id.to_s,
          document_attributes: document.document_attributes,
          entries: document.entries.map do |entry|
            {
              key: entry.key,
              value: entry.semantic,
              attributes: entry.attributes,
              source_lines: [entry.start_line, entry.end_line]
            }
          end,
          structurally_unambiguous: document.issues.empty?
        }
      end

      def analysis_extensions(_document)
        []
      end

      def mapping_changes(before, after)
        ordered_keys(before, after).filter_map do |key|
          left = before.by_key[key]
          right = after.by_key[key]
          next if semantic_entry_state(left) == semantic_entry_state(right)

          {path: "/#{key}", ours: :unchanged, theirs: change_kind(left, right)}.freeze
        end.freeze
      end

      def semantic_entry_state(entry)
        entry && [entry.semantic, entry.attributes]
      end

      def ordered_keys(*documents)
        documents.flat_map { |document| document.entries.map(&:key) }.uniq
      end

      def change_kind(before, after)
        return :added unless before
        return :deleted unless after

        :edited
      end

      def issue(category, message, **metadata)
        {category: category, message: message, **metadata}.freeze
      end

      def invalid_document_failure(operation, request, documents)
        diagnostics = documents.flat_map do |document|
          document.issues.map do |item|
            item.merge(severity: :warning, blocking: true, source_role: document.role).freeze
          end
        end
        Ast::Merge::ProviderResult.build(
          operation: operation,
          success: false,
          envelope: envelope(request, diagnostics: diagnostics),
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
            dialect: request[:dialect] || :yaml,
            backend: request[:backend] || backend_id,
            package: package_name,
            package_version: package_version
          },
          profile: {profile_id: request[:profile_id] || DEFAULT_PROFILE}
        }.merge(fields)
      end
    end
  end
end
