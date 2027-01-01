#!/bin/bash
set -euo pipefail

# Use the same mainline commit for a multi-commit push and a later manual deploy.
cd "$(git rev-parse --show-toplevel)"
git log -1 --first-parent --format=%H -- Website package.json pnpm-lock.yaml pnpm-workspace.yaml \
  .github/actions/check-website .github/scripts/website-release.sh \
  .github/workflows/ci.yml .github/workflows/deploy-website.yml
