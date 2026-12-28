# frozen_string_literal: true

require "digest"
require "json"
require_relative "node_wrapper"
require_relative "file_analysis"
require_relative "test_harness_identity"

module Bash
  # Registration and default workflow provider for Bash.
  module Merge
    class << self
      def merge_provider
        @merge_provider ||= Provider.new
      end

      def register_provider!(replace: false)
        return unless Ast::Merge.respond_to?(:register_provider)

        Ast::Merge.register_provider(merge_provider, replace: replace)
      end
    end

    # Default Bash workflow provider. Merges are inherited: core walks both the
    # directional and the three-way merge. Analysis and diffs describe the
    # top-level owners of the native tree.
    # rubocop:disable Metrics/AbcSize, Metrics/ClassLength, Metrics/CyclomaticComplexity, Metrics/MethodLength, Metrics/ParameterLists, Metrics/PerceivedComplexity -- owner projection and result envelopes form one boundary
    class Provider < RustHostProvider
      PROVIDER_ID = "ruby.bash"
      DEFAULT_PROFILE = :source_preserving
      Owner = Data.define(:id, :signature, :fingerprint, :start_line, :end_line, :role)
      Document = Data.define(:owners, :by_id)

      def analyze(request)
        document = parse_document(:analyze, request, :source)
        return document if provider_failure?(document)

        result(
          :analyze,
          request,
          analysis: {
            backend: TREE_SITTER_BACKEND.id,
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

      private

      # The grammar's registry id. Core reads the same tree-sitter grammar.
      def parser_backends = [TREE_SITTER_BACKEND.id.to_sym]
      def parser_backend_available?(_backend) = super("rust_tslp")
      def register_parser_backend(dialect, _backend) = super(dialect, "rust_tslp")

      def parse_document(operation, request, role)
        source = request.fetch((role == :source) ? :source : :"#{role}_source")
        parsed = parse_source(source, role, request[:dialect])
        return parse_failure(operation, request, role, parsed) if provider_failure?(parsed)

        parsed
      end

      def parse_source(source, role, _dialect = nil)
        analysis = FileAnalysis.new(source)
        return {parse_error: analysis.errors.map(&:to_s).join("; "), source_role: role} unless analysis.valid?

        unstable_occurrences = Hash.new(0)
        owners = analysis.top_level_statements.map do |wrapper|
          return {unsafe_range: :heredoc, source_role: role} if wrapper.heredoc?
          return {unsafe_range: wrapper.signature, source_role: role} unless safe_range?(source, wrapper)

          signature = provider_signature(wrapper)
          return {unsafe_range: wrapper.type, source_role: role} unless signature

          occurrence = if stable_signature?(signature)
            nil
          else
            unstable_occurrences[signature] += 1
          end
          Owner.new(
            id: owner_id(occurrence ? [signature, occurrence] : signature),
            signature: signature,
            fingerprint: owner_fingerprint(wrapper),
            start_line: wrapper.start_line,
            end_line: wrapper.end_line,
            role: role
          )
        end
        duplicate = owners.group_by(&:id).find { |_id, matches| matches.length > 1 }
        return {ambiguous_owner: duplicate.first, source_role: role} if duplicate

        return {unsafe_range: :overlapping_declarations, source_role: role} unless non_overlapping?(owners)

        Document.new(
          owners: owners.freeze,
          by_id: owners.to_h { |owner| [owner.id, owner] }.freeze
        )
      rescue => e
        {parse_error: e.message, source_role: role}
      end

      def provider_signature(wrapper)
        if wrapper.function_definition?
          name = wrapper.function_name
          name && [:function, name]
        elsif wrapper.variable_assignment?
          name = wrapper.variable_name
          name && [:variable_assignment, name]
        elsif (identity = TestHarnessIdentity.for(wrapper))
          [:test_harness_call, *identity]
        else
          wrapper.signature
        end
      end

      def safe_range?(source, wrapper)
        bytes = source.b
        return false if wrapper.start_byte.negative? || wrapper.end_byte > bytes.bytesize
        return false if wrapper.end_byte < wrapper.start_byte

        line_start = bytes.rindex("\n", [wrapper.start_byte - 1, 0].max)
        line_start = line_start ? line_start + 1 : 0
        line_end = bytes.index("\n", wrapper.end_byte) || bytes.bytesize
        horizontal_whitespace?(bytes.byteslice(line_start...wrapper.start_byte).to_s) &&
          horizontal_whitespace?(bytes.byteslice(wrapper.end_byte...line_end).to_s)
      end

      def horizontal_whitespace?(value)
        value.each_byte.all? { |byte| [9, 13, 32].include?(byte) }
      end

      def non_overlapping?(owners)
        owners.each_cons(2).all? { |left, right| left.end_line < right.start_line }
      end

      def owner_fingerprint(wrapper)
        Digest::SHA256.hexdigest(
          JSON.generate(Ast::Merge.json_ready([wrapper.semantic_tree, wrapper.source_text]))
        )
      end

      def owner_id(signature)
        Digest::SHA256.hexdigest(JSON.generate(Ast::Merge.json_ready(signature)))
      end

      def declaration_path(owner)
        owner ? owner.signature.inspect : "<document>"
      end

      def owner_description(owner)
        {
          path: declaration_path(owner),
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
            path: declaration_path(left || right),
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

      def stable_signature?(signature)
        %i[function variable_assignment test_harness_call].include?(signature.first)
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

      def result(operation, request, verification:, changes: [], **payload)
        Ast::Merge::ProviderResult.build(
          operation: operation,
          success: true,
          envelope: envelope(
            request,
            changes: changes,
            verification: verification
          ),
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
            dialect: request[:dialect] || :bash,
            backend: request[:backend] || TREE_SITTER_BACKEND.id.to_sym,
            package: PACKAGE,
            package_version: package_version
          },
          profile: {profile_id: request[:profile_id] || DEFAULT_PROFILE}
        }.merge(fields)
      end
    end
    # rubocop:enable Metrics/AbcSize, Metrics/ClassLength, Metrics/CyclomaticComplexity, Metrics/MethodLength, Metrics/ParameterLists, Metrics/PerceivedComplexity
  end
end
