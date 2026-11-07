#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
source Scripts/sdk.sh
export MACPOLISH_CLEANUP_HISTORY="$(mktemp -d "${TMPDIR:-/tmp}/macpolish-layout-history.XXXXXX")/cleanup-history.json"
export MACPOLISH_HEALTH_HISTORY="$(mktemp -d "${TMPDIR:-/tmp}/macpolish-layout-health.XXXXXX")/health-history.json"
mkdir -p .build/checks
typeset -a SOURCES
for source in Sources/MacPolish/*.swift; do
  case "$source" in
    */MacPolishApp.swift|*/main.swift) ;;
    *) SOURCES+=("$source") ;;
  esac
done
swiftc -parse-as-library "${SOURCES[@]}" Tests/UILayoutCheck.swift -o .build/checks/UILayoutCheck
.build/checks/UILayoutCheck
