# frozen_string_literal: true

RSpec.describe Kettle::Jem, "appraisal helpers and template tokens" do
  include_context "with isolated kettle-jem environment"
  include_context "with kettle-jem fixture contracts"

  it "resolves RubyGems version metadata through a cacheable Kettle/Jem resolver" do
    response = Struct.new(:code, :body)
    calls = []
    http_get = lambda do |uri|
      calls << uri.to_s
      case uri.to_s
      when "https://example.test/api/v1/versions/active+record.json"
        response.new("200", JSON.dump([
          {"number" => "7.1.0.beta1", "ruby_version" => ">= 3.0", "prerelease" => true, "created_at" => "2024-01-01"},
          {"number" => "6.1.7", "ruby_version" => ">= 2.5", "prerelease" => false, "created_at" => "2023-01-01"},
          {"number" => "7.1.3", "ruby_version" => ">= 2.7", "prerelease" => false, "created_at" => "2024-02-01"}
        ]))
      when "https://example.test/api/v2/rubygems/active+record/versions/7.1.3.json"
        response.new("200", JSON.dump({
          "number" => "7.1.3",
          "ruby_version" => ">= 2.7",
          "dependencies" => {
            "runtime" => [
              {"name" => "sqlite3", "requirements" => "~> 1.6"}
            ]
          }
        }))
      else
        response.new("404", "{}")
      end
    end

    resolver = described_class::RubyGemsResolver.new(
      http_get: http_get,
      v1_api_base: "https://example.test/api/v1",
      v2_api_base: "https://example.test/api/v2/rubygems"
    )

    expect(resolver.versions("active record", requirements: ">= 7.0")).to eq(
      [
        {number: "7.1.3", ruby_version: ">= 2.7", created_at: "2024-02-01", prerelease: false}
      ]
    )
    expect(resolver.versions("active record", include_prerelease: true).map { |entry| entry.fetch(:number) }).to eq(
      ["6.1.7", "7.1.0.beta1", "7.1.3"]
    )
    expect(resolver.min_ruby_version("active record", "7.1.3")).to eq(Gem::Version.new("2.7"))
    expect(resolver.minor_versions_by_major("active record")).to eq(
      [
        {major: 6, minors: ["6.1"]},
        {major: 7, minors: ["7.1"]}
      ]
    )
    expect(resolver.version_info("active record", "7.1.3")).to eq(
      {
        number: "7.1.3",
        ruby_version: ">= 2.7",
        runtime_dependencies: [
          {name: "sqlite3", requirements: "~> 1.6"}
        ]
      }
    )
    expect(resolver.version_info("active record", "7.1.3")).to be_a(Hash)
    expect(calls.tally).to eq(
      "https://example.test/api/v1/versions/active+record.json" => 1,
      "https://example.test/api/v2/rubygems/active+record/versions/7.1.3.json" => 1
    )
  end

  it "loads gemspec metadata through Kettle/Jem GemSpecReader" do
    Dir.mktmpdir do |project_root|
      write_tree(
        project_root,
        {
          "demo_tool.gemspec" => <<~RUBY,
            Gem::Specification.new do |spec|
              spec.name = "demo_tool"
              spec.version = "0.1.0"
              spec.authors = ["Demo Author"]
              spec.email = ["demo@example.com"]
              spec.summary = "Demo"
              spec.homepage = "https://github.com/example/demo_tool"
              spec.required_ruby_version = ">= 3.2"
              spec.add_dependency "runtime_dep", ">= 1"
              spec.add_development_dependency "dev_dep", ">= 1"
            end
          RUBY
          "lib/demo_tool/version.rb" => "module DemoTool; VERSION = '0.1.0'; end\n"
        }
      )

      described_class::GemSpecReader.clear_cache!

      metadata = described_class::GemSpecReader.load(project_root)

      expect(metadata).to include(
        gem_name: "demo_tool",
        version: "0.1.0",
        min_ruby: Gem::Version.new("3.2"),
        homepage: "https://github.com/example/demo_tool",
        gh_org: "example",
        gh_repo: "demo_tool",
        namespace: "DemoTool",
        entrypoint_require: "demo_tool"
      )
      expect(metadata.fetch(:runtime_dependencies).map(&:name)).to eq(["runtime_dep"])
      expect(metadata.fetch(:development_dependencies).map(&:name)).to eq(["dev_dep"])
    end
  ensure
    described_class::GemSpecReader.clear_cache!
  end

  it "honors author template token config and environment overrides" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-author-token-override-slice", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
            spec.authors = ["Jane Q Public"]
            spec.email = ["jane@example.test"]
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          tokens:
            author:
              name: Config Person
              given_names: Config
              family_names: Person
              email: config@example.test
              domain: config.example.test
              orcid: "{KJ|AUTHOR:ORCID}"
          templates:
            root: template
            apply: true
            entries:
              - README.md
        YAML
        "template/README.md.example" => <<~MARKDOWN
          Author: {KJ|AUTHOR:NAME}
          Given: {KJ|AUTHOR:GIVEN_NAMES}
          Family: {KJ|AUTHOR:FAMILY_NAMES}
          Email: {KJ|AUTHOR:EMAIL}
          Domain: {KJ|AUTHOR:DOMAIN}
          ORCID: {KJ|AUTHOR:ORCID}
        MARKDOWN
      })

      plan = described_class.plan_project(
        root,
        env: {
          "KJ_AUTHOR_NAME" => "Env A Writer",
          "KJ_AUTHOR_EMAIL" => "env@example.test",
          "KJ_AUTHOR_DOMAIN" => "env.example.test",
          "KJ_AUTHOR_ORCID" => "0000-0002-1825-0097"
        }
      )
      template_report = plan[:recipe_reports].find do |report|
        report.fetch(:recipe_name) == "template_source_application_README_md"
      end
      expect(template_report.fetch(:final_content)).to eq(<<~MARKDOWN)
        Author: Env A Writer
        Given: Config
        Family: Person
        Email: env@example.test
        Domain: env.example.test
        ORCID: 0000-0002-1825-0097
      MARKDOWN
      expect(template_report.dig(:metadata, :template_tokens)).to include(
        "KJ|AUTHOR:DOMAIN" => "env.example.test",
        "KJ|AUTHOR:EMAIL" => "env@example.test",
        "KJ|AUTHOR:FAMILY_NAMES" => "Person",
        "KJ|AUTHOR:GIVEN_NAMES" => "Config",
        "KJ|AUTHOR:NAME" => "Env A Writer",
        "KJ|AUTHOR:ORCID" => "0000-0002-1825-0097"
      )
    end
  end

  it "applies author email environment overrides to gemspec and destination config" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-author-email-env-sync-slice", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
            spec.authors = ["Jane Q Public"]
            spec.email = ["old@example.test"]
          end
        RUBY
        ".structuredmerge/kettle-jem.yml" => <<~YAML,
          tokens:
            author:
              name: Jane Q Public
              email: old@example.test
          templates:
            root: template
            apply: true
            entries:
              - .structuredmerge/kettle-jem.yml
              - source: gem.gemspec
                target: example.gemspec
        YAML
        "template/.structuredmerge/kettle-jem.yml.example" => <<~YAML,
          tokens:
            author:
              name: Jane Q Public
              email: old@example.test
          templates:
            root: template
            apply: true
            entries:
              - .structuredmerge/kettle-jem.yml
              - source: gem.gemspec
                target: example.gemspec
        YAML
        "template/gem.gemspec.example" => <<~RUBY
          Gem::Specification.new do |spec|
            spec.name = "{KJ|GEM_NAME}"
            spec.summary = "Example gem"
            spec.authors = ["{KJ|AUTHOR:NAME}"]
            spec.email = ["{KJ|AUTHOR:EMAIL}"]
          end
        RUBY
      })

      apply = described_class.apply_project(
        root,
        env: {"KJ_AUTHOR_EMAIL" => "env@example.test"},
        run_options: {accept: true}
      )
      gemspec_report = apply.fetch(:recipe_reports).find { |report| report.fetch(:relative_path) == "example.gemspec" }
      config_report = apply.fetch(:recipe_reports).find { |report| report.fetch(:relative_path) == ".structuredmerge/kettle-jem.yml" }

      expect(gemspec_report.fetch(:final_content)).to include('spec.email = ["env@example.test"]')
      expect(YAML.safe_load(config_report.fetch(:final_content)).dig("tokens", "author", "email")).to eq("env@example.test")
      expect(File.read(File.join(root, "example.gemspec"))).to include('spec.email = ["env@example.test"]')
      expect(YAML.safe_load_file(File.join(root, ".structuredmerge/kettle-jem.yml")).dig("tokens", "author", "email")).to eq("env@example.test")
    end
  end

  it "preserves existing multi-author gemspec metadata in packaged gemspec templates" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-gemspec-multi-authors-slice", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
            spec.description = "Example gem"
            spec.authors = ["First Author", "Second Author"]
            spec.email = ["authors@example.test"]
            spec.metadata["source_code_uri"] = "https://github.com/acme/example"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML
          templates:
            root: packaged
            apply: true
            entries:
              - source: gem.gemspec
                target: example.gemspec
        YAML
      })

      apply = described_class.apply_project(root, env: {}, run_options: {accept: true})
      gemspec_report = apply.fetch(:recipe_reports).find { |report| report.fetch(:relative_path) == "example.gemspec" }

      expect(gemspec_report.fetch(:final_content)).to include('spec.authors = ["First Author", "Second Author"]')
      expect(gemspec_report.dig(:metadata, :template_tokens)).to include(
        "KJ|AUTHOR:NAME" => "First Author",
        "KJ|AUTHOR:NAMES" => '["First Author", "Second Author"]'
      )
      expect(File.read(File.join(root, "example.gemspec"))).to include('spec.authors = ["First Author", "Second Author"]')
    end
  end

  it "derives author names from copyright holders when gemspec authors are absent" do
    author = described_class.send(
      :author_facts,
      {},
      {},
      copyright: {
        lines: [
          "Copyright (c) 2020 Ada Lovelace",
          "Copyright (c) 2021, 2023-2024 Grace Hopper"
        ]
      }
    )

    expect(described_class.send(:author_template_tokens, author)).to include(
      "KJ|AUTHOR:NAMES" => '["Ada Lovelace", "Grace Hopper"]'
    )
  end

  it "expands existing gemspec authors with copyright holders" do
    author = described_class.send(
      :author_facts,
      {},
      {},
      gemspec_metadata: {authors: ["Existing Author"]},
      copyright: {
        lines: [
          "Copyright (c) 2020 Ada Lovelace",
          "Copyright (c) 2021 Grace Hopper"
        ]
      }
    )

    expect(author.fetch(:names)).to eq(["Existing Author", "Ada Lovelace", "Grace Hopper"])
  end

  it "removes known bots from existing authors and honors configured machine users" do
    author = described_class.send(
      :author_facts,
      {"machine_users" => ["Internal Automation"]},
      {},
      gemspec_metadata: {authors: ["StepSecurity Bot", "fossabot", "dependabot[bot]", "Internal Automation", "Human Author"]},
      copyright: {lines: ["Copyright (c) 2020 StepSecurity Bot", "Copyright (c) 2021 fossabot", "Copyright (c) 2021 Other Human"]}
    )

    expect(author.fetch(:name)).to eq("Human Author")
    expect(author.fetch(:names)).to eq(["Human Author", "Other Human"])
  end

  it "uses Erik Berlin's current name in author metadata" do
    author = described_class.send(:author_facts, {}, {},
      gemspec_metadata: {authors: ["Erik Michaels-Ober", "Erik Berlin"]})

    expect(author.fetch(:name)).to eq("Erik Berlin")
    expect(author.fetch(:names)).to eq(["Erik Berlin"])
  end

  it "consolidates configured author aliases across gemspec and copyright metadata" do
    author = described_class.send(
      :author_facts,
      {
        "author_aliases" => {
          "A. Lovelace" => "Ada Lovelace",
          "ada.old@example.test" => "Ada Lovelace",
          "G. Hopper" => "Grace Hopper"
        }
      },
      {},
      gemspec_metadata: {authors: ["A. Lovelace", "Grace Hopper"]},
      copyright: {
        lines: [
          "Copyright (c) 2020 A. Lovelace",
          "Copyright (c) 2021 Ada Lovelace",
          "Copyright (c) 2022 G. Hopper"
        ]
      }
    )

    expect(author.fetch(:name)).to eq("Ada Lovelace")
    expect(author.fetch(:names)).to eq(["Ada Lovelace", "Grace Hopper"])
  end

  it "honors forge user template token config and environment overrides" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-forge-token-slice", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          tokens:
            forge:
              gh_user: config-gh
              gl_user: config-gl
              cb_user: "{KJ|CB:USER}"
              sh_user: config-sh
          templates:
            root: template
            apply: true
            entries:
              - README.md
        YAML
        "template/README.md.example" => <<~MARKDOWN
          GitHub: {KJ|GH:USER}
          GitLab: {KJ|GL:USER}
          Codeberg: {KJ|CB:USER}
          SourceHut: {KJ|SH:USER}
        MARKDOWN
      })

      plan = described_class.plan_project(
        root,
        env: {
          "KJ_GH_USER" => "env-gh",
          "KJ_CB_USER" => "env-cb"
        }
      )
      template_report = plan[:recipe_reports].find do |report|
        report.fetch(:recipe_name) == "template_source_application_README_md"
      end
      expect(template_report.fetch(:final_content)).to eq(<<~MARKDOWN)
        GitHub: env-gh
        GitLab: config-gl
        Codeberg: env-cb
        SourceHut: config-sh
      MARKDOWN
      expect(template_report.dig(:metadata, :template_tokens)).to include(
        "KJ|CB:USER" => "env-cb",
        "KJ|GH:USER" => "env-gh",
        "KJ|GL:USER" => "config-gl",
        "KJ|SH:USER" => "config-sh"
      )
    end
  end

  it "honors supported funding platform template token config and environment overrides" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-funding-token-slice", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          tokens:
            funding:
              kofi: config-kofi
              paypal: "{KJ|FUNDING:PAYPAL}"
              buymeacoffee: config-bmac
              liberapay: config-liberapay
              cloudroom_referral: https://go.cloudroom.dev/config
          templates:
            root: template
            apply: true
            entries:
              - README.md
        YAML
        "template/README.md.example" => <<~MARKDOWN
          Ko-fi: {KJ|FUNDING:KOFI}
          PayPal: {KJ|FUNDING:PAYPAL}
          BuyMeACoffee: {KJ|FUNDING:BUYMEACOFFEE}
          Liberapay: {KJ|FUNDING:LIBERAPAY}
          Cloudroom: {KJ|FUNDING:CLOUDROOM_REFERRAL}
        MARKDOWN
      })

      plan = described_class.plan_project(
        root,
        env: {
          "KJ_FUNDING_PAYPAL" => "env-paypal",
          "KJ_FUNDING_CLOUDROOM_REFERRAL" => "https://go.cloudroom.dev/env"
        }
      )
      template_report = plan[:recipe_reports].find do |report|
        report.fetch(:recipe_name) == "template_source_application_README_md"
      end
      expect(template_report.fetch(:final_content)).to eq(<<~MARKDOWN)
        Ko-fi: config-kofi
        PayPal: env-paypal
        BuyMeACoffee: config-bmac
        Liberapay: config-liberapay
        Cloudroom: https://go.cloudroom.dev/env
      MARKDOWN
      expect(template_report.dig(:metadata, :template_tokens)).to include(
        "KJ|FUNDING:BUYMEACOFFEE" => "config-bmac",
        "KJ|FUNDING:KOFI" => "config-kofi",
        "KJ|FUNDING:LIBERAPAY" => "config-liberapay",
        "KJ|FUNDING:PAYPAL" => "env-paypal",
        "KJ|FUNDING:CLOUDROOM_REFERRAL" => "https://go.cloudroom.dev/env"
      )
    end
  end

  it "normalizes SECURITY.md supported version token from the gem version" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)

    {
      "0.2.0" => "0.latest",
      "2.5.7" => "2.5.latest"
    }.each do |gem_version, supported_version|
      Dir.mktmpdir("kettle-jem-security-version-token-slice", tmp_root) do |root|
        write_tree(root, {
          "example.gemspec" => <<~RUBY,
            Gem::Specification.new do |spec|
              spec.name = "example"
              spec.summary = "Example gem"
              spec.version = "#{gem_version}"
            end
          RUBY
          ".kettle-jem.yml" => <<~YAML,
            templates:
              root: template
              apply: true
              entries:
                - SECURITY.md
          YAML
          "template/SECURITY.md.example" => <<~MARKDOWN
            | Version  | Supported |
            |----------|-----------|
            | {KJ|SECURITY:SUPPORTED_VERSION} | ✅         |
          MARKDOWN
        })

        plan = described_class.plan_project(root, env: {})
        template_report = plan[:recipe_reports].find do |report|
          report.fetch(:recipe_name).start_with?("template_source_") &&
            report.fetch(:recipe_name).end_with?("_SECURITY_md")
        end
        expect(template_report.fetch(:final_content)).to include("| #{supported_version} | ✅")
        expect(template_report.dig(:metadata, :template_tokens)).to include(
          "KJ|SECURITY:SUPPORTED_VERSION" => supported_version
        )
      end
    end
  end

  it "resolves the GitHub security advisories token per repository and never enables tidelift" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)

    Dir.mktmpdir("kettle-jem-security-advisories-token-slice", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
            spec.version = "1.2.3"
            spec.homepage = "https://github.com/example-org/example"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          funding:
            tidelift: true
          templates:
            root: template
            apply: true
            entries:
              - SECURITY.md
        YAML
        "template/SECURITY.md.example" => <<~MARKDOWN
          Report via [GitHub Private Vulnerability Reporting]({KJ|README:GH_REPOSITORY_URL}/security/advisories/new).
        MARKDOWN
      })

      plan = described_class.plan_project(root, env: {})
      template_report = plan[:recipe_reports].find do |report|
        report.fetch(:recipe_name).start_with?("template_source_") &&
          report.fetch(:recipe_name).end_with?("_SECURITY_md")
      end
      tokens = template_report.dig(:metadata, :template_tokens)
      advisories_url = "#{tokens.fetch("KJ|README:GH_REPOSITORY_URL")}/security/advisories/new"
      expect(advisories_url).to eq("https://github.com/example-org/example/security/advisories/new")
      expect(template_report.fetch(:final_content)).to include(advisories_url)
      expect(template_report.fetch(:final_content)).not_to include("tidelift")

      platforms = plan.dig(:facts, :funding, :platforms)
      expect(described_class.send(:funding_platform_enabled?, platforms, "tidelift")).to be(false)
    end
  end

  it "honors social template token config and environment overrides" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-social-token-slice", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          tokens:
            social:
              mastodon: config-mastodon
              bluesky: config-bluesky
              linktree: "{KJ|SOCIAL:LINKTREE}"
              devto: config-devto
          templates:
            root: template
            apply: true
            entries:
              - README.md
        YAML
        "template/README.md.example" => <<~MARKDOWN
          Mastodon: {KJ|SOCIAL:MASTODON}
          Bluesky: {KJ|SOCIAL:BLUESKY}
          Linktree: {KJ|SOCIAL:LINKTREE}
          Dev.to: {KJ|SOCIAL:DEVTO}
        MARKDOWN
      })

      plan = described_class.plan_project(
        root,
        env: {
          "KJ_SOCIAL_MASTODON" => "env-mastodon",
          "KJ_SOCIAL_LINKTREE" => "env-linktree"
        }
      )
      template_report = plan[:recipe_reports].find do |report|
        report.fetch(:recipe_name) == "template_source_application_README_md"
      end
      expect(template_report.fetch(:final_content)).to eq(<<~MARKDOWN)
        Mastodon: env-mastodon
        Bluesky: config-bluesky
        Linktree: env-linktree
        Dev.to: config-devto
      MARKDOWN
      expect(template_report.dig(:metadata, :template_tokens)).to include(
        "KJ|SOCIAL:BLUESKY" => "config-bluesky",
        "KJ|SOCIAL:DEVTO" => "config-devto",
        "KJ|SOCIAL:LINKTREE" => "env-linktree",
        "KJ|SOCIAL:MASTODON" => "env-mastodon"
      )
    end
  end

  it "projects license template tokens from configured licenses" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-license-token-slice", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
            spec.authors = ["Jane Q Public"]
            spec.email = ["jane@example.test"]
            spec.metadata["source_code_uri"] = "https://github.com/acme/example"
            spec.licenses = ["MIT"]
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML
          licenses:
            - AGPL-3.0-only
            - PolyForm-Small-Business-1.0.0
            - LicenseRef-Big-Time-Public-License
          readme:
            package_family: structuredmerge
          templates:
            root: packaged
            apply: true
            entries:
              - LICENSE.md
        YAML
      })

      plan = described_class.plan_project(root, env: {})
      template_report = plan[:recipe_reports].find do |report|
        report.fetch(:recipe_name) == "template_source_application_LICENSE_md"
      end
      final_content = template_report.fetch(:final_content)
      expect(plan.dig(:facts, :license, :spdx)).to eq(
        ["AGPL-3.0-only", "PolyForm-Small-Business-1.0.0", "LicenseRef-Big-Time-Public-License"]
      )
      expect(plan.dig(:facts, :package, :license_expression)).to eq(
        "AGPL-3.0-only OR PolyForm-Small-Business-1.0.0 OR LicenseRef-Big-Time-Public-License"
      )
      expect(final_content).to include("[AGPL-3.0-only](https://github.com/acme/example/blob/main/AGPL-3.0-only.md)")
      expect(final_content).to include("[PolyForm-Small-Business-1.0.0](https://github.com/acme/example/blob/main/PolyForm-Small-Business-1.0.0.md)")
      expect(final_content).to include("[Big-Time-Public-License](https://github.com/acme/example/blob/main/Big-Time-Public-License.md)")
      expect(final_content).to include("## Use-case guide")
      expect(final_content).to include("- Required Notice: Copyright")
      expect(final_content).to include("Jane Q Public")
      expect(template_report.dig(:metadata, :template_tokens)).to include(
        "KJ|COPYRIGHT_PREFIX" => "Required Notice: ",
        "KJ|LICENSE:PRIMARY_SPDX" => "AGPL-3.0-only",
        "KJ|LICENSE_EYE:PRIMARY_SPDX" => "AGPL-3.0-only",
        "KJ|LICENSE_EYE:MODE" => "resolve",
        "KJ|LICENSE_EYE:FLAGS" => ""
      )
      expect(template_report.dig(:metadata, :template_tokens, "KJ|LICENSE_MD_CONTENT")).to include(
        "This project is made available under the following licenses."
      )
      expect(template_report.dig(:metadata, :template_tokens, "KJ|README:LICENSE_BADGE")).to eq(
        "[![License: AGPL-3.0-only OR PolyForm-Small-Business-1.0.0 OR LicenseRef-Big-Time-Public-License][📄license-img]][📄license]"
      )
      expect(template_report.dig(:metadata, :template_tokens, "KJ|README:LICENSE_REFS")).to include(
        "[📄license-ref]: LICENSE.md"
      )
      expect(template_report.dig(:metadata, :template_tokens, "KJ|README:LICENSE_REFS")).to include(
        "License-AGPL--3.0--only_OR_PolyForm--Small--Business--1.0.0_OR_LicenseRef--Big--Time--Public--License"
      )
      expect(template_report.dig(:metadata, :template_tokens, "KJ|README:FAMILY_INTRO_BACKEND_MATRIX")).to include(
        "https://github.com/structuredmerge/structuredmerge-ruby#package-family"
      )
      expect(template_report.dig(:metadata, :template_tokens, "KJ|README:FAMILY_INTRO_BACKEND_MATRIX")).to include(
        "StructuredMerge Ruby package family"
      )
      expect(template_report.dig(:metadata, :template_tokens, "KJ|README:FAMILY_INTRO_BACKEND_MATRIX")).to include(
        "Merge analysis must enter parsing through `tree_haver`"
      )
    end
  end

  it "uses MIT as the License-Eye compatibility license when MIT is configured" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-license-eye-token-slice", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
            spec.authors = ["Jane Q Public"]
            spec.email = ["jane@example.test"]
            spec.licenses = ["AGPL-3.0-only"]
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML
          licenses:
            - AGPL-3.0-only
            - MIT
          license_eye:
            dependency_licenses:
              - name: simplecov-rcov
                version: 0.3.7
                license: MIT
          templates:
            root: packaged
            apply: true
            entries:
              - .licenserc.yaml
              - .github/workflows/license-eye.yml
        YAML
      })

      plan = described_class.plan_project(root, env: {})
      licenserc_report = plan[:recipe_reports].find do |report|
        report.fetch(:relative_path) == ".licenserc.yaml"
      end
      workflow_report = plan[:recipe_reports].find do |report|
        report.fetch(:relative_path) == ".github/workflows/license-eye.yml"
      end

      expect(licenserc_report.fetch(:final_content)).to include('spdx-id: "MIT"')
      expect(licenserc_report.fetch(:final_content)).to include("  licenses:\n    - name: \"simplecov-rcov\"\n      version: \"0.3.7\"\n      license: \"MIT\"")
      expect(workflow_report.fetch(:final_content)).to include('mode: "check"')
      expect(workflow_report.fetch(:final_content)).to include('flags: "--weak-compatible"')
    end
  end

  it "regenerates .licenserc.yaml wholesale, dropping stale version-pinned overrides" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-license-eye-resync", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
            spec.authors = ["Jane Q Public"]
            spec.email = ["jane@example.test"]
            spec.licenses = ["MIT"]
          end
        RUBY
        ".licenserc.yaml" => <<~YAML,
          header:
            license:
              spdx-id: "MIT"

          dependency:
            files:
              - Gemfile.lock
            licenses:
              - name: "simplecov-rcov"
                version: "0.3.7"
                license: "MIT"
              - name: "standard"
                version: "1.56.0"
                license: "MIT"
        YAML
        ".kettle-jem.yml" => <<~YAML
          licenses:
            - MIT
          license_eye:
            dependency_licenses:
              - name: simplecov-rcov
                version: 0.3.7
                license: MIT
              - name: standard
                license: MIT
          templates:
            root: packaged
            apply: true
            entries:
              - .licenserc.yaml
        YAML
      })

      plan = described_class.plan_project(root, env: {})
      licenserc_report = plan[:recipe_reports].find do |report|
        report.fetch(:relative_path) == ".licenserc.yaml"
      end

      final_content = licenserc_report.fetch(:final_content)
      expect(final_content).to include('- name: "standard"')
      expect(final_content).not_to include('"1.56.0"')
    end
  end

  it "formats README metadata SPDX license identifiers as code spans" do
    block = described_class.readme_metadata_block(
      package: {
        name: "example",
        description: "Example gem",
        homepage_url: "https://example.test",
        source_url: "https://example.test/source",
        license_expression: "AGPL-3.0-only OR PolyForm-Small-Business-1.0.0"
      },
      license: {
        spdx: ["AGPL-3.0-only", "PolyForm-Small-Business-1.0.0"]
      },
      funding: {
        urls: []
      }
    )

    expect(block).to include("| License | `AGPL-3.0-only` OR `PolyForm-Small-Business-1.0.0` |")
  end

  it "formats README metadata values as Markdown table cells" do
    block = described_class.readme_metadata_block(
      package: {
        name: "example",
        description: "First line\n  Second | line\r\nThird line",
        homepage_url: "https://example.test",
        source_url: "https://example.test/source",
        license_expression: "MIT"
      },
      license: {
        spdx: ["MIT"]
      },
      funding: {
        urls: []
      }
    )

    expect(block).to include("| Description | First line<br>Second \\| line<br>Third line |")
    expect(block).not_to include("First line\n")
    expect(block).to include("<!-- kettle-jem:metadata:start -->\n\n| Field | Value |")
    expect(block).to end_with("\n\n<!-- kettle-jem:metadata:end -->")
  end

  it "renders the managed README metadata block as a GFM table in Kramdown" do
    begin
      require "kramdown"
      require "kramdown-parser-gfm"
    rescue LoadError
      skip "Kramdown GFM is not included in this bundle"
    end

    block = described_class.readme_metadata_block(
      package: {name: "example", description: "Example gem", homepage_url: "https://example.test", source_url: "https://example.test/source", license_expression: "MIT"},
      license: {spdx: ["MIT"]},
      funding: {urls: ["https://example.test/fund"]}
    )
    html = Kramdown::Document.new(block, input: "GFM").to_html

    expect(html).to include("<table>", "<th>Field</th>", "<td>Example gem</td>", "<td><code>MIT</code></td>", "<td>https://example.test/fund</td>")
    expect(html.scan("<tr>").size).to eq(7)
    expect(html).to include("<!-- kettle-jem:metadata:start -->", "<!-- kettle-jem:metadata:end -->")
  end

  it "renders optional FOSSA README badge tokens from configuration" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-fossa-readme-badge", tmp_root) do |root|
      disabled_style = described_class.readme_style_facts(
        root,
        {"readme" => {"badges" => {"fossa" => false}}},
        {spdx: ["MIT"]},
        repository: {slug: "galtzo-floss/example"}
      )
      enabled_style = described_class.readme_style_facts(
        root,
        {"readme" => {"badges" => {"fossa" => "git+github.com/pboling/flag_shih_tzu"}}},
        {spdx: ["MIT"]},
        repository: {slug: "galtzo-floss/flag_shih_tzu"}
      )

      expect(disabled_style[:fossa_project]).to be_nil
      tokens = described_class.readme_fossa_template_tokens(enabled_style)
      expect(tokens.fetch("KJ|README:FOSSA_BADGE")).to eq("[![FOSSA Status][🧪fossa-img]][🧪fossa]")
      expect(tokens.fetch("KJ|README:FOSSA_REFS")).to include("git%2Bgithub.com%2Fpboling%2Fflag_shih_tzu.svg?type=shield")
      expect(tokens.fetch("KJ|README:FOSSA_REFS")).to include("git%2Bgithub.com%2Fpboling%2Fflag_shih_tzu?ref=badge_shield")
    end
  end

  it "disables coverage integrations across README badges, upload steps, templates, and config cleanup" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-disabled-coverage-integrations", tmp_root) do |root|
      FileUtils.mkdir_p(File.join(root, ".github"))
      FileUtils.mkdir_p(File.join(root, ".qlty"))
      File.write(File.join(root, ".github/.codecov.yml"), "codecov:\n")
      File.write(File.join(root, ".coveralls.yml"), "service_name: github\n")
      File.write(File.join(root, ".qlty/qlty.toml"), "# qlty\n")

      config = {
        "integrations" => {
          "qlty" => false,
          "disabled" => %w[codecov coveralls]
        },
        "templates" => {
          "root" => "packaged",
          "apply" => true
        }
      }

      readme_style = described_class.readme_style_facts(
        root,
        config,
        {spdx: ["MIT"]},
        repository: {slug: "omniauth/omniauth-jwt2"}
      )
      expect(readme_style.fetch(:disabled_integrations)).to contain_exactly("codecov", "coveralls", "qlty")

      upload_steps = described_class.github_actions_coverage_steps(disabled_integrations: readme_style.fetch(:disabled_integrations))
      expect(upload_steps).not_to include("Upload coverage to Coveralls")
      expect(upload_steps).not_to include("Upload coverage to QLTY")
      expect(upload_steps).not_to include("Upload coverage to CodeCov")
      expect(upload_steps).to include("Code Coverage Summary Report")

      template_paths = described_class.template_source_preferences(root, config).map { |preference| preference.fetch(:target_path) }
      expect(template_paths).not_to include(".github/.codecov.yml", ".qlty/qlty.toml")

      cleanup_paths = described_class.inactive_packaged_template_cleanup_files(root, config).map { |cleanup| cleanup.fetch(:target_path) }
      expect(cleanup_paths).to include(".github/.codecov.yml", ".coveralls.yml", ".qlty/qlty.toml")
    end
  end

  it "keeps coverage integrations active when only README badges are disabled" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-readme-only-coverage-badge-disable", tmp_root) do |root|
      config = {
        "readme" => {
          "badges" => {
            "disabled" => %w[qlty]
          }
        },
        "templates" => {
          "root" => "packaged",
          "apply" => true
        }
      }

      expect(described_class.disabled_coverage_integrations(config)).to be_empty

      readme_style = described_class.readme_style_facts(
        root,
        config,
        {spdx: ["MIT"]},
        repository: {slug: "omniauth/omniauth-jwt2"}
      )
      expect(readme_style.fetch(:disabled_integrations)).to contain_exactly("qlty")

      upload_steps = described_class.github_actions_coverage_steps(disabled_integrations: described_class.disabled_coverage_integrations(config))
      expect(upload_steps).to include("Upload coverage to Coveralls")
      expect(upload_steps).to include("Upload coverage to QLTY")
      expect(upload_steps).to include("Upload coverage to CodeCov")
      expect(upload_steps).to include("fail-on-error: false")
      expect(upload_steps).to include("skip-errors: true")
      expect(upload_steps.scan("continue-on-error: true").length).to be >= 3

      template_paths = described_class.template_source_preferences(root, config).map { |preference| preference.fetch(:target_path) }
      expect(template_paths).to include(".github/.codecov.yml", ".qlty/qlty.toml")
      expect(described_class.inactive_packaged_template_cleanup_files(root, config)).to be_empty
    end
  end

  it "skips the coverage PR comment for pull requests from forks" do
    coverage_steps = described_class.github_actions_coverage_steps(disabled_integrations: [])

    expect(coverage_steps).to include("if: ${{ !env.ACT && github.event_name == 'pull_request' && github.event.pull_request.head.repo.full_name == github.repository }}")
  end

  it "supports partial coverage integration disablement" do
    config = {
      "integrations" => {
        "code_cov" => false,
        "qlty" => true,
        "coveralls" => "false"
      }
    }

    expect(described_class.disabled_coverage_integrations(config)).to contain_exactly("codecov", "coveralls")

    upload_steps = described_class.github_actions_coverage_steps(disabled_integrations: described_class.disabled_coverage_integrations(config))
    expect(upload_steps).not_to include("Upload coverage to Coveralls")
    expect(upload_steps).not_to include("Upload coverage to CodeCov")
    expect(upload_steps).to include("Upload coverage to QLTY")

    workflow = <<~YAML
      jobs:
        coverage:
          steps:
            - name: Existing
              run: true
    YAML
    updated = described_class.append_github_actions_coverage_steps(workflow, disabled_integrations: described_class.disabled_coverage_integrations(config))
    expect(updated).to include("Upload coverage to QLTY")
    expect(updated).not_to include("Upload coverage to Coveralls")
    expect(described_class.append_github_actions_coverage_steps(updated, disabled_integrations: [])).to eq(updated)

    workflow_without_steps = <<~YAML
      jobs:
        coverage:
          runs-on: ubuntu-latest
    YAML
    expect(described_class.append_github_actions_coverage_steps(workflow_without_steps, disabled_integrations: [])).to eq(workflow_without_steps)
  end

  it "disables SkyWalking Eyes from boolean keys and disabled lists" do
    expect(described_class.disabled_integrations(
      {
        "integrations" => {
          "skywalking_eyes" => false
        }
      },
      license: {spdx: ["MIT"]}
    )).to include("skywalking-eyes")

    expect(described_class.disabled_integrations(
      {
        "integrations" => {
          "disabled" => %w[license-eye]
        }
      },
      license: {spdx: ["MIT"]}
    )).to include("skywalking-eyes")
  end

  it "defaults SkyWalking Eyes off unless a compatible license is configured" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-skywalking-eyes-default-disable", tmp_root) do |root|
      FileUtils.mkdir_p(File.join(root, ".github/workflows"))
      File.write(File.join(root, ".licenserc.yaml"), "dependency:\n")
      File.write(File.join(root, ".github/workflows/license-eye.yml"), "name: Apache SkyWalking Eyes\n")
      config = {
        "licenses" => %w[AGPL-3.0-only],
        "templates" => {
          "root" => "packaged",
          "apply" => true
        }
      }
      license = {spdx: ["AGPL-3.0-only"]}
      template_config = described_class.template_runtime_config(config, {}, license: license)

      expect(described_class.disabled_integrations(config, license: license)).to include("skywalking-eyes")

      readme_style = described_class.readme_style_facts(
        root,
        config,
        license,
        repository: {slug: "example/example"}
      )
      expect(readme_style.fetch(:disabled_integrations)).to include("skywalking-eyes")

      template_paths = described_class.template_source_preferences(root, template_config).map { |preference| preference.fetch(:target_path) }
      expect(template_paths).not_to include(".licenserc.yaml", ".github/workflows/license-eye.yml")

      cleanup_paths = described_class.inactive_packaged_template_cleanup_files(root, template_config).map { |cleanup| cleanup.fetch(:target_path) }
      expect(cleanup_paths).to include(".licenserc.yaml")

      workflow_cleanup_paths = described_class.inactive_packaged_workflow_cleanup_files(root, template_config)
      expect(workflow_cleanup_paths).to include(".github/workflows/license-eye.yml")
    end
  end

  it "keeps SkyWalking Eyes enabled for MIT licenses and explicit opt-in" do
    mit_config = {
      "templates" => {
        "root" => "packaged",
        "apply" => true
      }
    }
    non_mit_opt_in_config = {
      "licenses" => %w[AGPL-3.0-only],
      "integrations" => {
        "skywalking-eyes" => true
      },
      "templates" => {
        "root" => "packaged",
        "apply" => true
      }
    }

    expect(described_class.disabled_integrations(mit_config, license: {spdx: ["MIT"]})).not_to include("skywalking-eyes")
    expect(described_class.disabled_integrations(non_mit_opt_in_config, license: {spdx: ["AGPL-3.0-only"]})).not_to include("skywalking-eyes")
    expect(described_class.license_eye_workflow_badge(["AGPL-3.0-only"], non_mit_opt_in_config)).to include(
      "Apache SkyWalking Eyes License Compatibility Check"
    )
  end

  it "applies configured licenses to merged gemspec output" do
    template = <<~RUBY
      Gem::Specification.new do |spec|
        spec.name = "example"
        spec.homepage = "https://example.test"
        spec.licenses = ["MIT"]
      end
    RUBY
    destination = <<~RUBY
      Gem::Specification.new do |spec|
        spec.name = "example"
        spec.homepage = "https://example.test"
        spec.licenses = ["AGPL-3.0-only"]
      end
    RUBY
    facts = {
      package: {name: "example"},
      license: {spdx: ["AGPL-3.0-only", "PolyForm-Small-Business-1.0.0"]}
    }

    output = described_class.merge_gemspec_template_source(template, destination, facts: facts)

    expect(output).to include('spec.licenses = ["AGPL-3.0-only", "PolyForm-Small-Business-1.0.0"]')
  end

  it "escapes and de-duplicates emoji in gemspec summary and description tokens" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-gemspec-description-token", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "🔍️ Find out what your Ruby gems are worth"
            spec.description = '🔍️ Example uses repeatable scenarios called "appraisals."'
            spec.homepage = "https://github.com/example/example"
            spec.required_ruby_version = ">= 2.3.0"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          project_emoji: 🔍️
          files:
            example.gemspec:
              strategy: accept_template
          templates:
            root: template
            apply: true
            entries:
              - example.gemspec
        YAML
        "template/example.gemspec.example" => <<~RUBY
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "{KJ|PROJECT_EMOJI} {KJ|GEMSPEC_PACKAGE_SUMMARY}"
            spec.description = "{KJ|PROJECT_EMOJI} {KJ|GEMSPEC_PACKAGE_DESCRIPTION}"
            spec.homepage = "https://github.com/example/example"
          end
        RUBY
      })

      described_class.apply_project(root, env: {})
      gemspec_path = File.join(root, "example.gemspec")
      gemspec = File.read(gemspec_path)

      expect(gemspec).to include('spec.summary = "🔍️ Find out what your Ruby gems are worth"')
      expect(gemspec).to include('spec.description = "🔍️ Example uses repeatable scenarios called \"appraisals.\""')
      expect(gemspec).not_to include("🔍️ 🔍️")
      expect(Gem::Specification.load(gemspec_path)).not_to be_nil
    end
  end

  it "refreshes README metadata during template-source README application" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-readme-metadata-order", tmp_root) do |root|
      metadata_block = described_class.readme_metadata_block(
        package: {
          name: "example",
          description: "Example gem",
          homepage_url: "https://example.test",
          source_url: "https://github.com/structuredmerge/structuredmerge-ruby",
          license_expression: "MIT"
        },
        license: {spdx: ["MIT"]},
        funding: {urls: ["https://tidelift.com/funding/github/rubygems/example"]}
      )
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
            spec.homepage = "https://example.test"
            spec.metadata["source_code_uri"] = "https://github.com/acme/example/tree/v1.2.3"
            spec.license = "MIT"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          templates:
            root: template
            apply: true
            entries:
              - README.md
        YAML
        "README.md" => <<~MARKDOWN,
          # Example

          Destination body.

          #{metadata_block}
        MARKDOWN
        "template/README.md.example" => "# {KJ|NAMESPACE}\n\nTemplate body.\n"
      })

      described_class.apply_project(root, env: {}, run_options: {accept: true, force: true})
      first_readme = File.read(File.join(root, "README.md"))
      described_class.apply_project(root, env: {}, run_options: {accept: true, force: true})

      expect(first_readme).to include("<!-- kettle-jem:metadata:start -->")
      expect(first_readme).to include("| Package | example |")
      expect(first_readme).to include("| Source | https://github.com/acme/example/tree/v1.2.3 |")
      expect(first_readme).not_to include("https://github.com/structuredmerge/structuredmerge-ruby")
      expect(File.read(File.join(root, "README.md"))).to eq(first_readme)
    end
  end

  it "applies and prunes root license files from configured licenses" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-license-file-prune-slice", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
            spec.licenses = ["MIT"]
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          licenses:
            - AGPL-3.0-only
            - PolyForm-Small-Business-1.0.0
          templates:
            root: packaged
            apply: true
            entries:
              - LICENSE.md
              - AGPL-3.0-only.md
              - MIT.md
              - PolyForm-Noncommercial-1.0.0.md
              - PolyForm-Small-Business-1.0.0.md
              - Big-Time-Public-License.md
        YAML
        "MIT.md" => "obsolete MIT license\n",
        "PolyForm-Noncommercial-1.0.0.md" => "obsolete PolyForm NC license\n",
        "Big-Time-Public-License.md" => "obsolete Big Time license\n"
      })

      apply = described_class.apply_project(root, env: {})
      recipe_names = apply[:recipe_reports].map { |report| report.fetch(:recipe_name) }

      expect(apply.dig(:facts, :license, :spdx)).to eq(["AGPL-3.0-only", "PolyForm-Small-Business-1.0.0"])
      expect(recipe_names).to include("template_source_application_AGPL_3_0_only_md")
      expect(recipe_names).to include("template_source_application_PolyForm_Small_Business_1_0_0_md")
      expect(recipe_names).not_to include("template_source_application_MIT_md")
      expect(recipe_names).not_to include("template_source_application_PolyForm_Noncommercial_1_0_0_md")
      expect(recipe_names).not_to include("template_source_application_Big_Time_Public_License_md")
      expect(apply[:changed_files]).to include(
        "MIT.md",
        "PolyForm-Noncommercial-1.0.0.md",
        "Big-Time-Public-License.md",
        "AGPL-3.0-only.md",
        "PolyForm-Small-Business-1.0.0.md"
      )
      expect(File).to exist(File.join(root, "AGPL-3.0-only.md"))
      expect(File).to exist(File.join(root, "PolyForm-Small-Business-1.0.0.md"))
      expect(File).not_to exist(File.join(root, "MIT.md"))
      expect(File).not_to exist(File.join(root, "PolyForm-Noncommercial-1.0.0.md"))
      expect(File).not_to exist(File.join(root, "Big-Time-Public-License.md"))
    end
  end

  it "does not package configured named license files in the generated gemspec by default" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-configured-license-entry-slice", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
            spec.authors = ["Jane Q Public"]
            spec.email = ["jane@example.test"]
            spec.licenses = ["MIT"]
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML
          licenses:
            - MIT
          tokens:
            author:
              orcid: "0000-0000-0000-0000"
          templates:
            root: packaged
            apply: true
        YAML
      })

      apply = described_class.apply_project(root, env: {})
      recipe_names = apply[:recipe_reports].map { |report| report.fetch(:recipe_name) }

      expect(recipe_names).to include("template_source_application_example_gemspec")
      expect(apply[:changed_files]).to include("example.gemspec")
      gemspec = File.read(File.join(root, "example.gemspec"))
      expect(gemspec).to include("LICENSE.md")
      expect(gemspec).not_to include("MIT.md")
    end
  end

  it "renders configured extra package files in the generated gemspec" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-configured-package-files-slice", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
            spec.authors = ["Jane Q Public"]
            spec.email = ["jane@example.test"]
            spec.licenses = ["MIT"]
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML
          gemspec:
            package_files:
              include:
                - data/**/*.json
                - config/runtime.yml
          tokens:
            author:
              orcid: "0000-0000-0000-0000"
          templates:
            root: packaged
            apply: true
        YAML
      })

      apply = described_class.apply_project(root, env: {})
      gemspec = File.read(File.join(root, "example.gemspec"))

      expect(apply.dig(:facts, :gemspec, :package_file_includes)).to eq(["data/**/*.json", "config/runtime.yml"])
      expect(gemspec).to include("# Extra package files configured by .structuredmerge/kettle-jem.yml")
      expect(gemspec).to include('*enumerate_package_glob.call(File.join(gemspec_root, "data/**/*.json"))')
      expect(gemspec).to include('*enumerate_package_glob.call(File.join(gemspec_root, "config/runtime.yml"))')
      expect(gemspec).to include("files = []")
      expect(gemspec).not_to include("filter_map")
      expect(gemspec).to include("relative_package_path.call(path)")
      expect { RubyVM::InstructionSequence.compile(gemspec) }.not_to raise_error
    end
  end

  it "does not package multiple configured named license files in the generated gemspec by default" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-configured-multi-license-entry-slice", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
            spec.authors = ["Jane Q Public"]
            spec.email = ["jane@example.test"]
            spec.licenses = ["MIT"]
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML
          licenses:
            - AGPL-3.0-only
            - LicenseRef-Big-Time-Public-License
          tokens:
            author:
              orcid: "0000-0000-0000-0000"
          templates:
            root: packaged
            apply: true
        YAML
      })

      apply = described_class.apply_project(root, env: {})
      recipe_names = apply[:recipe_reports].map { |report| report.fetch(:recipe_name) }

      expect(recipe_names).to include("template_source_application_example_gemspec")
      expect(apply[:changed_files]).to include("example.gemspec")
      gemspec = File.read(File.join(root, "example.gemspec"))
      expect(gemspec).to include("LICENSE.md")
      expect(gemspec).not_to include("AGPL-3.0-only.md")
      expect(gemspec).not_to include("Big-Time-Public-License.md")
    end
  end

  it "projects copyright holders from git blame into license templates" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-copyright-slice", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
            spec.authors = ["Fallback Author"]
            spec.email = ["fallback@example.test"]
            spec.licenses = ["MIT"]
            spec.required_ruby_version = ">= 3.2"
          end
        RUBY
        "lib/example.rb" => <<~RUBY,
          module Example
            VERSION = "0.1.0"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          templates:
            root: templates
            apply: true
            entries:
              - LICENSE.md
              - README.md
        YAML
        "templates/LICENSE.md.example" => <<~MARKDOWN,
          {KJ|LICENSE_MD_CONTENT}

          {KJ|LICENSE_COPYRIGHT_NOTICE}
        MARKDOWN
        "templates/README.md.example" => <<~MARKDOWN,
          # 💎 Example

          ## 🌻 Synopsis

          Template synopsis.

          ## 📄 License

          {KJ|README:LICENSE_INTRO}

          ### © Copyright

          {KJ|README:COPYRIGHT_NOTICE}

          ## ⚙️ Configuration

          Template configuration.

          ## 🔧 Basic Usage

          Template usage.
        MARKDOWN
        "README.md" => <<~MARKDOWN
          # 💎 Example

          ## 🌻 Synopsis

          Project synopsis.

          ## ⚙️ Configuration

          Project configuration.

          ## 🔧 Basic Usage

          Project usage.
        MARKDOWN
      })
      expect(system("git", "-C", root, "init", "-q")).to be(true)
      expect(system("git", "-C", root, "config", "user.name", "Jane Contributor")).to be(true)
      expect(system("git", "-C", root, "config", "user.email", "jane@example.test")).to be(true)
      expect(system("git", "-C", root, "add", ".")).to be(true)
      commit_env = {
        "GIT_AUTHOR_NAME" => "Jane Contributor",
        "GIT_AUTHOR_EMAIL" => "jane@example.test",
        "GIT_AUTHOR_DATE" => "#{Time.now.utc.year}-01-02T00:00:00Z",
        "GIT_COMMITTER_NAME" => "Jane Contributor",
        "GIT_COMMITTER_EMAIL" => "jane@example.test",
        "GIT_COMMITTER_DATE" => "#{Time.now.utc.year}-01-02T00:00:00Z"
      }
      tree = IO.popen(["git", "-C", root, "write-tree"], &:read).strip
      commit = IO.popen(commit_env, ["git", "-C", root, "commit-tree", tree, "-m", "initial"], &:read).strip
      expect(commit).to match(/\A[0-9a-f]{40}\z/)
      expect(system("git", "-C", root, "update-ref", "refs/heads/main", commit)).to be(true)
      expect(system("git", "-C", root, "symbolic-ref", "HEAD", "refs/heads/main")).to be(true)

      plan = described_class.plan_project(root, env: {})
      license_report = plan[:recipe_reports].find { |report| report.fetch(:recipe_name) == "template_source_application_LICENSE_md" }
      readme_report = plan[:recipe_reports].find { |report| report.fetch(:recipe_name) == "template_source_application_README_md" }
      expected_line = "Copyright (c) #{Time.now.utc.year} Jane Contributor"
      expect(plan.dig(:facts, :copyright, :lines)).to eq([expected_line])
      expect(license_report.fetch(:final_content)).to include("## Copyright Notice")
      expect(license_report.fetch(:final_content)).to include("- #{expected_line}")
      expect(readme_report.fetch(:final_content)).to include("Copyright holders")
      expect(readme_report.fetch(:final_content)).to include("- #{expected_line}")
      expect(license_report.dig(:metadata, :template_tokens, "KJ|LICENSE_COPYRIGHT_NOTICE")).to include("- #{expected_line}")
    end
  end

  it "filters default machine users and consolidates Git author identities" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-copyright-identity-slice", tmp_root) do |root|
      expect(system("git", "-C", root, "init", "-q")).to be(true)
      expect(system("git", "-C", root, "config", "user.name", "Fixture User")).to be(true)
      expect(system("git", "-C", root, "config", "user.email", "fixture@example.test")).to be(true)

      commit = lambda do |name, email, path|
        File.write(File.join(root, path), "#{name}\n")
        expect(system("git", "-C", root, "add", path)).to be(true)
        commit_env = {
          "GIT_AUTHOR_NAME" => name,
          "GIT_AUTHOR_EMAIL" => email,
          "GIT_AUTHOR_DATE" => "2024-01-02T00:00:00Z",
          "GIT_COMMITTER_NAME" => name,
          "GIT_COMMITTER_EMAIL" => email,
          "GIT_COMMITTER_DATE" => "2024-01-02T00:00:00Z"
        }
        # -c commit.gpgsign=false keeps this fixture commit from ever
        # consulting the developer's real signing key/config, even when a
        # global gitconfig sets commit.gpgsign=true.
        expect(system(commit_env, "git", "-C", root, "-c", "commit.gpgsign=false", "commit", "-qm", name)).to be(true)
      end

      commit.call("A. Lovelace", "ada.old@example.test", "first.txt")
      commit.call("Ada Lovelace", "ada@example.test", "second.txt")
      commit.call("autobolt", "automation@example.test", "automation.txt")
      commit.call("Erik Michaels-Ober", "erik.old@example.test", "erik-old.txt")
      commit.call("Erik Berlin", "erik@example.test", "erik.txt")
      commit.call("StepSecurity Bot", "bot@stepsecurity.io", "bot.txt")
      commit.call("fossabot", "badges@fossa.com", "fossa.txt")

      facts = described_class.send(
        :copyright_facts,
        root,
        {
          "author_aliases" => {
            "A. Lovelace" => "Ada Lovelace",
            "ada.old@example.test" => "Ada Lovelace"
          }
        }
      )

      expect(described_class.send(:copyright_machine_users, {})).to eq([
        "autobolt",
        "fossabot",
        "stepsecurity bot",
        "dependabot[bot]",
        "depfu[bot]"
      ])
      expect(described_class.send(:copyright_machine_users, {"machine_users" => ["Internal Automation"]})).to eq([
        "autobolt",
        "fossabot",
        "stepsecurity bot",
        "dependabot[bot]",
        "depfu[bot]",
        "internal automation"
      ])
      expect(facts.fetch(:lines)).to eq(["Copyright (c) 2024 Ada Lovelace", "Copyright (c) 2024 Erik Berlin"])
    end
  end

  it "filters every bot identity containing the bot marker" do
    expect(described_class.send(:copyright_bot_entry?, name: "dependabot[bot]", email: "123+depfu[bot]@users.noreply.github.com")).to be(true)
    expect(described_class.send(:copyright_bot_entry?, name: "automation[bot] account", email: "automation@example.test")).to be(true)
    expect(described_class.send(:copyright_bot_entry?, name: "Human Contributor", email: "human@example.test")).to be(false)
  end

  it "falls back to configured author copyright sections when git blame is unavailable" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-copyright-author-fallback", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
            spec.authors = ["Peter H. Boling"]
            spec.email = ["floss@galtzo.com"]
            spec.licenses = ["AGPL-3.0-only"]
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          licenses:
            - AGPL-3.0-only
            - PolyForm-Small-Business-1.0.0
          tokens:
            author:
              given_names: Peter H.
              family_names: Boling
              email: floss@galtzo.com
          templates:
            root: template
            apply: true
            entries:
              - LICENSE.md
              - README.md
          files:
            README.md:
              strategy: accept_template
        YAML
        "README.md" => "# Example\n",
        "template/LICENSE.md.example" => "{KJ|LICENSE_MD_CONTENT}\n\n{KJ|LICENSE_COPYRIGHT_NOTICE}\n",
        "template/README.md.example" => "# Example\n\n## 📄 License\n\n{KJ|README:COPYRIGHT_NOTICE}\n"
      })

      plan = described_class.plan_project(root, env: {})
      license_report = plan[:recipe_reports].find { |report| report.fetch(:relative_path) == "LICENSE.md" }
      readme_report = plan[:recipe_reports].find { |report| report.fetch(:recipe_name) == "template_source_application_README_md" }
      expected_line = "Required Notice: Copyright (c) #{Time.now.utc.year} Peter H. Boling"

      expect(plan.fetch(:facts)).not_to have_key(:copyright)
      expect(license_report.fetch(:final_content)).to include("## Copyright Notice")
      expect(license_report.fetch(:final_content)).to include("- #{expected_line}")
      expect(readme_report.fetch(:final_content)).to include("Copyright holders")
      expect(readme_report.fetch(:final_content)).to include("- #{expected_line}")
    end
  end
end
