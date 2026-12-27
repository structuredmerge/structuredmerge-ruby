# frozen_string_literal: true

require "spec_helper"

RSpec.describe Prism::Merge::TypedCoreProvider do
  subject(:provider) { registry.fetch("rust.ruby").fetch(:provider) }

  let(:registry) { Ast::Merge::ProviderRegistry.new }

  before do
    allow(Ast::Merge::ProviderRegistry).to receive(:default).and_return(registry)
    Prism::Merge.register_typed_core_provider!
  end

  it "registers the typed Ruby merge profile with the shared provider registry" do
    expect(registry.resolve(provider_id: "rust.ruby", family: :ruby, backend: :rust_prism, operation: :merge3)).to eq(provider)
    expect(registry.resolve(provider_id: "rust.ruby", family: :ruby, operation: :analyze)).to be_nil
  end

  context "with the compiled core" do
    before do
      skip "Compiled core with native Prism registration is unavailable" unless described_class.available?
    end

    it "merges a template addition into the destination using Prism" do
      result = Ast::Merge.dispatch_provider(
        :merge2,
        provider_id: "rust.ruby",
        backend: :rust_prism,
        incoming_source: "gem \"rake\"\n\ngem \"rspec\"\n",
        current_source: "gem \"rspec\"\n"
      )

      expect(result).to include(ok: true, output: "gem \"rake\"\n\ngem \"rspec\"\n")
      expect(result.fetch(:verification)).to include(rust_core: true, output_reparsed: true)
      expect(result.fetch(:profile)).to include(core_profile_id: "kernel.ruby.statements.v1")
    end

    it "applies template preference without adding template-only Gemfile declarations" do
      request = {
        provider_id: "rust.ruby",
        backend: :rust_prism,
        dialect: :gemfile,
        incoming_source: "source 'https://template.example'\ngem 'rake', '~> 13'\ngem 'rspec'\n",
        current_source: "source 'https://current.example'\ngem 'rake', '~> 12'\ngem 'json'\n",
        preference: :template,
        add_template_only_nodes: false
      }

      result = Ast::Merge.dispatch_provider(:merge2, request)
      expect(result).to include(
        ok: true,
        output: "source 'https://template.example'\ngem 'rake', '~> 13'\ngem 'json'\n"
      )
      expect(result.fetch(:verification)).to include(rust_core: true, output_reparsed: true)
    end

    it "keeps both concurrent Gemfile additions when requested" do
      request = {
        base_source: "source \"https://rubygems.org\"\n",
        ours_source: "source \"https://rubygems.org\"\ngem \"rake\"\n",
        theirs_source: "source \"https://rubygems.org\"\ngem \"rspec\"\n"
      }

      conflict = provider.merge3(request)
      expect(conflict).to include(ok: false)
      expect(conflict.fetch(:conflicts)).not_to be_empty
      expect(provider.merge3(request.merge(concurrent_additions: :keep_both))).to include(
        ok: true,
        output: "source \"https://rubygems.org\"\ngem \"rake\"\ngem \"rspec\"\n"
      )
    end
  end
end
