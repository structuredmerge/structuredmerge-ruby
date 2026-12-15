# frozen_string_literal: true

require "fileutils"
require "tmpdir"
require "yaml"

RSpec.describe Kettle::Jem do
  describe "growing config default lists" do
    def yaml_list(key, items)
      "#{key}:\n" + items.map { |item| "  - #{item}\n" }.join
    end

    def merge_list(current, template, base)
      merged = described_class.send(:merge_kettle_config_default_list, yaml_list("plugins", current), yaml_list("plugins", template), %w[plugins], nil, base)
      YAML.safe_load(merged)["plugins"]
    end

    describe "three-way list merge" do
      it "adds every missing template item when no base was recorded" do
        expect(merge_list(%w[autobolt], %w[autobolt bot1 bot2], nil)).to eq(%w[autobolt bot1 bot2])
      end

      it "adds only template items that are new since the recorded base" do
        expect(merge_list(%w[kettle-drift], %w[kettle-drift kettle-sponsors new-plugin], %w[kettle-drift kettle-sponsors]))
          .to eq(%w[kettle-drift new-plugin])
      end

      it "drops items the template retired and keeps project-only items" do
        expect(merge_list(%w[autobolt old-bot my-bot], %w[autobolt], %w[autobolt old-bot])).to eq(%w[autobolt my-bot])
      end

      it "merges lists of mappings by identity key without touching existing entries" do
        content = <<~YAML
          patterns:
            - path: "certs/**"
              strategy: merge

          files: {}
        YAML
        template = <<~YAML
          patterns:
            - path: "certs/**"
              strategy: raw_copy
            # Signature stubs are generated.
            - path: "sig/**/*.rbs"
              strategy: accept_template
        YAML

        merged = described_class.send(:merge_kettle_config_default_list, content, template, %w[patterns], "path", nil)

        expect(merged).to eq(<<~YAML)
          patterns:
            - path: "certs/**"
              strategy: merge
            # Signature stubs are generated.
            - path: "sig/**/*.rbs"
              strategy: accept_template

          files: {}
        YAML
      end

      it "re-indents copied template items to the destination's dash column" do
        merged = described_class.send(:merge_kettle_config_default_list, "plugins:\n- a\n", "plugins:\n    - a\n    - b\n", %w[plugins], nil, nil)

        expect(merged).to eq("plugins:\n- a\n- b\n")
      end
    end

    describe "config rewrite" do
      around do |example|
        Dir.mktmpdir("kettle-jem-default-lists") do |dir|
          @root = dir
          example.run
        end
      end

      let(:template) do
        <<~YAML
          machine_users:
            - autobolt
            - StepSecurity Bot
          patterns:
            - path: "sig/**/*.rbs"
              strategy: merge
          license_eye:
            dependency_licenses:
              - name: simplecov-rcov
                license: MIT
        YAML
      end

      it "edits only the stale lists and preserves every other line" do
        content = <<~YAML
          # Bots ignored by authorship checks (built-in defaults are always added at runtime).
          machine_users:
            - autobolt

          plugins:
            - kettle-drift
            - kettle-sponsors
          license_eye:
            dependency_licenses:
              - name: httpclient
                license: Ruby
          project_emoji: "🫖"
        YAML

        merged = described_class.send(:merge_kettle_config_default_lists, content, template, project_root: @root)

        expect(merged).to eq(<<~YAML)
          # Bots ignored by authorship checks (built-in defaults are always added at runtime).
          machine_users:
            - autobolt

          plugins:
            - kettle-drift
            - kettle-sponsors
          license_eye:
            dependency_licenses:
              - name: httpclient
                license: Ruby
              - name: simplecov-rcov
                license: MIT
          project_emoji: "🫖"
        YAML
      end

      it "keeps a project removal once the template default is recorded in the lock" do
        FileUtils.mkdir_p(File.join(@root, ".structuredmerge"))
        File.write(File.join(@root, ".structuredmerge", "kettle-jem.lock"), YAML.dump(
          "version" => 1,
          "template_state" => {"config_defaults" => {"license_eye.dependency_licenses" => [{"name" => "simplecov-rcov", "license" => "MIT"}]}}
        ))
        content = "license_eye:\n  dependency_licenses:\n    - name: httpclient\n      license: Ruby\n"

        merged = described_class.send(:merge_kettle_config_default_lists, content, template, project_root: @root)

        expect(merged).to eq(content)
      end

      it "leaves flow-style and missing lists alone" do
        content = "patterns: [{path: lib}]\nproject_emoji: \"🫖\"\n"

        expect(described_class.send(:merge_kettle_config_default_lists, content, template, project_root: @root)).to eq(content)
      end
    end

    describe "FUNDING.yml placeholder fill" do
      let(:facts) do
        {funding: {open_collective_org: "kettle-dev", platform_tokens: {kofi: "pboling", liberapay: "", buymeacoffee: nil}}}
      end

      it "fills empty placeholder values and keeps their comments" do
        content = <<~YAML
          open_collective: # Replace with a single Open Collective username
          ko_fi: # Replace with a single Ko-fi username
          liberapay: # Replace with a single Liberapay username
        YAML

        filled = described_class.send(:fill_empty_github_funding_values, content, facts)

        expect(filled).to eq(<<~YAML)
          open_collective: kettle-dev # Replace with a single Open Collective username
          ko_fi: pboling # Replace with a single Ko-fi username
          liberapay: # Replace with a single Liberapay username
        YAML
      end

      it "never overwrites a configured value" do
        content = "open_collective: appraisal-rb\nko_fi: someone # mine\n"

        expect(described_class.send(:fill_empty_github_funding_values, content, facts)).to eq(content)
      end

      it "leaves open_collective empty when the collective is disabled" do
        content = "open_collective: # Replace with a single Open Collective username\n"
        disabled = {funding: {open_collective_org: "kettle-dev", open_collective_disabled: true, platform_tokens: {}}}

        expect(described_class.send(:fill_empty_github_funding_values, content, disabled)).to eq(content)
      end
    end
  end
end
