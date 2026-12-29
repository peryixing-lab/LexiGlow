#!/bin/bash
# Project-local toolchain for Apple Silicon, no modifications to shell startup or DevEco.
set -eo pipefail
cd "$(dirname "$0")/.."
[[ $(uname -sm) == 'Darwin arm64' ]] || { echo "需要 Apple Silicon 版 macOS"; exit 1; }
mkdir -p .toolchains/ohos
work=$(mktemp -d "$PWD/.toolchains/download.XXXXXX")
trap 'rm -rf "$work"' EXIT
fetch_checked() {
    curl --fail --location --show-error --retry 2 --proto '=https' --proto-redir '=https' "$1" -o "$work/$2"
    (cd "$work" && printf '%s  %s\n' "$3" "$2" | shasum -a 256 -c -)
}
if [[ ! -x .toolchains/ohos/cangjie/bin/cjc ]]; then
    fetch_checked 'https://cangjie-lang.cn/v1/files/auth/downLoad?nsId=142267&fileName=cangjie-sdk-mac-aarch64-ohos-1.2.1.tar.gz&objectKey=6af2ec49e4bd101f57762f79' \
        sdk.tgz 30d14878a892113b5c02bddec9497167976bf091b8f7c83faefb9b245ddcd35b
    tar -xzf "$work/sdk.tgz" -C "$work"
    mv "$work/cangjie" .toolchains/ohos/
fi
if [[ ! -f .toolchains/Cangjie.h ]]; then
    fetch_checked 'https://raw.githubusercontent.com/cangjielanguage/cangjie_runtime/v1.2.1/runtime/src/Cangjie.h' \
        Cangjie.h 644244e3806a48846cf3489112092e17f262159db3acb0c069adbdfac748cd38
    mv "$work/Cangjie.h" .toolchains/
fi
.toolchains/ohos/cangjie/bin/cjc --version
