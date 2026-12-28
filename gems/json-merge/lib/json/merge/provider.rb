# frozen_string_literal: true

require_relative "typed_core_provider"

module Json
  module Merge
    # Portable JSON-family provider for Ast::Merge dispatch.
    # Merges are inherited: core walks both the directional and the three-way
    # merge. Analysis and diffs describe parsed JSON values.
    class Provider < TypedCoreProvider
      PROVIDER_ID = "ruby.json"
      DEFAULT_PROFILE = :source_preserving

      def analyze(request)
        dialect = dialect_for(request)
        parsed = Json::Merge.parse_json(request.fetch(:source), dialect, backend: request[:backend])
        return parse_failure(:analyze, :source, parsed, request) unless parsed[:ok]

        result(
          :analyze,
          request,
          analysis: parsed.fetch(:analysis),
          verification: {source_parsed: true}
        )
      end

      def diff2(request)
        before = parse_role!(:diff2, request, :before)
        return before if provider_failure?(before)

        after = parse_role!(:diff2, request, :after)
        return after if provider_failure?(after)

        changes = diff_values(before, after, path: "")
        result(
          :diff2,
          request,
          diff: {changes: changes, before: before, after: after},
          changes: changes,
          verification: {before_parsed: true, after_parsed: true}
        )
      end

      private

      # The grammar's registry id. Core reads the same tree-sitter grammar.
      def parser_backends = [Json::Merge::TREE_SITTER_BACKEND.id.to_sym]
      def parser_backend_available?(_backend) = super("rust_tslp")
      def register_parser_backend(dialect, _backend) = super(dialect, "rust_tslp")

      def parse_role!(operation, request, role)
        Json::Merge.json_value_for_source(
          request.fetch(:"#{role}_source"),
          dialect: dialect_for(request),
          backend: request[:backend]
        )
      rescue Json::Merge::ParseError => e
        failure(
          operation,
          request,
          category: :parse_error,
          message: "#{role} parse error: #{e.message}",
          source_role: role
        )
      end

      def diff_values(before, after, path:)
        return [] if before == after
        return diff_objects(before, after, path: path) if before.is_a?(Hash) && after.is_a?(Hash)

        [{path: path, ours: :unchanged, theirs: :edited}.freeze]
      end

      def diff_objects(before, after, path:)
        ordered_diff_keys(before, after).flat_map do |key|
          child_path = "#{path}/#{escape_path_segment(key)}"
          if !before.key?(key)
            [{path: child_path, ours: :unchanged, theirs: :added}.freeze]
          elsif !after.key?(key)
            [{path: child_path, ours: :unchanged, theirs: :deleted}.freeze]
          else
            diff_values(before.fetch(key), after.fetch(key), path: child_path)
          end
        end.freeze
      end

      def ordered_diff_keys(before, after)
        [*before.keys, *after.keys].uniq
      end

      def escape_path_segment(key)
        key.to_s.gsub("~", "~0").gsub("/", "~1")
      end

      def result(operation, request, verification:, changes: [], **payload)
        Ast::Merge::ProviderResult.build(
          operation: operation,
          success: true,
          envelope: {
            provider: provider_metadata(request),
            profile: profile_metadata(request),
            changes: changes,
            verification: verification
          },
          **payload
        )
      end

      def failure(operation, request, category:, message:, **payload)
        Ast::Merge::ProviderResult.build(
          operation: operation,
          success: false,
          envelope: {
            provider: provider_metadata(request),
            profile: profile_metadata(request),
            diagnostics: [{category: category, severity: :error, message: message, blocking: true}]
          },
          **payload
        )
      end

      def parse_failure(operation, role, parsed, request)
        diagnostic = parsed.fetch(:diagnostics).first || {}
        failure(
          operation,
          request,
          category: :parse_error,
          message: "#{role} parse error: #{diagnostic[:message]}",
          source_role: role
        )
      end

      def provider_failure?(value)
        value.is_a?(Hash) && value[:ok] == false
      end

      def provider_metadata(request)
        {
          provider_id: provider_id,
          family: family,
          dialect: dialect_for(request),
          backend: request[:backend],
          package: PACKAGE,
          package_version: package_version
        }.compact
      end

      def profile_metadata(request)
        {profile_id: request[:profile_id] || DEFAULT_PROFILE}
      end

      def dialect_for(request)
        (request[:dialect] || :json).to_sym
      end
    end
  end
end
