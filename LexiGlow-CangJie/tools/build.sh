#!/bin/bash
set -eo pipefail
cd "$(dirname "$0")/.."
studio="${DEVECO_STUDIO_HOME:-/Applications/DevEco-Studio.app/Contents}"
export JAVA_HOME="$studio/jbr/Contents/Home"
export PATH="$studio/tools/node/bin:$studio/tools/ohpm/bin:$JAVA_HOME/bin:$PATH"
export DEVECO_SDK_HOME="$studio/sdk"
target=default
if [[ "$1" == "--ohos-test" ]]; then target=ohosTest; shift; fi
ohpm install
node "$studio/tools/hvigor/bin/hvigorw.js" assembleHap --mode module -p product=default \
  -p "module=entry@$target" -p buildMode=debug --no-daemon "$@"
hap="entry/build/default/outputs/$target/entry-$target-unsigned.hap"
python3 tools/verify-hap.py "$hap"
if [[ "$target" == default ]]; then
    python3 tools/verify-offline-voice.py "$hap"
fi
