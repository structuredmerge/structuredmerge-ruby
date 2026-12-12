# frozen_string_literal: true

require_relative "spec_helper"

RSpec.describe TreeHaver::GrammarFinder do
  before do
    allow(TreeHaver::Backends::Tslp).to receive(:require).with("tree_sitter_language_pack").and_return(false)
  end

  describe "#available?" do
    it "uses the TSLP parser backend without requiring a cached shared library" do
      stub_const("TreeSitterLanguagePack", Module.new)
      allow(TreeSitterLanguagePack).to receive(:has_language).with("cold_cache_toml").and_return(true)
      allow(TreeHaver::Backends::Tslp).to receive(:available?).and_return(true)
      allow(TreeHaver::Backends::Tslp).to receive(:parser_available_for?).with(:cold_cache_toml).and_return(true)

      finder = described_class.new(:cold_cache_toml)

      expect(finder).to be_available
    end
  end

  describe "#register!" do
    it "registers a TSLP backend module when the language pack parser is available" do
      stub_const("TreeSitterLanguagePack", Module.new)
      allow(TreeSitterLanguagePack).to receive(:has_language).with("cold_cache_json").and_return(true)
      allow(TreeHaver::Backends::Tslp).to receive(:available?).and_return(true)
      allow(TreeHaver::Backends::Tslp).to receive(:parser_available_for?).with(:cold_cache_json).and_return(true)

      finder = described_class.new(:cold_cache_json)

      expect(finder.register!).to be(true)
      expect(TreeHaver.registered_languages(:cold_cache_json)).to include(
        tslp: include(
          backend_module: TreeHaver::Backends::Tslp,
          gem_name: "tree_sitter_language_pack"
        )
      )
    end

    it "does not require shared-library cache discovery for TSLP registration" do
      stub_const("TreeSitterLanguagePack", Module.new)
      allow(TreeSitterLanguagePack).to receive(:has_language).with("cold_cache_markdown").and_return(true)
      allow(TreeHaver::Backends::Tslp).to receive(:available?).and_return(true)
      allow(TreeHaver::Backends::Tslp).to receive(:parser_available_for?).with(:cold_cache_markdown).and_return(true)

      finder = described_class.new(:cold_cache_markdown)
      allow(finder).to receive(:find_library_path).and_raise(
        TreeHaver::NotAvailable,
        "shared-library cache is intentionally empty"
      )

      expect(finder.register!(raise_on_missing: true)).to be(true)
      parser = TreeHaver.with_backend("tslp") { TreeHaver.parser_for(:cold_cache_markdown) }

      expect(parser).to be_a(TreeHaver::Backends::Tslp::Parser)
      expect(finder).not_to have_received(:find_library_path)
    end

    it "does not register TSLP when the language smoke parse fails" do
      stub_const("TreeSitterLanguagePack", Module.new)
      allow(TreeSitterLanguagePack).to receive(:has_language).with("cold_cache_bad_json").and_return(true)
      allow(TreeHaver::Backends::Tslp).to receive(:available?).and_return(true)
      allow(TreeHaver::Backends::Tslp).to receive(:parser_available_for?).with(:cold_cache_bad_json).and_return(false)

      finder = described_class.new(:cold_cache_bad_json)
      allow(finder).to receive(:find_library_path).and_return(nil)

      expect(finder.register!).to be(false)
      expect(TreeHaver.registered_languages(:cold_cache_bad_json)).not_to include(:tslp)
    end
  end
end
