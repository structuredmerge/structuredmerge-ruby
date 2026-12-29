# frozen_string_literal: true

module Plain
  module Merge
    # Plain-text provider. The core walk merges files line by line; analysis
    # describes paragraph blocks.
    class Provider
      # This provider's own names for its backend and profile, not core's.
      SELECTORS = %i[provider_id backend profile_id].freeze

      def provider_id = "ruby.text"
      def family = "text"

      def capabilities
        {
          operations: Ast::Merge::ProviderContract::OPERATIONS,
          dialects: %i[text],
          backends: [Plain::Merge::BACKEND_REFERENCE.id.to_sym],
          profiles: %i[coarse_document],
          role: :workflow,
          source_preservation: %i[exact_source byte_spans reparse]
        }.freeze
      end

      def analyze(request)
        result(:analyze, request, analysis: Plain::Merge.analyze_text(request.fetch(:source)))
      end

      def diff2(request)
        before = request.fetch(:before_source)
        after = request.fetch(:after_source)
        changes = (before == after) ? [] : [classification(before, before, after)]
        result(:diff2, request, changes: changes, diff: {before: before, after: after, changes: changes})
      end

      def merge2(request) = core_merge(:merge2, request)
      def merge3(request) = core_merge(:merge3, request)

      private

      def core_merge(operation, request)
        merged = Plain::Merge.typed_core_provider.public_send(operation, request.except(*SELECTORS))
        merged.merge(envelope(request))
      end

      def classification(base, ours, theirs)
        {
          path: "",
          ours: (base == ours) ? :unchanged : :edited,
          theirs: (base == theirs) ? :unchanged : :edited
        }.freeze
      end

      def result(operation, request, changes: [], **payload)
        Ast::Merge::ProviderResult.build(
          operation: operation,
          success: true,
          envelope: envelope(request, changes: changes),
          **payload
        )
      end

      def envelope(request, **fields)
        {
          provider: {
            provider_id: provider_id,
            family: family,
            dialect: request[:dialect] || :text,
            backend: request[:backend] || Plain::Merge::BACKEND_REFERENCE.id.to_sym,
            package: Plain::Merge::PACKAGE_NAME,
            package_version: Plain::Merge::Version::VERSION
          },
          profile: {profile_id: request[:profile_id] || :coarse_document}
        }.merge(fields)
      end
    end
  end
end
