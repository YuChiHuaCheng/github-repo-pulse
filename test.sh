#!/bin/zsh
set -euo pipefail
TASK_DIR="${0:A:h}"
TEST_BIN=$(mktemp -t githubrepopulse-tests)
trap 'rm -f "$TEST_BIN"' EXIT

xcrun swiftc -parse-as-library \
  "$TASK_DIR/Sources/GitHubModels.swift" \
  "$TASK_DIR/Tests/GitHubModelsTests.swift" \
  -o "$TEST_BIN"
"$TEST_BIN"

xcrun swiftc -parse-as-library \
  "$TASK_DIR/Sources/GitHubModels.swift" \
  "$TASK_DIR/Sources/WidgetShared.swift" \
  "$TASK_DIR/Tests/WidgetSharedTests.swift" \
  -o "$TEST_BIN"
"$TEST_BIN"

xcrun swiftc -parse-as-library \
  "$TASK_DIR/Sources/GitHubModels.swift" \
  "$TASK_DIR/Sources/GitHubService.swift" \
  "$TASK_DIR/Tests/GitHubServiceTests.swift" \
  -o "$TEST_BIN"
"$TEST_BIN" "$@"
