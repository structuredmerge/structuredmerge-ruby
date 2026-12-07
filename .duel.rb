# frozen_string_literal: true

# Duel's configuration: https://github.com/sferik/duel-ruby/blob/main/docs/configuration.md
#
# Duel follows conventions, so set only what differs: benchmarks are in
# duel/**/*_duel.rb, each version's lib/ is first on the load path, a
# change is compared when it touches lib/ or ext/ (or the benchmarks, this
# file, or the version files), and releases are tagged v*.
#
# kettle-jem creates this file when it is missing, and leaves it alone
# after that, so it is this project's to change.
Duel.configure do |c|
  # Each version runs on the Ruby that its own version file names, so a
  # branch that upgrades Ruby is compared on each version's own Ruby.
  c.ruby = :version_file
  # The monorepo's code lives in gems/*/lib, so watch the whole gems tree
  # (Duel already watches lib/, ext/, the benchmarks, this file, and the
  # version files). Compare a change to the Perf workflow too, which
  # decides how the code is measured.
  c.watch += %w[gems .github/workflows/perf.yml]

  # A pull request with this label accepts a regression.
  c.accept_label = "duel: accept"

  # Compare pushes with the last commit Duel passed, so small regressions
  # accumulate. To accept one, run: git push origin main:duel/passed/main
  c.push_base = :last_passed
end
