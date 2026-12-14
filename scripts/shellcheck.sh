#!/bin/bash
#
# scripts/shellcheck.sh - Linting all all bash scripts, see https://www.shellcheck.net.
#
# Needs ShellCheck installed:
#   sudo apt-get install shellcheck   # Ubuntu
#   brew install shellcheck           # macOS
#
# Distributed under the GNU General Public License version 2 or later
# Copyright (c) 2024 - 2026 Heiko Lübbe and contributors
# https://github.com/muhme/joomla-branches-tester

CDPATH='' cd "$(dirname "$0")/.." || exit 1

if ! command -v shellcheck >/dev/null 2>&1; then
    echo "*** Error: 'shellcheck' command not found, please install it first, see https://www.shellcheck.net." >&2
    exit 1
fi

find scripts -type f | grep -v -e .md -e .py -e .DS_Store | while read -r file; do
    echo "FILE ${file}"
    shellcheck -x "${file}"
done
