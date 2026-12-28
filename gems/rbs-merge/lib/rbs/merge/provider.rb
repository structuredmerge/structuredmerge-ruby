# frozen_string_literal: true

require "digest"
require "json"

module Rbs
  module Merge
    # RBS provider: normalized declarations for analysis and diffs, the core walk for merges.
    # rubocop:disable Metrics/AbcSize, Metrics/ClassLength, Metrics/CyclomaticComplexity, Metrics/MethodLength, Metrics/ParameterLists, Metrics/PerceivedComplexity -- provider decisions, source plans, and verification form one boundary
    class Provider
      DEFAULT_PROFILE = :source_preserving
      SUPPORTED_BACKENDS = %i[rbs tslp kreuzberg-language-pack].freeze
      Owner = Data.define(:id, :signature, :fingerprint, :start_line, :end_line, :role)
      Document = Data.define(:source, :analysis, :owners, :by_id, :backend)

      def provider_id = "ruby.rbs"
      def family = "rbs"

      def capabilities
        {
          operations: Ast::Merge::ProviderContract::OPERATIONS,
          dialects: %i[rbs],
          backends: SUPPORTED_BACKENDS,
          profiles: [DEFAULT_PROFILE],
          role: :workflow,
          parser_requirements: {
            allowed_backend_families: %w[rbs tree-sitter],
            required_capabilities: %w[normalized-nodes exact-byte-spans]
          },
          source_preservation: %i[exact_source declaration_fragments line_provenance reparse semantic_verification]
        }.freeze
      end

      def analyze(request)
        document = parse_document(:analyze, request, :source)
        return document if provider_failure?(document)

        result(
          :analyze,
          request,
          analysis: {
            backend: document.backend.to_s,
            valid: true,
            declarations: document.owners.map { |owner| owner_description(owner) }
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
        core_result(:merge2, request, :incoming_source, :current_source)
      end

      def merge3(request)
        core_result(:merge3, request, :base_source, :ours_source, :theirs_source, *TypedCoreProvider::MERGE3_FIELDS)
      end

      private

      # The core walk decides every merge. It parses with its own tree-sitter runtime,
      # so the requested backend serves analysis and diffs only.
      def core_result(operation, request, *fields)
        merged = Rbs::Merge.typed_core_provider.public_send(operation, request.slice(*fields).merge(dialect: :rbs))
        payload = merged.slice(:output, :conflicted_output, :typed_result).compact
        rejected = merged.fetch(:diagnostics).find { |diagnostic| diagnostic[:category] == :parse_error }
        payload[:source_role] = source_role(rejected) if rejected && !merged.fetch(:ok)
        Ast::Merge::ProviderResult.build(
          operation: operation,
          success: merged.fetch(:ok),
          envelope: envelope(request, **merged.slice(:diagnostics, :changes, :conflicts, :render_report, :verification)),
          **payload
        )
      end

      # The input a diagnostic is about.
      def source_role(diagnostic)
        Array(diagnostic.dig(:typed_record, :canonical, :source_refs)).first&.fetch(:role)&.to_sym
      end

      def parse_document(operation, request, role)
        source = request.fetch((role == :source) ? :source : :"#{role}_source")
        parsed = parse_source(source, role, request)
        return parse_failure(operation, request, role, parsed) if provider_failure?(parsed)

        parsed
      end

      def parse_source(source, role, request)
        analysis = with_requested_backend(request) { FileAnalysis.new(source) }
        return {parse_error: analysis.errors.map(&:to_s).join("; "), source_role: role} unless analysis.errors.empty?

        owners = analysis.declarations.map do |declaration|
          wrapper = NodeWrapper.new(
            declaration,
            lines: source.split("\n", -1),
            source: source,
            backend: analysis.backend
          )
          unless safe_declaration_range?(source, declaration, wrapper, analysis.backend)
            return {unsafe_range: wrapper.signature, source_role: role}
          end

          signature = wrapper.signature
          Owner.new(
            id: owner_id(signature),
            signature: signature,
            fingerprint: owner_fingerprint(source, declaration, wrapper, analysis.backend),
            start_line: wrapper.start_line,
            end_line: wrapper.end_line,
            role: role
          )
        end
        duplicate = owners.group_by(&:id).find { |_id, matches| matches.length > 1 }
        return {ambiguous_owner: duplicate.first, source_role: role} if duplicate
        return {unsafe_range: :overlapping_declarations, source_role: role} unless non_overlapping?(owners)

        Document.new(
          source: source,
          analysis: analysis,
          owners: owners.freeze,
          by_id: owners.to_h { |owner| [owner.id, owner] }.freeze,
          backend: analysis.backend
        )
      rescue => e
        {parse_error: e.message, source_role: role}
      end

      def safe_range?(source, location)
        return false unless location
        return false unless location.start_line.positive? && location.end_line >= location.start_line
        return false unless location.start_column.zero?
        return false if location.start_pos.negative? || location.end_pos > source.length

        line_end = source.index("\n", location.end_pos) || source.length
        source[location.end_pos...line_end].to_s.each_byte.all? { |byte| [9, 13, 32].include?(byte) }
      end

      def safe_declaration_range?(source, declaration, wrapper, backend)
        return safe_range?(source, declaration.location) if backend == :rbs
        return false unless wrapper.start_line&.positive? && wrapper.end_line.to_i >= wrapper.start_line
        return false unless declaration.respond_to?(:start_byte) && declaration.respond_to?(:end_byte)

        bytes = source.b
        start_byte = declaration.start_byte
        end_byte = declaration.end_byte
        return false unless start_byte && end_byte && start_byte >= 0 && end_byte <= bytes.bytesize
        return false unless point_column(declaration.start_point) == 0

        line_end = bytes.index("\n", end_byte) || bytes.bytesize
        bytes.byteslice(end_byte...line_end).to_s.each_byte.all? { |byte| [9, 13, 32].include?(byte) }
      end

      def point_column(point)
        return point.column if point.respond_to?(:column)
        return point[:column] if point.respond_to?(:[])

        nil
      end

      def non_overlapping?(owners)
        owners.each_cons(2).all? { |left, right| left.end_line < right.start_line }
      end

      def owner_fingerprint(source, declaration, wrapper, backend)
        exact_source = if backend == :rbs
          location = declaration.location
          source.byteslice(location.start_pos...location.end_pos)
        else
          source.byteslice(declaration.start_byte...declaration.end_byte)
        end
        fingerprint_value = [semantic_projection(declaration, wrapper, backend), exact_source]
        Digest::SHA256.hexdigest(JSON.generate(Ast::Merge.json_ready(fingerprint_value)))
      end

      def semantic_projection(declaration, wrapper, backend)
        return NativeProjection.call(declaration) if backend == :rbs

        [wrapper.signature, tree_projection(declaration)]
      end

      def tree_projection(node)
        children = []
        node.each { |child| children << tree_projection(child) } if node.respond_to?(:each)
        leaf_text = node.text.to_s if children.empty? && node.respond_to?(:text)
        [node.type.to_s, leaf_text, children]
      end

      def with_requested_backend(request, &block)
        backend = request[:backend]
        return yield unless backend

        TreeHaver.with_backend(backend, &block)
      end

      def owner_id(signature)
        Digest::SHA256.hexdigest(JSON.generate(Ast::Merge.json_ready(signature)))
      end

      def owner_path(owner)
        owner ? owner.signature.inspect : "<document>"
      end

      def owner_description(owner)
        {
          path: owner_path(owner),
          signature: owner.signature,
          source_role: owner.role,
          line_range: [owner.start_line, owner.end_line]
        }
      end

      def diff_documents(before, after)
        ordered_ids(before, after).filter_map do |id|
          left = before.by_id[id]
          right = after.by_id[id]
          next if equivalent?(left, right)

          {
            path: owner_path(left || right),
            before: change_side(left),
            after: change_side(right),
            change: change_kind(left, right)
          }.freeze
        end.freeze
      end

      def change_side(owner)
        return {present: false} unless owner

        {present: true, source_role: owner.role, line_range: [owner.start_line, owner.end_line]}
      end

      def ordered_ids(*documents)
        documents.flat_map { |document| document.owners.map(&:id) }.uniq
      end

      def change_kind(before, after)
        return :added unless before
        return :deleted unless after

        :edited
      end

      def equivalent?(left, right)
        return true if left.nil? && right.nil?
        return false unless left && right

        left.fingerprint == right.fingerprint
      end

      def parse_failure(operation, request, role, parsed)
        category = if parsed[:parse_error]
          :parse_error
        elsif parsed[:ambiguous_owner]
          :ambiguous_owner
        else
          :unsafe_source_range
        end
        failure(
          operation,
          request,
          category: category,
          message: "#{role} parse error: #{failure_detail(parsed)}",
          source_role: role
        )
      end

      def failure_detail(parsed)
        return parsed[:parse_error] if parsed[:parse_error]
        return "ambiguous duplicate declaration #{parsed[:ambiguous_owner].inspect}" if parsed[:ambiguous_owner]

        "unsafe declaration range #{parsed[:unsafe_range].inspect}"
      end

      def provider_failure?(value)
        value.is_a?(Hash) &&
          (value[:ok] == false || value.key?(:parse_error) || value.key?(:ambiguous_owner) || value.key?(:unsafe_range))
      end

      def result(operation, request, changes: [], diagnostics: [], render_report: {}, verification: {}, **payload)
        Ast::Merge::ProviderResult.build(
          operation: operation,
          success: true,
          envelope: envelope(
            request,
            changes: changes,
            diagnostics: diagnostics,
            render_report: render_report,
            verification: verification
          ),
          **payload
        )
      end

      def failure(operation, request, category:, message:, changes: [], conflicts: [], fallbacks: [],
        render_report: {}, verification: {}, **payload)
        Ast::Merge::ProviderResult.build(
          operation: operation,
          success: false,
          envelope: envelope(
            request,
            changes: changes,
            conflicts: conflicts,
            fallbacks: fallbacks,
            diagnostics: [{category: category, severity: :error, message: message, blocking: true}],
            render_report: render_report,
            verification: verification
          ),
          **payload
        )
      end

      def envelope(request, **fields)
        {
          provider: {
            provider_id: provider_id,
            family: family,
            dialect: request[:dialect] || :rbs,
            backend: request[:backend] || :rbs,
            package: "rbs-merge",
            package_version: Rbs::Merge::Version::VERSION
          },
          profile: {profile_id: request[:profile_id] || DEFAULT_PROFILE}
        }.merge(fields)
      end
    end
    # rubocop:enable Metrics/AbcSize, Metrics/ClassLength, Metrics/CyclomaticComplexity, Metrics/MethodLength, Metrics/ParameterLists, Metrics/PerceivedComplexity
  end
end
