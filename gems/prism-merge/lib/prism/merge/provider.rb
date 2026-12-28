# frozen_string_literal: true

require "digest"

module Prism
  module Merge
    # Ruby provider backed by Prism: top-level owners for analysis and diffs, the core walk for merges.
    # rubocop:disable Metrics/AbcSize, Metrics/ClassLength, Metrics/CyclomaticComplexity, Metrics/MethodLength, Metrics/ParameterLists, Metrics/PerceivedComplexity -- provider decisions, source plans, and verification form one boundary
    class Provider
      DEFAULT_PROFILE = :source_preserving
      Owner = Data.define(:id, :signature, :fingerprint, :start_line, :end_line, :role)
      Document = Data.define(:source, :analysis, :owners, :by_id)

      def provider_id = "ruby.ruby.prism"
      def family = "ruby"

      def capabilities
        {
          operations: Ast::Merge::ProviderContract::OPERATIONS,
          dialects: %i[ruby],
          backends: %i[prism],
          profiles: [DEFAULT_PROFILE],
          role: :backend,
          source_preservation: %i[exact_source owner_fragments line_provenance reparse semantic_verification]
        }.freeze
      end

      def analyze(request)
        document = parse_document(:analyze, request, :source)
        return document if provider_failure?(document)

        result(
          :analyze,
          request,
          analysis: {
            backend: "prism",
            valid: true,
            owners: document.owners.map { |owner| owner_description(owner) }
          },
          verification: {source_parsed: true}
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
          verification: {before_parsed: true, after_parsed: true}
        )
      end

      def merge2(request)
        core_result(:merge2, request, :incoming_source, :current_source, *TypedCoreProvider::MERGE2_FIELDS)
      end

      def merge3(request)
        core_result(:merge3, request, :base_source, :ours_source, :theirs_source, *TypedCoreProvider::MERGE3_FIELDS)
      end

      private

      # The core walk decides every merge, over the tree of core's own Prism parser.
      def core_result(operation, request, *fields)
        merged = Prism::Merge.typed_core_provider.public_send(operation, request.slice(*fields).merge(dialect: :ruby))
        Ruby::Merge::CoreMerge.provider_result(operation, merged, envelope(request))
      end

      def parse_document(operation, request, role)
        source = request.fetch((role == :source) ? :source : :"#{role}_source")
        parsed = parse_source(source, role)
        return parse_failure(operation, request, role, parsed) if provider_failure?(parsed)

        parsed
      end

      def parse_source(source, role)
        analysis = Prism::Merge::FileAnalysis.new(source, source_label: role.to_s)
        unless analysis.valid?
          return {
            parse_error: analysis.errors.map(&:message).join("; "),
            source_role: role
          }
        end

        owners = analysis.nodes_with_comments.map do |node_info|
          signature = node_info.fetch(:signature)
          Owner.new(
            id: owner_id(signature),
            signature: signature,
            fingerprint: owner_fingerprint(source, node_info),
            start_line: node_info.fetch(:line_range).begin,
            end_line: node_info.fetch(:line_range).end,
            role: role
          )
        end
        duplicate = owners.group_by(&:id).find { |_id, matches| matches.length > 1 }
        return {ambiguous_owner: duplicate.first, source_role: role} if duplicate

        Document.new(
          source: source,
          analysis: analysis,
          owners: owners.freeze,
          by_id: owners.to_h { |owner| [owner.id, owner] }.freeze
        )
      rescue Prism::Merge::Error => e
        {parse_error: e.message, source_role: role}
      end

      def semantic_fingerprint(value)
        case value
        when ::Prism::Node
          fields = value.deconstruct_keys(nil).reject do |key, _item|
            key == :node_id || key == :location || key.to_s.end_with?("_loc")
          end
          [value.type, fields.map { |key, item| [key, semantic_fingerprint(item)] }]
        when Array
          value.map { |item| semantic_fingerprint(item) }
        when Hash
          value.map { |key, item| [key, semantic_fingerprint(item)] }
        else
          value
        end
      end

      def owner_fingerprint(source, node_info)
        range = node_info.fetch(:line_range)
        {
          ast: semantic_fingerprint(node_info.fetch(:node)),
          source: source.lines.slice(range.begin - 1, range.end - range.begin + 1).join.delete_suffix("\n"),
          leading_comments: node_info.fetch(:leading_comments).map(&:slice),
          inline_comments: node_info.fetch(:inline_comments).map(&:slice)
        }.freeze
      end

      def owner_id(signature)
        Digest::SHA256.hexdigest(Marshal.dump(signature))
      end

      def owner_path(owner)
        owner ? owner.signature.inspect : "<document>"
      end

      def owner_description(owner)
        {
          path: owner_path(owner),
          signature: owner.signature,
          line_range: [owner.start_line, owner.end_line]
        }
      end

      def diff_documents(before, after)
        ordered_ids(before, after).filter_map do |id|
          left = before.by_id[id]
          right = after.by_id[id]
          next if left && right && left.fingerprint == right.fingerprint

          {
            path: owner_path(left || right),
            ours: :unchanged,
            theirs: change_kind(left, right)
          }.freeze
        end.freeze
      end

      def ordered_ids(*documents)
        documents.flat_map { |document| document.owners.map(&:id) }.uniq
      end

      def change_kind(before, after)
        return :added unless before
        return :deleted unless after

        :edited
      end

      def parse_failure(operation, request, role, parsed)
        detail = parsed[:parse_error] || "ambiguous duplicate owner #{parsed[:ambiguous_owner].inspect}"
        failure(
          operation,
          request,
          category: parsed[:parse_error] ? :parse_error : :ambiguous_owner,
          message: "#{role} parse error: #{detail}",
          source_role: role
        )
      end

      def provider_failure?(value)
        value.is_a?(Hash) && (value[:ok] == false || value.key?(:parse_error) || value.key?(:ambiguous_owner))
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
            dialect: request[:dialect] || :ruby,
            backend: request[:backend] || :prism,
            package: Prism::Merge::PACKAGE_NAME,
            package_version: Prism::Merge::Version::VERSION
          },
          profile: {profile_id: request[:profile_id] || DEFAULT_PROFILE}
        }.merge(fields)
      end
    end
    # rubocop:enable Metrics/AbcSize, Metrics/ClassLength, Metrics/CyclomaticComplexity, Metrics/MethodLength, Metrics/ParameterLists, Metrics/PerceivedComplexity
  end
end
