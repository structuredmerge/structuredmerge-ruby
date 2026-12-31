# frozen_string_literal: true

require "digest"
require "json"

module Ast
  module Merge
    # Shared typed transport adaptation. Subclasses select explicit Rust profiles.
    class TypedCoreProvider
      class UnsupportedCapabilityError < StandardError; end

      DIALECTS = %i[json jsonc json5].freeze
      ROLES = {analyze: %i[source], diff2: %i[before after], merge2: %i[incoming current],
               merge3: %i[base ours theirs]}.freeze
      VERIFICATION_FIELDS = %i[consumed_source_roles directional_roles_preserved base_participated
        classification_reached output_reparsed structural_equivalence preservation retained_source_regions].freeze
      # Only generated read-only data records are projected. Registry objects,
      # operation controls and executable handles must never be traversed.
      DATA_RECORDS = %w[OperationResult ResultProvider ResultProfile ResultParserSelection
        ResultVerification PreservationProperty ResultSourceRegion ResultRange ResultSpan ResultPoint
        ResultAnalysis ResultDiff ResultChange ResultConflict ResultDiagnostic
        DiagnosticRecord PortableDiagnostic DiagnosticOrigin DiagnosticSourceRef DiagnosticSubjectRef
        ConflictRecord PortableConflict ConflictSubject ConflictSourceAlternative ConflictClassification
        ConflictLocalization ConflictResolution ExactConflictRegion NativeExtension].freeze

      def self.available?
        require "structuredmerge_core" unless defined?(::StructuredmergeCore)
        ::StructuredmergeCore.respond_to?(:execute_operation) && TreeHaver::Backends::RustTslp.available?
      rescue LoadError
        false
      end

      def provider_id = self.class::PROVIDER_ID
      def family = self.class::FAMILY

      def capabilities
        {operations: self.class::OPERATIONS, dialects: self.class::DIALECTS, backends: parser_backends,
         profiles: [:source_preserving], role: :workflow,
         source_preservation: %i[exact_source byte_spans reparse]}.freeze
      end

      ROLES.each_key do |operation|
        define_method(operation) { |request| execute(operation, request) }
      end

      private

      def core = ::StructuredmergeCore

      def execute(operation, request)
        request = ProviderContract.normalize_hash(request)

        unless capabilities[:operations].include?(operation)
          return Ast::Merge::ProviderResult.unsupported(operation: operation,
            message: "Typed profile does not implement this operation")
        end

        fields = ROLES.fetch(operation).map { |role| (role == :source) ? :source : :"#{role}_source" }
        allowed = fields + %i[dialect provider_id family backend profile_id request_id] + additional_fields
        unless (request.keys - allowed).empty? &&
            self.class::DIALECTS.include?(request.fetch(:dialect, default_dialect).to_s.to_sym) &&
            [nil, *parser_backends.map(&:to_s)].include?(request[:backend]&.to_s) &&
            [nil, "source_preserving"].include?(request[:profile_id]&.to_s) &&
            [nil, provider_id].include?(request[:provider_id]) && [nil, family].include?(request[:family]&.to_s)
          return Ast::Merge::ProviderResult.unsupported(operation: operation,
            message: "Typed provider cannot honor the requested fields or selectors")
        end
        dialect = request.fetch(:dialect, default_dialect).to_s
        backend = request[:backend]&.to_s || default_parser_backend.to_s
        unless parser_backend_available?(backend)
          return Ast::Merge::ProviderResult.unsupported(operation: operation,
            message: "Requested parser backend #{backend} is unavailable")
        end

        parser_id = register_parser_backend(dialect, backend)
        sources = ROLES.fetch(operation).zip(fields).to_h do |role, field|
          text = request.fetch(field)
          unless text.is_a?(String) && [Encoding::UTF_8, Encoding::US_ASCII, Encoding::ASCII_8BIT].include?(text.encoding)
            raise ArgumentError, "Source must contain UTF-8 bytes"
          end

          text = text.dup.force_encoding(Encoding::UTF_8)
          raise ArgumentError, "Source must be valid UTF-8" unless text.valid_encoding?

          text.freeze
          [role, core::OperationSource.new(source_id: role.to_s, role: role, content: text,
            encoding: "utf-8", byte_length: text.bytesize, sha256: Digest::SHA256.hexdigest(text), extra: {})]
        end
        typed_request = core::OperationRequest.new(schema: "structuredmerge.operation-request/v1",
          request_id: request[:request_id] || "ruby-#{provider_id}-#{operation}", operation: policy(operation, request), sources: sources,
          provider_selection: core::MergeProviderSelection.new(provider_id: self.class::CORE_PROVIDER, family: family,
            dialect: dialect, profile_id: self.class::CORE_PROFILE, required_capabilities: [operation.to_s], extra: {}),
          parser_selection: core::OperationParserSelection.new(backend: parser_id, preference: [], required_capabilities: [], extra: {}),
          extensions: [], metadata: {}, extra: {})
        result = core.execute_operation(typed_request,
          core::ParseLimits.new(max_batch_items: 3, max_input_bytes: 64 * 1024 * 1024, max_nodes: 1_000_000,
            max_diagnostics: 1000))
        project(operation, request, result, backend)
      rescue UnsupportedCapabilityError => e
        Ast::Merge::ProviderResult.unsupported(operation: operation, message: e.message)
      rescue KeyError, ArgumentError, TypeError, RangeError => e
        Ast::Merge::ProviderResult.invalid_request(operation: operation, message: e.message)
      rescue RuntimeError => e
        Ast::Merge::ProviderResult.build(operation: operation, success: false,
          envelope: {diagnostics: [{category: :provider_failure, severity: :error, blocking: true, message: e.message}]})
      end

      def additional_fields
        %i[path_name labels conflict_marker_size concurrent_additions conflict_resolution add_template_only_items]
      end

      def parser_backends = [:rust_tslp]
      def default_parser_backend = parser_backends.first

      def parser_backend_available?(backend)
        backend == "rust_tslp" && self.class.available?
      end

      def register_parser_backend(dialect, backend)
        raise UnsupportedCapabilityError, "Unsupported parser backend #{backend}" unless backend == "rust_tslp"

        TreeHaver::Backends::RustTslp.register_language_parser(parser_language(dialect))
      end

      def default_dialect = self.class::DIALECTS.first
      def parser_language(dialect) = (dialect == "json") ? "json" : "json5"
      def owner_path(owner) = owner.fetch("path")

      def policy(operation, request)
        case operation
        when :analyze
          core::OperationPolicyAnalyze.new(value: core::AnalyzePolicy.new(extra: {}))
        when :diff2
          core::OperationPolicyDiff2.new(value: diff2_policy)
        when :merge2
          core::OperationPolicyMerge2.new(value: merge2_policy(request))
        when :merge3
          core::OperationPolicyMerge3.new(value: merge3_policy(request))
        end
      end

      def diff2_policy
        core::DiffPolicy.new(comparison_profile: "exact-source-owners", equivalence: ["exact-source"], extra: {})
      end

      def merge2_policy(request = {})
        options = {}
        options[:preference] = request[:preference].to_s unless request[:preference].nil?
        unless request[:add_template_only_nodes].nil?
          options[:add_template_only_nodes] = request[:add_template_only_nodes]
        end
        unless request[:add_template_only_items].nil?
          options[:add_template_only_items] = request[:add_template_only_items]
        end
        core::DirectionalMergePolicy.new(
          directional_merge: "template-into-current",
          render_policy: "source-preserving",
          **options,
          extra: {}
        )
      end

      def merge3_policy(request = {})
        width = request[:conflict_marker_size]
        labels = request.fetch(:labels, {}).to_h { |role, label| [role.to_s, label.to_s] }
        choices = request.slice(:concurrent_additions, :conflict_resolution).compact.transform_values(&:to_s)
        core::ThreeWayMergePolicy.new(
          render_policy: "source-preserving",
          fallback_policy: "none",
          conflict_marker_size: width && Integer(width.to_s, 10), # Git argv is textual.
          labels: labels,
          **choices,
          extra: {}
        )
      end

      # Only open metadata values are encoded by the generated binding; never
      # send or decode a whole-operation JSON string.
      def metadata(values)
        values.to_h { |key, value| [key, JSON.parse(value)] }
      end

      def project(operation, request, result, backend)
        changes = result.changes.map do |change|
          states = metadata(change.role_states)
          {id: change.id, path: change.path, subject_ref: change.subject_ref, change: change.classification.to_sym,
           before: revision(states["before"], :before, change.source_spans), after: revision(states["after"], :after, change.source_spans),
           source_spans: change.source_spans, metadata: metadata(change.metadata)}
        end
        diagnostics = result.diagnostics.map do |record|
          diagnostic = record.canonical || record.migration
          category = (diagnostic.code == "analysis.ambiguous_owner") ? :ambiguous_owner : diagnostic.category.to_sym
          {id: diagnostic.id, code: diagnostic.code, category: category,
           severity: diagnostic.severity.to_sym, message: diagnostic.message, blocking: diagnostic.blocking, typed_record: record}
        end
        conflicts = result.conflicts.map do |record|
          canonical = record.canonical
          native = canonical && metadata(canonical.classification.extra)["native_conflict"]
          native || {typed_record: record}
        end
        verification = VERIFICATION_FIELDS.to_h { |field| [field, result.verification.public_send(field)] }
        verification[:rust_core] = true
        payload = {output: result.output, conflicted_output: result.conflicted_output, typed_result: result}
        if result.analysis
          facts = metadata(result.analysis.extra)
          payload[:analysis] = {backend: backend.to_sym, valid: true, facts: facts,
                                 declarations: facts.fetch("owners").map do |owner|
                                   {path: owner_path(owner), signature: owner_path(owner), source_role: :source,
                                    line_range: line_range(owner.fetch("span")), byte_range: owner.fetch("span").fetch("range")}
                                 end}
        end
        payload[:diff] = {changes: changes} if result.diff
        projected = Ast::Merge::ProviderResult.build(operation: operation, success: result.ok,
          envelope: {provider: {provider_id: provider_id, family: family, dialect: request.fetch(:dialect, default_dialect),
                                backend: backend.to_sym, package: self.class::PACKAGE, package_version: package_version},
                     profile: {profile_id: :source_preserving, core_profile_id: result.profile.profile_id},
                     diagnostics: diagnostics, changes: changes, conflicts: conflicts,
                     render_report: metadata(result.render_report), verification: verification}, **payload)
        portable(projected)
      end

      def portable(value)
        case value
        when Hash then value.sort_by { |key, _item| key.to_s }.to_h { |key, item| [key, portable(item)] }
        when Array then value.map { |item| portable(item) }
        when String, Symbol, Numeric, TrueClass, FalseClass, NilClass then value
        else
          name = value.class.name
          unless name&.start_with?("StructuredmergeCore::") && DATA_RECORDS.include?(name.delete_prefix("StructuredmergeCore::"))
            raise TypeError, "Unsupported typed core data record"
          end

          value.class.public_instance_methods(false).sort.to_h do |field|
            raise TypeError, "Unexpected executable method on core data record" unless value.method(field).arity.zero?

            item = value.public_send(field)
            item = metadata(item) if %i[extra metadata data role_states render_report].include?(field)
            item = item.map { |entry| metadata(entry) } if field == :fallbacks
            item = JSON.parse(item) if field == :payload
            [field, portable(item)]
          end
        end
      end

      def revision(state, role, source_spans)
        return {present: false, source_role: role, line_range: [nil, nil]} unless state

        span = state.fetch("owner", state)["span"]
        unless span
          # Native-owner diffs carry regions rather than JSON owner records.
          # Line points come from the kernel's typed span, never host text scans.
          typed = source_spans.fetch(role)
          span = {"range" => {"start_byte" => typed.range.start_byte, "end_byte" => typed.range.end_byte},
                  "start_point" => {"row" => typed.start_point.row, "column" => typed.start_point.column},
                  "end_point" => {"row" => typed.end_point.row, "column" => typed.end_point.column}}
        end
        {present: true, source_role: role, line_range: line_range(span), byte_range: span.fetch("range")}
      end

      def line_range(span)
        start = span.fetch("start_point")
        finish = span.fetch("end_point")
        end_row = finish.fetch("row")
        end_row -= 1 if finish.fetch("column").zero? && end_row > start.fetch("row")
        [start.fetch("row") + 1, end_row + 1]
      end
    end
  end
end
