# frozen_string_literal: true

require "set"

module Ast
  module Merge
    # Language-agnostic symbol-level impact analysis over SM-extracted FileFacts.
    #
    # Family gems (e.g. ruby-merge + prism-merge) extract FileFacts from
    # TreeHaver / FileAnalysis trees using TreeHaver::Base::Node#canonical_ast_fingerprint.
    # This module owns symbol diffing, transitive callee propagation, consumer
    # call-site matching, and verdict classification.
    module Impact
      SEVERITY = {
        removed: 3,
        signature_changed: 2,
        body_changed: 1,
        transitive_body_changed: 1
      }.freeze

      EXIT_CODES = {
        safe: 0,
        behavioral: 1,
        breaking: 2,
        unknown: 3
      }.freeze

      SymbolRecord = Data.define(
        :id, :name, :kind, :signature, :body_fingerprint, :callees, :exported, :file, :line
      ) do
        def to_h
          {
            id: id,
            name: name,
            kind: kind,
            signature: signature,
            body_fingerprint: body_fingerprint,
            callees: callees,
            exported: exported,
            file: file,
            line: line
          }
        end
      end

      CallSite = Data.define(:name, :qualifier, :file, :line, :offset, :target, :shape) do
        def to_h
          super
        end
      end

      DynamicEscape = Data.define(:kind, :file, :line, :snippet) do
        def to_h
          {kind: kind, file: file, line: line, snippet: snippet}
        end
      end

      FileFacts = Data.define(:file, :language, :symbols, :calls, :dynamic_escapes, :parse_errors)

      SymbolChange = Data.define(
        :symbol_id, :name, :kind, :file, :before_signature, :after_signature, :via
      ) do
        def breaking?
          kind == :removed || kind == :signature_changed
        end

        def severity
          SEVERITY.fetch(kind, 0)
        end

        def to_h
          {
            symbol_id: symbol_id,
            name: name,
            kind: kind.to_s,
            file: file,
            before_signature: before_signature,
            after_signature: after_signature,
            via: via
          }
        end
      end

      AffectedCall = Data.define(:call, :change, :matched_by) do
        def to_h
          {call: call.to_h, change: change.to_h, matched_by: matched_by}
        end
      end

      Report = Data.define(
        :verdict, :summary, :changed_symbols, :affected_calls, :dynamic_escapes, :parse_errors, :uncertainties
      ) do
        def exit_code
          EXIT_CODES.fetch(verdict, 3)
        end

        def to_h
          {
            verdict: verdict.to_s.upcase,
            summary: summary,
            changed_symbols: changed_symbols.map(&:to_h),
            affected_calls: affected_calls.map(&:to_h),
            dynamic_escapes: dynamic_escapes.map(&:to_h),
            uncertainties: uncertainties,
            coverage: uncertainties.empty? ? "complete_within_model" : "partial",
            parse_errors: parse_errors
          }
        end
      end

      module_function

      # Diff extracted FileFacts between two dependency versions, including
      # fixed-point transitive callee propagation inside the dependency.
      #
      # @param before [Array<FileFacts>]
      # @param after [Array<FileFacts>]
      # @return [Array<SymbolChange>]
      def diff_symbol_facts(before, after)
        before_map = {}
        before.each { |f| f.symbols.each { |s| before_map[s.id] = s } }

        after_map = {}
        after.each { |f| f.symbols.each { |s| after_map[s.id] = s } }

        changes = {}

        before_map.each do |id, before_sym|
          after_sym = after_map[id]
          if after_sym.nil?
            changes[id] = SymbolChange.new(
              symbol_id: before_sym.id,
              name: before_sym.name,
              kind: :removed,
              file: before_sym.file,
              before_signature: before_sym.signature,
              after_signature: nil,
              via: nil
            )
          elsif before_sym.signature != after_sym.signature || (before_sym.exported && !after_sym.exported)
            changes[id] = SymbolChange.new(
              symbol_id: after_sym.id,
              name: after_sym.name,
              kind: :signature_changed,
              file: after_sym.file,
              before_signature: before_sym.signature,
              after_signature: after_sym.signature,
              via: nil
            )
          elsif before_sym.body_fingerprint != after_sym.body_fingerprint
            changes[id] = SymbolChange.new(
              symbol_id: after_sym.id,
              name: after_sym.name,
              kind: :body_changed,
              file: after_sym.file,
              before_signature: before_sym.signature,
              after_signature: after_sym.signature,
              via: nil
            )
          end
        end

        callers = Hash.new { |map, key| map[key] = [] }
        after_map.each_value do |sym|
          sym.callees.each { |callee| callers[callee] << sym }
        end
        queue = changes.keys
        queue.each do |callee|
          callers[callee].each do |sym|
            next if changes.key?(sym.id) || !before_map.key?(sym.id)

            changes[sym.id] = SymbolChange.new(sym.id, sym.name, :transitive_body_changed,
              sym.file, before_map[sym.id].signature, sym.signature, changes.fetch(callee).name)
            queue << sym.id
          end
        end
        changes.values
      end

      def accepts?(signature, shape)
        count = shape[:count]
        keys = shape[:keys]
        return false if count < signature[:min] || (signature[:max] && count > signature[:max])
        return false unless (signature[:required] - keys).empty?

        !signature[:allowed] || (keys - signature[:allowed]).empty?
      end

      def analyze(before:, after:, consumer:)
        issues = []
        errors = []
        {before: before, after: after, consumer: consumer}.each do |role, files|
          issues << "#{role}: no supported files" if files.empty?
          files.each do |facts|
            facts.parse_errors.each { |error| errors << "#{role}/#{facts.file}: #{error}" }
          end
        end
        issues.concat(errors)
        [before, after].each do |files|
          files.flat_map(&:symbols).group_by(&:id).each do |id, records|
            issues << "ambiguous declaration: #{id}" if records.size > 1
          end
        end
        changes = issues.empty? ? diff_symbol_facts(before, after) : []
        by_id = changes.to_h { |change| [change.symbol_id, change] }
        names = changes.map(&:name).to_set
        prior = before.flat_map(&:symbols).to_h { |sym| [sym.id, sym] }
        current = after.flat_map(&:symbols).to_h { |sym| [sym.id, sym] }
        escapes = (before + after + consumer).flat_map(&:dynamic_escapes)
        issues << "dynamic dispatch" if (before + after).any? { |f| f.dynamic_escapes.any? } || (changes.any? && escapes.any?)
        affected = []
        consumer.flat_map(&:calls).each do |call|
          id = call.target
          if id.nil?
            issues << "unresolved #{call.name} at #{call.file}:#{call.line}" if names.include?(call.name)
            next
          end
          if id.end_with?(".new") && !prior.key?(id) && !current.key?(id)
            id = id.delete_suffix(".new") + "#initialize"
          end
          change = by_id[id]
          next unless change

          if change.kind == :signature_changed && prior[id].exported == current[id].exported
            unless call.shape && accepts?(change.before_signature, call.shape)
              issues << "unresolved arguments for #{id}"
              next
            end
            if accepts?(change.after_signature, call.shape)
              next if prior[id].body_fingerprint == current[id].body_fingerprint

              change = change.with(kind: :body_changed)
            end
          end
          affected << AffectedCall.new(call, change, "qualified")
        end

        verdict = if affected.any? { |hit| hit.change.breaking? }
          :breaking
        elsif issues.any?
          :unknown
        elsif affected.any?
          :behavioral
        else
          :safe
        end
        summary = "#{verdict.to_s.upcase}: #{affected.size} affected call site(s), #{issues.size} uncertainty reason(s)."
        Report.new(verdict, summary, changes, affected, escapes, errors, issues)
      end
    end
  end
end
