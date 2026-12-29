#!/bin/bash
set -eo pipefail
cd "$(dirname "$0")/.."
bash tools/native.sh test
bash tools/native.sh host
export DYLD_LIBRARY_PATH="$PWD/target/host:${DYLD_LIBRARY_PATH:-}"
failed=0
passed=0
for script in tools/test-*.cjs; do
    if node --require ./tools/host-core.cjs "$script"; then
        passed=$((passed + 1))
    else
        echo "FAILED: $script" >&2
        failed=$((failed + 1))
    fi
done
python3 tools/verify_dictionary.py
echo "$passed suites passed, $failed failed"
exit "$failed"
