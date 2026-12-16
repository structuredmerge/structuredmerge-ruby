# frozen_string_literal: true

RSpec.describe "README FLOSS Funding duplicate repair (#223)" do
  let(:stale_readme) do
    <<~MARKDOWN
      # Project

      <details>
      <summary>Example</summary>

      Body.

      </details>
      ## 🦷 FLOSS Funding

      Intro.

      ### Open Collective for Donors

      [Donor](https://opencollective.com/donor)
      <!-- OPENCOLLECTIVE-ORGANIZATIONS:END -->

      [kettle-readme-backers]: https://example.com/bin/kettle-readme-backers
      ## 🦷 FLOSS Funding

      Intro.

      ### Individual Support

      Support us.

      [kettle-readme-backers]: https://example.com/bin/kettle-readme-backers

      ## Next

      Tail.
    MARKDOWN
  end

  it "keeps only the template-owned section when a stale one hides behind a closing HTML tag" do
    repaired = Kettle::Jem.send(:repair_readme_floss_funding_sections, stale_readme)

    expect(repaired.scan(/^## 🦷 FLOSS Funding$/).length).to eq(1)
    expect(repaired).to include("</details>\n\n## 🦷 FLOSS Funding")
    expect(repaired).not_to include("Open Collective for Donors")
    expect(repaired).not_to include("OPENCOLLECTIVE-ORGANIZATIONS:END")
    expect(repaired.scan(/^\[kettle-readme-backers\]:/).length).to eq(1)
    expect(repaired).to include("### Individual Support", "## Next")
  end

  it "leaves a single section unchanged" do
    readme = "# Project\n\n## 🦷 FLOSS Funding\n\nIntro.\n\n## Next\n"

    expect(Kettle::Jem.send(:repair_readme_floss_funding_sections, readme)).to eq(readme)
  end
end
