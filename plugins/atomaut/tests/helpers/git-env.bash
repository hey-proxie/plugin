#!/usr/bin/env bash
# A git hook or `rebase --exec` exports GIT_DIR and the other variables that
# `git rev-parse --local-env-vars` lists. A fixture's `git init` would then write
# into the repo running the tests instead of the fixture. Load this before any git.
# shellcheck disable=SC2046 # The names are split on purpose: git prints one per line.
unset $(git rev-parse --local-env-vars)
