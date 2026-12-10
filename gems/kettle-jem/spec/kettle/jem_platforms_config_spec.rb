# frozen_string_literal: true

# Covers the slice-1038 platform-support feature in kettle-jem:
#
# - platforms: config key accessors (os_platforms_config, enabled_os_platforms)
# - ci_os_platforms_facts: configured → detected → default, so a missing key
#   cannot silently drop existing Windows CI on the first templating run
# - detected_os_platforms: Windows evidence from destination workflows
# - migrate_platforms_config: key injection with documentation, adjacent to
#   engines:, value computed from repo evidence
# - github_actions_current_os_matrix_entries / _os_test_steps: current.yml
#   generation from facts (Windows guards and step only when declared)
#
# The evidence data itself (Kettle::Rb::PlatformSupport) is covered in kettle-rb.

require "tmpdir"
require "fileutils"
require "yaml"

RSpec.describe Kettle::Jem do
  let(:current_yml_template) do
    File.read(
      File.expand_path("../../lib/kettle/jem/templates/.github/workflows/current.yml.example", __dir__)
    )
  end

  let(:platforms_yml_template) do
    File.read(
      File.expand_path("../../lib/kettle/jem/templates/.github/workflows/platforms.yml.example", __dir__)
    )
  end

  def ci_facts(platforms, exec_cmd: "bundle exec kettle-test")
    {ci: {exec_cmd: exec_cmd, platforms: platforms}}
  end

  describe "platforms config accessors" do
    it "normalizes values and falls back to the default when absent or empty" do
      expect(described_class.send(:os_platforms_config, {"platforms" => [" Linux ", "WINDOWS", "linux", ""]})).to eq(%w[linux windows])
      expect(described_class.send(:os_platforms_config, {"platforms" => "linux"})).to be_nil
      expect(described_class.send(:os_platforms_config, {})).to be_nil

      expect(described_class.send(:enabled_os_platforms, {"platforms" => ["windows"]})).to eq(["windows"])
      expect(described_class.send(:enabled_os_platforms, {"platforms" => []})).to eq(%w[linux macos])
      expect(described_class.send(:enabled_os_platforms, {})).to eq(%w[linux macos])
    end

    it "defaults exclude windows, which is opt-in only" do
      expect(described_class::DEFAULT_PLATFORMS).to eq(%w[linux macos])
    end
  end

  describe "detected_os_platforms" do
    it "returns [] with no workflow directory, the default without Windows evidence, and adds windows with it" do
      Dir.mktmpdir do |root|
        expect(described_class.send(:detected_os_platforms, root)).to be_empty

        FileUtils.mkdir_p(File.join(root, ".github", "workflows"))
        File.write(File.join(root, ".github", "workflows", "ci.yml"), "runs-on: ubuntu-latest\n")
        expect(described_class.send(:detected_os_platforms, root)).to eq(%w[linux macos])

        File.write(File.join(root, ".github", "workflows", "current.yml"), "matrix:\n  include:\n    - os: windows-latest\n")
        expect(described_class.send(:detected_os_platforms, root)).to eq(%w[linux macos windows])
      end
    end

    it "recognizes versioned and ARM Windows runner labels, not just windows-latest" do
      Dir.mktmpdir do |root|
        FileUtils.mkdir_p(File.join(root, ".github", "workflows"))
        File.write(File.join(root, ".github", "workflows", "win.yml"), "runs-on: windows-2022\n")
        expect(described_class.send(:detected_os_platforms, root)).to include("windows")

        File.write(File.join(root, ".github", "workflows", "win.yml"), "runs-on: windows-11-arm\n")
        expect(described_class.send(:detected_os_platforms, root)).to include("windows")
      end
    end
  end

  describe "ci_os_platforms_facts" do
    it "is configured → detected → default" do
      Dir.mktmpdir do |root|
        FileUtils.mkdir_p(File.join(root, ".github", "workflows"))
        File.write(File.join(root, ".github", "workflows", "current.yml"), "os: windows-latest\n")

        expect(described_class.send(:ci_os_platforms_facts, {"platforms" => ["linux"]}, root)).to eq(["linux"])
        expect(described_class.send(:ci_os_platforms_facts, {}, root)).to eq(%w[linux macos windows])

        Dir.mktmpdir do |empty|
          expect(described_class.send(:ci_os_platforms_facts, {}, empty)).to eq(%w[linux macos])
        end
      end
    end
  end

  describe "migrate_platforms_config" do
    it "injects the detected value with documentation adjacent to engines:" do
      Dir.mktmpdir do |root|
        FileUtils.mkdir_p(File.join(root, ".github", "workflows"))
        File.write(File.join(root, ".github", "workflows", "current.yml"), "    - os: windows-latest\n")
        content = "engines:\n  - ruby\n  - jruby\n\nruby:\n  test_minimum: \"2.4\"\n"

        migrated = described_class.send(:migrate_platforms_config, content, root)
        parsed = YAML.safe_load(migrated)

        expect(parsed["platforms"]).to eq(%w[linux macos windows])
        expect(parsed["engines"]).to eq(%w[ruby jruby])
        expect(migrated.index("platforms:")).to be > migrated.index("engines:")
        expect(migrated.index("platforms:")).to be < migrated.index("ruby:")
        expect(migrated).to include("# Supported values: linux, macos, windows")
      end
    end

    it "defaults the injected value when there is no workflow evidence" do
      Dir.mktmpdir do |root|
        migrated = described_class.send(:migrate_platforms_config, "engines:\n  - ruby\n", root)

        expect(YAML.safe_load(migrated)["platforms"]).to eq(%w[linux macos])
      end
    end

    it "leaves a present key untouched, including a flow-style sequence" do
      Dir.mktmpdir do |root|
        content = "platforms: [windows]\nengines:\n  - ruby\n"

        expect(described_class.send(:migrate_platforms_config, content, root)).to eq(content)
      end
    end

    it "appends at end of file when there is no engines: anchor" do
      Dir.mktmpdir do |root|
        migrated = described_class.send(:migrate_platforms_config, "ruby:\n  test_minimum: \"2.4\"\n", root)

        expect(YAML.safe_load(migrated)["platforms"]).to eq(%w[linux macos])
        expect(migrated).to include("platforms:")
      end
    end

    it "does not anchor on a nested engines: key" do
      Dir.mktmpdir do |root|
        content = "files:\n  nested:\n    engines:\n      - ruby\n"
        migrated = described_class.send(:migrate_platforms_config, content, root)

        expect(migrated.index("platforms:")).to be > migrated.index("      - ruby")
      end
    end
  end

  describe "github_actions_current_os_matrix_entries and github_actions_platforms_os_matrix_entries" do
    it "keeps current.yml Linux-only and routes macOS/Windows to platforms.yml when linux is declared" do
      facts = ci_facts(%w[linux macos windows])
      current_entries = described_class.send(:github_actions_current_os_matrix_entries, facts)
      platform_entries = described_class.send(:github_actions_platforms_os_matrix_entries, facts)

      expect(current_entries.scan('- ruby: "ruby"').length).to eq(1)
      expect(current_entries).to include("os: ubuntu-latest")
      expect(current_entries).not_to include("os: macos-latest", "os: windows-latest")
      expect(current_entries).to include('exec_cmd: "bundle exec kettle-test"')

      expect(platform_entries.scan('- ruby: "ruby"').length).to eq(2)
      expect(platform_entries).to include("os: macos-latest", "os: windows-latest")
      expect(platform_entries).not_to include("os: ubuntu-latest")
    end

    it "falls back to the default platforms when facts are absent (linux in current.yml, macos in platforms.yml)" do
      current_entries = described_class.send(:github_actions_current_os_matrix_entries, {ci: {}})
      platform_entries = described_class.send(:github_actions_platforms_os_matrix_entries, {ci: {}})

      expect(current_entries).to include("os: ubuntu-latest")
      expect(current_entries).not_to include("os: macos-latest", "os: windows-latest")
      expect(platform_entries).to include("os: macos-latest")
      expect(platform_entries).not_to include("os: ubuntu-latest", "os: windows-latest")
    end

    it "keeps non-Linux platforms in current.yml when linux is not declared" do
      facts = ci_facts(%w[macos windows])
      expect(described_class.send(:github_actions_current_os_matrix_entries, facts)).to include("os: macos-latest", "os: windows-latest")
      expect(described_class.send(:github_actions_platforms_os_matrix_entries, facts)).to eq("")
    end

    it "raises on an unknown OS family rather than silently dropping a lane" do
      expect {
        described_class.send(:github_actions_current_os_matrix_entries, ci_facts(%w[linux windos]))
      }.to raise_error(Kettle::Jem::Error, /windos/)
    end
  end

  describe "skip_packaged_workflow_template? for platforms.yml" do
    it "skips platforms.yml when only linux is configured" do
      expect(described_class.send(:skip_packaged_workflow_template?, ".github/workflows/platforms.yml", {"platforms" => ["linux"]})).to be(true)
    end

    it "includes platforms.yml by default (linux + macos) and when windows is added" do
      expect(described_class.send(:skip_packaged_workflow_template?, ".github/workflows/platforms.yml", {})).to be(false)
      expect(described_class.send(:skip_packaged_workflow_template?, ".github/workflows/platforms.yml", {"platforms" => %w[linux macos windows]})).to be(false)
    end

    it "skips platforms.yml when linux is absent (all lanes stay in current.yml)" do
      expect(described_class.send(:skip_packaged_workflow_template?, ".github/workflows/platforms.yml", {"platforms" => ["windows"]})).to be(true)
    end
  end

  describe "github_actions_current_os_test_steps and github_actions_platforms_os_test_steps" do
    it "emits a single unguarded step for current.yml and soft-fail step for macos-only platforms.yml when windows is not declared" do
      current_steps = described_class.send(:github_actions_current_os_test_steps, ci_facts(%w[linux macos]))
      platform_steps = described_class.send(:github_actions_platforms_os_test_steps, ci_facts(%w[linux macos]))

      expect(current_steps).not_to include("windows-latest", "if:", "Jitujoshi71/soft-fail")
      expect(current_steps).to include("run: bundle exec appraisal ${{ matrix.appraisal }} ${{ matrix.exec_cmd }}")

      expect(platform_steps).not_to include("windows-latest", "if:")
      expect(platform_steps).to include(
        "uses: Jitujoshi71/soft-fail@",
        "run: bundle exec appraisal ${{ matrix.appraisal }} ${{ matrix.exec_cmd }}",
        "check-name: Specs ${{ matrix.os }} ${{ matrix.ruby }}@${{ matrix.appraisal }} (soft-fail)"
      )
    end

    it "emits the Windows guard and soft-fail step in platforms.yml (not current.yml) when linux and windows are both declared" do
      facts = ci_facts(%w[linux macos windows])
      current_steps = described_class.send(:github_actions_current_os_test_steps, facts)
      platform_steps = described_class.send(:github_actions_platforms_os_test_steps, facts)

      expect(current_steps).not_to include("windows-latest")
      expect(platform_steps).to include("if: matrix.os != 'windows-latest'")
      expect(platform_steps).to include("if: matrix.os == 'windows-latest'")
      expect(platform_steps).to include("uses: Jitujoshi71/soft-fail@")
      expect(platform_steps).to include("run: ruby -rbundler/setup bin/kettle-test")
      expect(platform_steps).to include("BUNDLE_GEMFILE: ${{ github.workspace }}/gemfiles/current.gemfile")
    end

    it "derives the Windows step's binstub from the destination's own exec_cmd" do
      steps = described_class.send(:github_actions_current_os_test_steps, ci_facts(%w[windows], exec_cmd: "rspec"))
      expect(steps).to include("run: ruby -rbundler/setup bin/rspec")

      steps = described_class.send(:github_actions_current_os_test_steps, ci_facts(%w[windows], exec_cmd: "ruby bin/turbo_tests2"))
      expect(steps).to include("run: ruby -rbundler/setup bin/turbo_tests2")
    end

    it "defaults the binstub to the curated kettle-test binstub when exec_cmd is empty" do
      steps = described_class.send(:github_actions_current_os_test_steps, ci_facts(%w[windows], exec_cmd: ""))

      expect(steps).to include("run: ruby -rbundler/setup bin/kettle-test")
    end
  end

  describe "github_actions_macos_hardening_step and github_actions_platforms_macos_hardening_step" do
    let(:script) { File.read(File.expand_path("../../lib/kettle/jem/ci/harden_macos_ca_bundle.sh", __dir__)).rstrip }

    def current_step_for(platforms)
      described_class.send(:github_actions_macos_hardening_step, ci_facts(platforms))
    end

    def platforms_step_for(platforms)
      described_class.send(:github_actions_platforms_macos_hardening_step, ci_facts(platforms))
    end

    it "is empty in current.yml when linux is declared (macOS runs in platforms.yml)" do
      expect(current_step_for(%w[linux])).to eq("")
      expect(current_step_for(%w[linux macos])).to eq("")
      expect(current_step_for(%w[linux windows])).to eq("")
    end

    it "is empty in platforms.yml when macos is not declared" do
      expect(platforms_step_for(%w[linux])).to eq("")
      expect(platforms_step_for(%w[linux windows])).to eq("")
    end

    it "emits a macOS-only inline step in platforms.yml when macos is declared, including by default" do
      step = platforms_step_for(%w[linux macos])

      expect(step).to start_with("      - name: Remove eMudhra roots from the macOS CA bundle\n")
      expect(step).to include("        if: runner.os == 'macOS'\n")
      expect(step).to end_with("\n\n")
      expect(described_class.send(:github_actions_platforms_macos_hardening_step, {ci: {}})).to eq(step)
    end

    it "inlines the packaged script verbatim and parses as a workflow step" do
      steps = YAML.safe_load(platforms_step_for(%w[linux macos windows]))

      expect(steps.length).to eq(1)
      expect(steps.first).to include("if" => "runner.os == 'macOS'", "shell" => "bash")
      expect(steps.first.fetch("run").rstrip).to eq(script)
      expect(steps.first).not_to have_key("uses")
    end

    it "is wired in before checkout in both current.yml and platforms.yml templates" do
      expect(current_yml_template).to match(/steps:\n\{KJ\|CI:MACOS_HARDENING_STEP\}      - name: Checkout\n/)
      expect(platforms_yml_template).to match(/steps:\n\{KJ\|CI:PLATFORMS_MACOS_HARDENING_STEP\}      - name: Checkout\n/)
    end

    it "produces a platforms.yml whose first step hardens macOS before checkout" do
      rendered = platforms_yml_template.sub("{KJ|CI:PLATFORMS_MACOS_HARDENING_STEP}", platforms_step_for(%w[linux macos]))
      rendered = rendered.sub("{KJ|CI:PLATFORMS_OS_MATRIX_ENTRIES}", "")
      names = rendered.scan(/^      - name: (.+)$/).flatten

      expect(names.first(2)).to eq(["Remove eMudhra roots from the macOS CA bundle", "Checkout"])
    end

    it "leaves current.yml without a macOS hardening step when linux is declared" do
      rendered = current_yml_template.sub("{KJ|CI:MACOS_HARDENING_STEP}", current_step_for(%w[linux macos]))

      expect(rendered).to include("    steps:\n      - name: Checkout\n")
    end

    # template_tokens rejects any empty-valued token not listed in
    # EMPTY_TEMPLATE_TOKENS. Both hardening steps are empty whenever their
    # workflow's platform set excludes macOS (e.g. MRI-only current.yml), so
    # without the allowlist entries the unresolved-token guard aborts
    # templating on the surviving literal token.
    it "allowlists both hardening step tokens so their empty values survive the empty-token rejection" do
      expect(described_class::EMPTY_TEMPLATE_TOKENS).to include(
        "KJ|CI:MACOS_HARDENING_STEP",
        "KJ|CI:PLATFORMS_MACOS_HARDENING_STEP"
      )
    end
  end

  describe "readme_current_mri_platforms" do
    def summary_facts(platforms:)
      {ci: {platforms: platforms}}
    end

    it "summarizes the current-runtime OS matrix without engine/version claims" do
      platforms = described_class.send(:readme_current_mri_platforms, summary_facts(platforms: %w[linux macos]))

      expect(platforms).to eq("Linux and macOS")
      expect(platforms).not_to include("JRuby", "TruffleRuby", "all CI lanes", "Parallel support", "Unsupported", "MRI 2.4")
    end

    it "falls back to configured defaults when facts are absent" do
      platforms = described_class.send(:readme_current_mri_platforms, {})

      expect(platforms).to eq("Linux and macOS")
    end
  end

  describe "packaged current.yml and platforms.yml templates" do
    it "resolves current.yml tokens to Linux-only valid YAML and platforms.yml tokens to macOS+Windows valid YAML" do
      facts = ci_facts(%w[linux macos windows])
      resolved_current = described_class.send(
        :resolve_template_tokens,
        current_yml_template,
        {
          "KJ|CI:EXEC_CMD" => "bundle exec kettle-test",
          "KJ|CI:OS_MATRIX_ENTRIES" => described_class.send(:github_actions_current_os_matrix_entries, facts),
          "KJ|CI:OS_TEST_STEPS" => described_class.send(:github_actions_current_os_test_steps, facts),
          "KJ|CI:MACOS_HARDENING_STEP" => described_class.send(:github_actions_macos_hardening_step, facts)
        }
      )
      resolved_platforms = described_class.send(
        :resolve_template_tokens,
        platforms_yml_template,
        {
          "KJ|CI:EXEC_CMD" => "bundle exec kettle-test",
          "KJ|CI:PLATFORMS_OS_MATRIX_ENTRIES" => described_class.send(:github_actions_platforms_os_matrix_entries, facts),
          "KJ|CI:PLATFORMS_OS_TEST_STEPS" => described_class.send(:github_actions_platforms_os_test_steps, facts),
          "KJ|CI:PLATFORMS_MACOS_HARDENING_STEP" => described_class.send(:github_actions_platforms_macos_hardening_step, facts)
        }
      )

      expect(resolved_current).not_to include("{KJ|")
      current_workflow = YAML.safe_load(resolved_current.gsub(/\{\{.*?}}/, "x"), aliases: true)
      expect(current_workflow.dig("jobs", "test", "strategy", "matrix", "include").length).to eq(1)
      expect(current_workflow.dig("jobs", "test", "steps").first["name"]).to eq("Checkout")

      expect(resolved_platforms).not_to include("{KJ|")
      platforms_workflow = YAML.safe_load(resolved_platforms.gsub(/\{\{.*?}}/, "x"), aliases: true)
      expect(platforms_workflow.dig("permissions", "checks")).to eq("write")
      expect(platforms_workflow.dig("jobs", "test", "strategy", "fail-fast")).to be(false)
      expect(platforms_workflow.dig("jobs", "test", "strategy", "matrix", "include").length).to eq(2)
      steps = platforms_workflow.dig("jobs", "test", "steps")
      expect(steps.first(2).map { |step| step["name"] }).to eq(["Remove eMudhra roots from the macOS CA bundle", "Checkout"])
      expect(steps.first["if"]).to eq("runner.os == 'macOS'")
      expect(steps.last(2).map { |step| step["uses"] }).to all(start_with("Jitujoshi71/soft-fail@"))
      expect(platforms_workflow.dig("jobs", "test", "if")).to include(
        "startsWith(github.head_ref, 'platforms/')",
        "startsWith(github.head_ref, 'macos/')",
        "startsWith(github.head_ref, 'windows/')",
        "startsWith(github.head_ref, 'feature/release')",
        "startsWith(github.event.pull_request.title, 'Release ')"
      )
    end
  end
end
