# frozen_string_literal: true

require "json"
require "open3"
require "rbconfig"
require "rubygems"

module Kettle
  module Jem
    module MaintenanceChangelog
      TEMPLATE_CHANGELOG_INTERNAL_PATHS = %w[
        CHANGELOG.md
        .structuredmerge/kettle-jem.lock
        .kettle-jem.lock
      ].freeze
      TEMPLATE_CHANGE_CATEGORIES = {
        workflows: ->(path) { path.start_with?(".github/workflows/") },
        dependencies: ->(path) {
          path == "Gemfile" || path == "Appraisals" || path.end_with?(".gemspec", ".gemfile", ".gemfile.lock") ||
            path.start_with?("gemfiles/")
        },
        documentation: ->(path) { %w[README.md CONTRIBUTING.md SECURITY.md].include?(path) || path.start_with?("docs/") },
        configuration: ->(path) { path.start_with?(".structuredmerge/") || %w[.gitattributes .gitignore mise.toml].include?(path) },
        code_and_tests: ->(path) { path.start_with?("lib/", "spec/", "test/", "bin/") || path == "Rakefile" }
      }.freeze
      TEMPLATE_CHANGELOG_KEY = "kettle-jem/template"
      LEGACY_TEMPLATE_CHANGELOG_KEYS = %w[kettle-jem/prepare].freeze
      TEMPLATE_CHANGELOG_KEYS = {
        "Apply kettle-jem templates" => TEMPLATE_CHANGELOG_KEY,
        "Prepare project for kettle-jem templates" => TEMPLATE_CHANGELOG_KEY
      }.freeze
      BUNDLER_ENVIRONMENT = %w[
        BUNDLE_BIN_PATH
        BUNDLE_FROZEN
        BUNDLE_GEMFILE
        BUNDLE_LOCKFILE
        BUNDLER_SETUP
        BUNDLER_VERSION
        RUBYLIB
        RUBYOPT
      ].freeze
      CHANGELOG_PATH_MUTEX = Mutex.new

      module_function

      def add_unreleased_entry(project_root:, section:, entry:)
        command = [
          RbConfig.ruby,
          "-rrubygems",
          "-e",
          'exec Gem.ruby, Gem.bin_path("kettle-changelog", "kettle-changelog"), *ARGV',
          "--",
          "--add-unreleased-entry",
          "--json",
          "--section",
          section.to_s,
          "--entry",
          entry.to_s
        ]
        environment = BUNDLER_ENVIRONMENT.to_h { |key| [key, nil] }
        stdout, stderr, status = Open3.capture3(environment, *command, chdir: project_root)
        unless status.success?
          detail = [stdout, stderr].reject(&:empty?).join("\n")
          raise "kettle-changelog failed (exit #{status.exitstatus}): #{detail}"
        end

        result = JSON.parse(stdout)
        {
          status: result.fetch("changed") ? "updated" : "unchanged",
          section: result.fetch("section"),
          entry: result.fetch("entry")
        }
      rescue JSON::ParserError => error
        raise "kettle-changelog returned invalid JSON: #{error.message}"
      rescue Gem::Exception => error
        raise "kettle-changelog executable is not installed: #{error.message}"
      end

      def upsert_unreleased_entry(project_root:, section:, key:, entry:, legacy_prefixes: [], merge_legacy: false)
        result = with_project_changelog_path(project_root) do
          options = {
            root: project_root,
            section: section,
            key: key,
            entry: entry,
            legacy_prefixes: legacy_prefixes
          }
          if merge_legacy
            if key_upserter_supports_merge_legacy?
              options[:merge_legacy] = true
            else
              options[:legacy_prefixes] = []
            end
          end
          Kettle::Changelog::KeyedEntryUpserter.new(**options).run
        end
        result.merge(status: result.fetch(:changed) ? "updated" : "unchanged")
      end

      def key_upserter_supports_merge_legacy?
        Kettle::Changelog::KeyedEntryUpserter.instance_method(:initialize).parameters.any? { |_kind, name| name == :merge_legacy }
      end

      def record_template_run(project_root:, report:, run_options: {}, label: "Apply kettle-jem templates")
        report = report.to_h
        if template_changelog_disabled?(run_options) || bootstrap_only_report?(report)
          reason = template_changelog_disabled?(run_options) ? "disabled" : "bootstrap_only"
          return report.merge(changelog: {status: "skipped", reason: reason})
        end

        key = TEMPLATE_CHANGELOG_KEYS.fetch(label, TEMPLATE_CHANGELOG_KEY)
        legacy_keys = (key == TEMPLATE_CHANGELOG_KEY) ? LEGACY_TEMPLATE_CHANGELOG_KEYS : []
        legacy_prefixes = legacy_keys.map { |legacy_key| "[kc] #{legacy_key}:" }
        changed_files = existing_project_paths(project_root, template_changed_files(report.fetch(:changed_files, [])))
        if changed_files.empty?
          return prune_stale_maintenance_changelog(
            project_root: project_root,
            report: report,
            key: key,
            legacy_keys: legacy_keys,
            legacy_prefixes: legacy_prefixes
          )
        end

        unless File.file?(File.join(project_root, "CHANGELOG.md"))
          return report.merge(changelog: {status: "skipped", reason: "missing_changelog"})
        end

        tracked_paths = nil
        entry = lambda do |matches|
          existing_paths = matches.empty? ? [] : stored_existing_paths(project_root: project_root, keys: [key] + legacy_keys)
          tracked_paths = (existing_paths + changed_files).uniq.sort
          template_run_entry(tracked_paths)
        end
        apply_maintenance_changelog_update(
          project_root: project_root,
          report: report,
          key: key,
          legacy_keys: legacy_keys,
          legacy_prefixes: legacy_prefixes,
          changed_files: changed_files,
          entry: entry,
          tracked_paths_reader: -> { tracked_paths || changed_files }
        )
      end

      def existing_project_paths(project_root, paths)
        Array(paths).select { |path| File.exist?(File.join(project_root.to_s, path.to_s)) }
      end

      def stored_existing_paths(project_root:, keys:)
        raw_paths = Array(keys).flat_map do |tracked_key|
          TemplateLock.maintenance_changelog_paths(project_root: project_root, key: tracked_key).to_a
        end
        existing_project_paths(project_root, template_changed_files(project_relative_paths(project_root, raw_paths)))
      end

      def prune_stale_maintenance_changelog(project_root:, report:, key:, legacy_keys:, legacy_prefixes:)
        skipped = report.merge(changelog: {status: "skipped", reason: "no_template_changes", changed_files: []})
        return skipped unless File.directory?(project_root.to_s)

        stored_by_key = ([key] + legacy_keys).each_with_object({}) do |tracked_key, stored|
          paths = TemplateLock.maintenance_changelog_paths(project_root: project_root, key: tracked_key)
          stored[tracked_key] = paths if paths
        end
        return skipped if stored_by_key.empty?

        pruned_paths = existing_project_paths(
          project_root,
          template_changed_files(project_relative_paths(project_root, stored_by_key.values.flatten))
        )
        has_legacy = legacy_keys.any? { |legacy_key| stored_by_key.key?(legacy_key) }
        return skipped if !has_legacy && stored_by_key[key] == pruned_paths

        if pruned_paths.any? && unreleased_keyed_entry_present?(project_root: project_root, key: key, legacy_prefixes: legacy_prefixes)
          return apply_maintenance_changelog_update(
            project_root: project_root,
            report: report,
            key: key,
            legacy_keys: legacy_keys,
            legacy_prefixes: legacy_prefixes,
            changed_files: [],
            entry: ->(_matches) { template_run_entry(pruned_paths) },
            tracked_paths_reader: -> { pruned_paths }
          )
        end

        state_changed = TemplateLock.update_maintenance_changelog_paths(
          project_root: project_root,
          key: key,
          paths: pruned_paths,
          remove_keys: legacy_keys
        )
        updated_changed_files = Array(report.fetch(:changed_files, [])).uniq.sort
        updated_changed_files << KETTLE_LOCK_PATH if state_changed && !updated_changed_files.include?(KETTLE_LOCK_PATH)
        report.merge(
          changelog: {status: "skipped", reason: "no_template_changes", changed_files: [], tracked_paths: pruned_paths},
          changed_files: updated_changed_files
        )
      end

      def apply_maintenance_changelog_update(project_root:, report:, key:, legacy_keys:, legacy_prefixes:, changed_files:, entry:, tracked_paths_reader:)
        upsert_options = {project_root: project_root, section: "Changed", key: key, entry: entry}
        unless legacy_prefixes.empty?
          upsert_options[:legacy_prefixes] = legacy_prefixes
          upsert_options[:merge_legacy] = true
        end
        result = upsert_unreleased_entry(**upsert_options)
        tracked_paths = tracked_paths_reader.call
        state_changed = TemplateLock.update_maintenance_changelog_paths(
          project_root: project_root,
          key: key,
          paths: tracked_paths,
          remove_keys: legacy_keys
        )
        changelog = result.merge(changed_files: changed_files, tracked_paths: tracked_paths, entry: result.fetch(:entry))
        changed_files_with_changelog = if result.fetch(:status) == "updated"
          (Array(report.fetch(:changed_files, [])) + ["CHANGELOG.md"]).uniq.sort
        else
          Array(report.fetch(:changed_files, [])).uniq.sort
        end
        changed_files_with_changelog << KETTLE_LOCK_PATH if state_changed && !changed_files_with_changelog.include?(KETTLE_LOCK_PATH)
        report.merge(changelog: changelog, changed_files: changed_files_with_changelog)
      end

      def unreleased_keyed_entry_present?(project_root:, key:, legacy_prefixes: [])
        changelog_path = File.join(project_root.to_s, "CHANGELOG.md")
        return false unless File.file?(changelog_path)

        in_unreleased = false
        key_pattern = /\A[-*]\s+\[kc\]\s+#{Regexp.escape(key.to_s)}(?:\s|:)/
        File.foreach(changelog_path) do |line|
          stripped = line.strip
          if stripped == "## [Unreleased]"
            in_unreleased = true
            next
          end
          break if in_unreleased && stripped.start_with?("## ")
          next unless in_unreleased

          return true if stripped.match?(key_pattern)

          item_text = stripped.sub(/\A[-*]\s+/, "")
          return true if Array(legacy_prefixes).any? { |prefix| item_text.start_with?(prefix.to_s) }
        end
        false
      end

      # Older runs recorded repository-relative paths for monorepo members
      # (`gems/<member>/Gemfile.lock`); re-express them relative to the project
      # so they dedupe and the internal-path filter applies.
      def project_relative_paths(project_root, paths)
        stdout, _stderr, status = Open3.capture3("git", "-C", project_root.to_s, "rev-parse", "--show-prefix")
        prefix = status.success? ? stdout.strip : ""
        return paths if prefix.empty?

        paths.map { |path| path.delete_prefix(prefix) }
      end

      def template_changed_files(changed_files)
        Array(changed_files).map(&:to_s).uniq.sort.reject do |path|
          TEMPLATE_CHANGELOG_INTERNAL_PATHS.include?(path)
        end
      end

      def template_run_entry(changed_files)
        counts = {}
        changed_files.group_by { |path| template_change_category(path) }.each do |category, paths|
          counts[category] = counts.fetch(category, 0) + paths.length
        end
        total = counts.values.sum
        details = counts.sort_by { |category, _count| category.to_s }.map do |category, count|
          "  - #{category.to_s.tr("_", " ")} (#{count})"
        end
        ["updated #{total} project file#{"s" unless total == 1} since the last release:", *details].join("\n")
      end

      def template_change_category(path)
        TEMPLATE_CHANGE_CATEGORIES.each do |category, matcher|
          return category if matcher.call(path)
        end
        :other
      end

      def template_changelog_disabled?(run_options)
        options = run_options.to_h
        DecisionPolicy.value_to_boolean(options[:skip_changelog] || options["skip_changelog"])
      end

      def bootstrap_only_report?(report)
        report.fetch(:setup_status, "").to_s.start_with?("bootstrap_")
      end

      def with_project_changelog_path(project_root)
        CHANGELOG_PATH_MUTEX.synchronize do
          previous_path = ENV.fetch("K_CHANGELOG_PATH", nil)
          # The destination root is explicit here; inherited mise settings belong to
          # the caller and must not redirect a template maintenance entry.
          # rubocop:disable Env/Assign
          ENV["K_CHANGELOG_PATH"] = File.join(project_root, "CHANGELOG.md")
          yield
        ensure
          if previous_path.nil?
            ENV.delete("K_CHANGELOG_PATH")
          else
            ENV["K_CHANGELOG_PATH"] = previous_path
          end
          # rubocop:enable Env/Assign
        end
      end
    end
  end
end
