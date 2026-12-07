# frozen_string_literal: true

# Performance benchmarks for the StructuredMerge family, run by Duel
# (baseline vs candidate; the correctness/effectiveness gate stays with
# the benchmark-dev corpus job in the Current workflow — Duel has no
# notion of merge-outcome correctness, only of speed and memory).
#
# Documents are generated deterministically in setup: large enough for
# merge work to dominate, small enough for tight sampling, and identical
# across baseline and candidate runs.

require "json"
require "json/merge"
require "toml/merge"
require "yaml/merge"
require "commonmarker/merge"

setup do
  keys = (1..400).map do |i|
    ["key_#{i}", {"enabled" => i.even?, "priority" => i, "tags" => ["a#{i}", "b#{i}"]}]
  end
  template_hash = keys.to_h
  destination_hash = keys.to_h.merge(
    "key_42" => {"enabled" => true, "priority" => 99, "tags" => ["override"]},
    "new_section" => {"owner" => "dev", "since" => "8.0"}
  )
  @json_template = JSON.generate(template_hash)
  @json_destination = JSON.generate(destination_hash)

  toml_line = ->(i) { "[section_#{i}]\nenabled = #{i.even?}\npriority = #{i}\ntags = [\"a#{i}\", \"b#{i}\"]\n" }
  @toml_template = (1..200).map(&toml_line).join("\n")
  @toml_destination = (1..200).map do |i|
    i == 42 ? "[section_42]\nenabled = true\npriority = 99\ntags = [\"override\"]\n" : toml_line.call(i)
  end.join("\n")

  yaml_entry = ->(i) { "service_#{i}:\n  enabled: #{i.even?}\n  priority: #{i}\n  tags:\n    - a#{i}\n    - b#{i}\n" }
  @yaml_template = (1..200).map(&yaml_entry).join
  @yaml_destination = (1..200).map do |i|
    i == 42 ? "service_42:\n  enabled: true\n  priority: 99\n  tags:\n    - override\n" : yaml_entry.call(i)
  end.join

  md_section = ->(i) { "## Section #{i}\n\nParagraph #{i} with enough body text to make section parsing meaningful.\n\n- item #{i}a\n- item #{i}b\n\n" }
  @markdown_template = "# Changelog\n\n" + (1..80).map(&md_section).join
  @markdown_destination = "# Changelog\n\n" + (1..80).map do |i|
    i == 42 ? "## Section 42\n\nRewritten body for the merge to absorb.\n\n- item 42a\n- item 42c\n\n" : md_section.call(i)
  end.join
end

duel "json merge: 400-key manifest with one override and one new section" do
  Json::Merge::SmartMerger.new(@json_template, @json_destination).merge
end

duel "toml merge: 200 tables with one rewritten" do
  Toml::Merge::SmartMerger.new(@toml_template, @toml_destination).merge
end

duel "yaml merge: 200 services with one overridden" do
  Yaml::Merge::SmartMerger.new(@yaml_template, @yaml_destination).merge
end

duel "markdown merge: 80 changelog sections with one rewritten" do
  Commonmarker::Merge::SmartMerger.new(@markdown_template, @markdown_destination).merge
end
