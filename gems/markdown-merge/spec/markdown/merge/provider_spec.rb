# frozen_string_literal: true

require 'spec_helper'
require 'markdown/merge/rspec/shared_examples/source_preserving_provider'

RSpec.describe Markdown::Merge::Provider do
  subject(:provider) { Markdown::Merge.merge_provider }

  it 'does not treat a Rust parser or crate as a Rust merge-operation provider' do
    result = Ast::Merge.dispatch_provider(
      :merge3,
      provider_id: 'rust.markdown',
      family: :markdown,
      dialect: :markdown,
      backend: :rust_tslp,
      profile_id: :source_preserving,
      base_source: 'base',
      ours_source: 'ours',
      theirs_source: 'theirs'
    )

    expect(result).to include(operation: :merge3, ok: false)
    expect(result.fetch(:diagnostics)).to include(hash_including(category: :unsupported_capability))
  end

  let(:provider_backend) { :'kreuzberg-language-pack' }
  let(:provider_dialect) { :markdown }
  let(:provider_role) { :workflow }
  let(:legacy_assertion) { -> { Markdown::Merge.parse_markdown("# A\n\ntext\n", 'markdown')[:ok] } }

  it_behaves_like 'Markdown::Merge::SourcePreservingProvider'
end

RSpec.describe 'Markdown::Merge::Provider UTF-8 localized conflicts' do
  it 'keeps localized conflict byte ranges aligned after multi-byte UTF-8 sections' do
    skip_for(
      engine: 'ruby',
      versions: 'head',
      reason: 'Ruby head is permanently unsupported by ' \
        "tree_sitter_language_pack's released-ABI-only native gem policy"
    )
    utf8_base = "# Café\n\nIntro é\n\n# Beta\n\nBase body\n"
    result = Markdown::Merge.merge_provider.merge3(
      base_source: utf8_base,
      ours_source: utf8_base.sub('Base body', 'Ours body'),
      theirs_source: utf8_base.sub('Base body', 'Theirs body')
    )

    expect(result).to include(ok: false)
    expect(result.dig(:render_report, :strategy)).to eq(:section_localized_conflict)
    expect(result.fetch(:conflicted_output)).to eq(
      "# Café\n\nIntro é\n\n<<<<<<< ours\n# Beta\n\nOurs body\n||||||| base\n" \
      "# Beta\n\nBase body\n=======\n# Beta\n\nTheirs body\n>>>>>>> theirs\n"
    )
  end
end
