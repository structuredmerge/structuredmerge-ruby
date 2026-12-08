# frozen_string_literal: true

require "kettle/jem/maintenance_changelog"

RSpec.describe Kettle::Jem::MaintenanceChangelog do
  it "delegates keyed maintenance updates to kettle-changelog" do
    Dir.mktmpdir("kettle-jem-maintenance-changelog") do |root|
      stub_env("K_CHANGELOG_PATH" => nil)
      File.write(File.join(root, "CHANGELOG.md"), <<~MARKDOWN)
        # Changelog

        ## [Unreleased]

        ### Changed

        ### Fixed
      MARKDOWN

      result = described_class.upsert_unreleased_entry(
        project_root: root,
        section: "Changed",
        key: "kettle-jem-deps-floor",
        entry: "Update dependency floors:\n  - kettle-family (>= 1.2.50 -> >= 1.2.51)"
      )

      expect(result).to include(status: "updated", key: "kettle-jem-deps-floor")
      expect(File.read(File.join(root, "CHANGELOG.md"))).to include(
        "- [kc] kettle-jem-deps-floor: Update dependency floors:\n  - kettle-family (>= 1.2.50 -> >= 1.2.51)"
      )
    end
  end

  it "writes to the explicit destination when the caller exports a changelog path" do
    Dir.mktmpdir("kettle-jem-maintenance-changelog-source") do |source_root|
      Dir.mktmpdir("kettle-jem-maintenance-changelog-destination") do |destination_root|
        source_path = File.join(source_root, "CHANGELOG.md")
        destination_path = File.join(destination_root, "CHANGELOG.md")
        source_content = "# Source changelog\n"
        destination_content = <<~MARKDOWN
          # Destination changelog

          ## [Unreleased]

          ### Changed

          ### Fixed
        MARKDOWN
        File.write(source_path, source_content)
        File.write(destination_path, destination_content)
        previous_path = ENV.fetch("K_CHANGELOG_PATH", nil)
        # rubocop:disable Env/Assign
        ENV["K_CHANGELOG_PATH"] = source_path
        described_class.upsert_unreleased_entry(
          project_root: destination_root,
          section: "Changed",
          key: "kettle-jem/template",
          entry: "updated 1 project file since the last release:\n  - documentation (1)"
        )
      ensure
        if previous_path.nil?
          ENV.delete("K_CHANGELOG_PATH")
        else
          ENV["K_CHANGELOG_PATH"] = previous_path
        end
        # rubocop:enable Env/Assign

        expect(File.read(source_path)).to eq(source_content)
        expect(File.read(destination_path)).to include(
          "- [kc] kettle-jem/template: updated 1 project file since the last release:\n  - documentation (1)"
        )
      end
    end
  end

  it "supports compound keys without extending kettle-changelog's keyed entry format" do
    Dir.mktmpdir("kettle-jem-maintenance-changelog-compound-key") do |root|
      stub_env("K_CHANGELOG_PATH" => nil)
      File.write(File.join(root, "CHANGELOG.md"), <<~MARKDOWN)
        # Changelog

        ## [Unreleased]

        ### Changed

        ### Fixed
      MARKDOWN

      result = described_class.upsert_unreleased_entry(
        project_root: root,
        section: "Changed",
        key: "kettle-jem/template",
        entry: "updated 1 project file since the last release:\n  - documentation (1)"
      )

      expect(result).to include(status: "updated", key: "kettle-jem/template")
      expect(File.read(File.join(root, "CHANGELOG.md"))).to include(
        "- [kc] kettle-jem/template: updated 1 project file since the last release:\n  - documentation (1)"
      )
    end
  end

  describe ".record_template_run" do
    def touch_project_files(root, *paths)
      paths.flatten.each do |relative_path|
        full_path = File.join(root, relative_path)
        FileUtils.mkdir_p(File.dirname(full_path))
        File.write(full_path, "") unless File.exist?(full_path)
      end
    end

    let(:report) do
      {
        mode: "template",
        changed_files: [
          ".structuredmerge/kettle-jem.lock",
          ".github/workflows/current.yml",
          "Gemfile",
          "README.md",
          "lib/example.rb"
        ]
      }
    end

    it "re-expresses repository-relative tracked paths of a monorepo member relative to the project" do
      Dir.mktmpdir("kettle-jem-maintenance-changelog-monorepo") do |repo|
        root = File.join(repo, "gems", "alpha")
        FileUtils.mkdir_p(root)
        system("git", "-C", repo, "init", "-q", exception: true)
        File.write(File.join(root, "CHANGELOG.md"), "# Changelog\n")
        touch_project_files(root, "Gemfile.lock", "README.md")
        allow(Kettle::Jem::TemplateLock).to receive_messages(
          maintenance_changelog_paths: ["gems/alpha/.structuredmerge/kettle-jem.lock", "gems/alpha/Gemfile.lock", "README.md"],
          update_maintenance_changelog_paths: false
        )
        allow(described_class).to receive(:upsert_unreleased_entry) do |entry:, **|
          entry.call([:existing])
          {status: "updated", entry: "rendered"}
        end

        result = described_class.record_template_run(project_root: root, report: {mode: "template", changed_files: ["README.md"]})

        expect(result.dig(:changelog, :tracked_paths)).to eq(%w[Gemfile.lock README.md])
      end
    end

    it "records one keyed aggregate entry for actual template changes" do
      Dir.mktmpdir("kettle-jem-maintenance-changelog-entry") do |root|
        options = nil
        File.write(File.join(root, "CHANGELOG.md"), "# Changelog\n")
        touch_project_files(root, report.fetch(:changed_files))
        allow(described_class).to receive(:upsert_unreleased_entry) do |**received_options|
          options = received_options
          {status: "updated", entry: "rendered entry"}
        end

        result = described_class.record_template_run(project_root: root, report: report)

        expect(result.fetch(:changelog)).to include(status: "updated")
        expect(result.fetch(:changed_files)).to include("CHANGELOG.md")
        expect(described_class).to have_received(:upsert_unreleased_entry).with(
          project_root: root,
          section: "Changed",
          key: "kettle-jem/template",
          entry: an_instance_of(Proc),
          legacy_prefixes: ["[kc] kettle-jem/prepare:"],
          merge_legacy: true
        )
        expect(options.fetch(:entry).call([])).to eq(<<~ENTRY.chomp)
          updated 4 project files since the last release:
            - code and tests (1)
            - dependencies (1)
            - documentation (1)
            - workflows (1)
        ENTRY
      end
    end

    it "does not invoke kettle-changelog when only bookkeeping changed" do
      allow(described_class).to receive(:upsert_unreleased_entry)

      result = described_class.record_template_run(
        project_root: "/workspace/example",
        report: {changed_files: ["CHANGELOG.md", ".structuredmerge/kettle-jem.lock"]}
      )

      expect(result.fetch(:changelog)).to include(status: "skipped", reason: "no_template_changes")
      expect(described_class).not_to have_received(:upsert_unreleased_entry)
    end

    it "does not record the first-run config bootstrap" do
      allow(described_class).to receive(:upsert_unreleased_entry)

      result = described_class.record_template_run(
        project_root: "/workspace/example",
        report: {setup_status: "bootstrap_config_written", changed_files: [".structuredmerge/kettle-jem.yml"]}
      )

      expect(result.fetch(:changelog)).to include(status: "skipped", reason: "bootstrap_only")
      expect(described_class).not_to have_received(:upsert_unreleased_entry)
    end

    it "skips changelog recording for partial destination projects without a changelog" do
      allow(described_class).to receive(:upsert_unreleased_entry)

      Dir.mktmpdir("kettle-jem-maintenance-changelog-missing") do |root|
        touch_project_files(root, report.fetch(:changed_files))
        result = described_class.record_template_run(
          project_root: root,
          report: report
        )

        expect(result.fetch(:changelog)).to include(status: "skipped", reason: "missing_changelog")
        expect(described_class).not_to have_received(:upsert_unreleased_entry)
      end
    end

    it "supports an explicit changelog opt-out" do
      allow(described_class).to receive(:upsert_unreleased_entry)

      result = described_class.record_template_run(
        project_root: "/workspace/example",
        report: report,
        run_options: {skip_changelog: true}
      )

      expect(result.fetch(:changelog)).to include(status: "skipped", reason: "disabled")
      expect(described_class).not_to have_received(:upsert_unreleased_entry)
    end

    it "tracks distinct files across repeated runs of one Unreleased entry" do
      Dir.mktmpdir("kettle-jem-maintenance-changelog-paths") do |root|
        File.write(File.join(root, "CHANGELOG.md"), "# Changelog\n")
        touch_project_files(root, "Gemfile", "README.md", "lib/example.rb")
        entries = []
        allow(described_class).to receive(:upsert_unreleased_entry) do |**options|
          body = options.fetch(:entry).call(entries.empty? ? [] : [{source: entries.last}])
          entries << body
          {status: "updated", entry: body}
        end

        described_class.record_template_run(
          project_root: root,
          report: {changed_files: ["Gemfile", "README.md"]}
        )
        result = described_class.record_template_run(
          project_root: root,
          report: {changed_files: ["Gemfile", "lib/example.rb"]}
        )

        expect(result.fetch(:changelog).fetch(:entry)).to include(
          "updated 3 project files since the last release:",
          "- code and tests (1)",
          "- dependencies (1)",
          "- documentation (1)"
        )
        lock = Kettle::Jem::TemplateLock.load(project_root: root)
        expect(lock.dig("template_state", "maintenance_changelog", "kettle-jem/template")).to eq(
          ["Gemfile", "README.md", "lib/example.rb"]
        )
      end
    end

    it "starts a fresh path set after the keyed Unreleased entry is removed" do
      Dir.mktmpdir("kettle-jem-maintenance-changelog-reset") do |root|
        File.write(File.join(root, "CHANGELOG.md"), "# Changelog\n")
        touch_project_files(root, "lib/example.rb")
        Kettle::Jem::TemplateLock.update_maintenance_changelog_paths(
          project_root: root,
          key: "kettle-jem/template",
          paths: ["Gemfile", "README.md"]
        )
        allow(described_class).to receive(:upsert_unreleased_entry) do |**options|
          {status: "updated", entry: options.fetch(:entry).call([])}
        end

        result = described_class.record_template_run(
          project_root: root,
          report: {changed_files: ["lib/example.rb"]}
        )

        expect(result.fetch(:changelog).fetch(:entry)).to include("updated 1 project file since the last release:")
        lock = Kettle::Jem::TemplateLock.load(project_root: root)
        expect(lock.dig("template_state", "maintenance_changelog", "kettle-jem/template")).to eq(["lib/example.rb"])
      end
    end

    it "records prepare runs under the unified kettle-jem/template key and folds legacy kettle-jem/prepare state" do
      Dir.mktmpdir("kettle-jem-maintenance-changelog-unify") do |root|
        stub_env("K_CHANGELOG_PATH" => nil)
        File.write(File.join(root, "CHANGELOG.md"), <<~MARKDOWN)
          # Changelog

          ## [Unreleased]

          ### Changed

          - [kc] kettle-jem/prepare: updated 2 project files since the last release:
            - dependencies (2)

          - [kc] kettle-jem/template: updated 2 project files since the last release:
            - dependencies (1)
            - documentation (1)

          ### Fixed
        MARKDOWN
        touch_project_files(root, "Appraisals", "Gemfile", "README.md", "lib/example.rb")
        Kettle::Jem::TemplateLock.update_maintenance_changelog_paths(
          project_root: root,
          key: "kettle-jem/prepare",
          paths: ["Gemfile", "Appraisals"]
        )
        Kettle::Jem::TemplateLock.update_maintenance_changelog_paths(
          project_root: root,
          key: "kettle-jem/template",
          paths: ["Gemfile", "README.md"]
        )

        result = described_class.record_template_run(
          project_root: root,
          report: {changed_files: ["Gemfile", "lib/example.rb"]},
          label: "Prepare project for kettle-jem templates"
        )

        expect(result.dig(:changelog, :key)).to eq("kettle-jem/template")
        expect(result.dig(:changelog, :tracked_paths)).to eq(["Appraisals", "Gemfile", "README.md", "lib/example.rb"])
        lock = Kettle::Jem::TemplateLock.load(project_root: root)
        expect(lock.dig("template_state", "maintenance_changelog")).to eq(
          "kettle-jem/template" => ["Appraisals", "Gemfile", "README.md", "lib/example.rb"]
        )
        changelog = File.read(File.join(root, "CHANGELOG.md"))
        expect(changelog).to include(
          "- [kc] kettle-jem/template: updated 4 project files since the last release:",
          "  - code and tests (1)",
          "  - dependencies (2)",
          "  - documentation (1)"
        )
        if described_class.key_upserter_supports_merge_legacy?
          expect(changelog).not_to include("[kc] kettle-jem/prepare:")
        end
      end
    end

    it "prunes nonexistent and deleted paths from tracked paths and changelog counts" do
      Dir.mktmpdir("kettle-jem-maintenance-changelog-prune-mutating") do |root|
        stub_env("K_CHANGELOG_PATH" => nil)
        File.write(File.join(root, "CHANGELOG.md"), <<~MARKDOWN)
          # Changelog

          ## [Unreleased]

          ### Changed

          - [kc] kettle-jem/template: updated 4 project files since the last release:
            - documentation (1)
            - workflows (3)

          ### Fixed
        MARKDOWN
        touch_project_files(root, "README.md", ".github/workflows/platforms.yml")
        Kettle::Jem::TemplateLock.update_maintenance_changelog_paths(
          project_root: root,
          key: "kettle-jem/template",
          paths: [
            ".github/workflows/jruby-9.2.yml",
            ".github/workflows/macos.yml",
            ".github/workflows/windows.yml",
            "README.md"
          ]
        )

        result = described_class.record_template_run(
          project_root: root,
          report: {
            changed_files: [
              ".github/workflows/platforms.yml",
              ".github/workflows/truffleruby-25.0.yml"
            ]
          }
        )

        expect(result.dig(:changelog, :tracked_paths)).to eq([".github/workflows/platforms.yml", "README.md"])
        lock = Kettle::Jem::TemplateLock.load(project_root: root)
        expect(lock.dig("template_state", "maintenance_changelog", "kettle-jem/template")).to eq(
          [".github/workflows/platforms.yml", "README.md"]
        )
        expect(File.read(File.join(root, "CHANGELOG.md"))).to include(
          "- [kc] kettle-jem/template: updated 2 project files since the last release:",
          "  - documentation (1)",
          "  - workflows (1)"
        )
      end
    end

    it "prunes stale nonexistent lockfile paths and refreshes the Unreleased entry on a converged rerun" do
      Dir.mktmpdir("kettle-jem-maintenance-changelog-prune-converged") do |root|
        stub_env("K_CHANGELOG_PATH" => nil)
        File.write(File.join(root, "CHANGELOG.md"), <<~MARKDOWN)
          # Changelog

          ## [Unreleased]

          ### Changed

          - [kc] kettle-jem/template: updated 3 project files since the last release:
            - documentation (1)
            - workflows (2)

          ### Fixed
        MARKDOWN
        touch_project_files(root, "README.md")
        Kettle::Jem::TemplateLock.update_maintenance_changelog_paths(
          project_root: root,
          key: "kettle-jem/template",
          paths: [".github/workflows/macos.yml", ".github/workflows/windows.yml", "README.md"]
        )

        first = described_class.record_template_run(project_root: root, report: {changed_files: []})

        expect(first.dig(:changelog, :status)).to eq("updated")
        expect(first.dig(:changelog, :tracked_paths)).to eq(["README.md"])
        expect(first.fetch(:changed_files)).to include("CHANGELOG.md", Kettle::Jem::KETTLE_LOCK_PATH)
        lock = Kettle::Jem::TemplateLock.load(project_root: root)
        expect(lock.dig("template_state", "maintenance_changelog", "kettle-jem/template")).to eq(["README.md"])
        expect(File.read(File.join(root, "CHANGELOG.md"))).to include(
          "- [kc] kettle-jem/template: updated 1 project file since the last release:",
          "  - documentation (1)"
        )

        second = described_class.record_template_run(project_root: root, report: {changed_files: []})
        expect(second.dig(:changelog, :status)).to eq("skipped")
        expect(second.dig(:changelog, :reason)).to eq("no_template_changes")
      end
    end

    it "prunes stale lockfile paths without creating an Unreleased entry after a release" do
      Dir.mktmpdir("kettle-jem-maintenance-changelog-prune-post-release") do |root|
        stub_env("K_CHANGELOG_PATH" => nil)
        original_changelog = <<~MARKDOWN
          # Changelog

          ## [Unreleased]

          ### Changed

          ### Fixed

          ## [1.0.0] - 2026-12-08

          ### Changed

          - [kc] kettle-jem/template: updated 2 project files since the last release:
            - documentation (1)
            - workflows (1)
        MARKDOWN
        File.write(File.join(root, "CHANGELOG.md"), original_changelog)
        touch_project_files(root, "README.md")
        Kettle::Jem::TemplateLock.update_maintenance_changelog_paths(
          project_root: root,
          key: "kettle-jem/template",
          paths: [".github/workflows/windows.yml", "README.md"]
        )

        result = described_class.record_template_run(project_root: root, report: {changed_files: []})

        expect(result.dig(:changelog, :status)).to eq("skipped")
        expect(result.dig(:changelog, :tracked_paths)).to eq(["README.md"])
        expect(File.read(File.join(root, "CHANGELOG.md"))).to eq(original_changelog)
        lock = Kettle::Jem::TemplateLock.load(project_root: root)
        expect(lock.dig("template_state", "maintenance_changelog", "kettle-jem/template")).to eq(["README.md"])
      end
    end

    it "does not write a zero-file changelog entry when all tracked paths were deleted" do
      Dir.mktmpdir("kettle-jem-maintenance-changelog-all-deleted") do |root|
        stub_env("K_CHANGELOG_PATH" => nil)
        original_changelog = <<~MARKDOWN
          # Changelog

          ## [Unreleased]

          ### Changed

          ### Fixed
        MARKDOWN
        File.write(File.join(root, "CHANGELOG.md"), original_changelog)
        Kettle::Jem::TemplateLock.update_maintenance_changelog_paths(
          project_root: root,
          key: "kettle-jem/template",
          paths: [".github/workflows/jruby-9.2.yml"]
        )

        result = described_class.record_template_run(
          project_root: root,
          report: {changed_files: [".github/workflows/jruby-9.2.yml"]}
        )

        expect(result.dig(:changelog, :status)).to eq("skipped")
        expect(result.dig(:changelog, :reason)).to eq("no_template_changes")
        expect(File.read(File.join(root, "CHANGELOG.md"))).to eq(original_changelog)
        lock = Kettle::Jem::TemplateLock.load(project_root: root)
        expect(lock.dig("template_state", "maintenance_changelog", "kettle-jem/template")).to be_empty
      end
    end
  end
end
