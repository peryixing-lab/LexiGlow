#!/bin/bash
set -eo pipefail
cd "$(dirname "$0")/.."
src=entry/src/main/cangjie/src
binding=entry/src/main/cpp/binding.c
require_host_sdk() {
    export CANGJIE_HOME="${CANGJIE_HOME:-$PWD/.toolchains/ohos/cangjie}"
    export PATH="$CANGJIE_HOME/bin:$CANGJIE_HOME/tools/bin:$PATH"
    export SDKROOT="${SDKROOT:-$(xcrun --sdk macosx --show-sdk-path)}"
    export DYLD_FALLBACK_LIBRARY_PATH="$CANGJIE_HOME/runtime/lib/darwin_aarch64_cjnative:$CANGJIE_HOME/tools/lib:${DYLD_FALLBACK_LIBRARY_PATH:-/usr/local/lib:/usr/lib}"
    if [[ ! -x "$CANGJIE_HOME/bin/cjc" || ! -f .toolchains/Cangjie.h ]]; then
        echo '请先运行 bash tools/setup.sh 安装项目本地仓颉 SDK。' >&2
        exit 1
    fi
}
if [[ "$1" == test ]]; then
    require_host_sdk
    cd entry/src/main/cangjie
    cjpm test
elif [[ "$1" == host ]]; then
    require_host_sdk
    out=target/host
    mkdir -p "$out"
    rt="$CANGJIE_HOME/runtime/lib/darwin_aarch64_cjnative"
    inc="$(dirname "$(command -v node)")/../include/node"
    cjc -p "$src" --output-type=dylib --static-std -o "$out/liblexicore.dylib"
    clang -Wall -Wextra -Werror -I.toolchains -I"$inc" "$binding" -bundle -undefined dynamic_lookup \
      -L"$rt" -lcangjie-runtime -Wl,-rpath,"$rt" -Wl,-rpath,@loader_path -o "$out/lexiglow.node"
elif [[ "$1" == ohos ]]; then
    ndk="${DEVECO_SDK_HOME:-/Applications/DevEco-Studio.app/Contents/sdk}/default/openharmony/native"
    cj_sdk="${DEVECO_CANGJIE_HOME:-}"
    if [[ -z "$cj_sdk" ]]; then
        for cand in "${DEVECO_CANGJIE_PATH:-$HOME/.cangjie-sdk}"/26.0/cangjie "${DEVECO_CANGJIE_PATH:-$HOME/.cangjie-sdk}"/*/cangjie; do
            if [[ -d "$cand/api/lib/linux_ohos_aarch64_cjnative/ohos" && -x "$cand/build-tools/bin/cjc" ]]; then
                cj_sdk="$cand"
                break
            fi
        done
    fi
    if [[ -z "$cj_sdk" || ! -d "$cj_sdk/api/lib/linux_ohos_aarch64_cjnative/ohos" ]]; then
        echo '未找到 HarmonyOS 仓颉 SDK（需要 ohos.ark_interop），请在 DevEco Studio 中安装 Cangjie 插件或设置 DEVECO_CANGJIE_HOME。' >&2
        exit 1
    fi
    export CANGJIE_HOME="$cj_sdk/build-tools"
    export PATH="$CANGJIE_HOME/bin:$CANGJIE_HOME/tools/bin:$PATH"
    export DYLD_FALLBACK_LIBRARY_PATH="$CANGJIE_HOME/runtime/lib/darwin_aarch64_cjnative:$CANGJIE_HOME/tools/lib:${DYLD_FALLBACK_LIBRARY_PATH:-/usr/local/lib:/usr/lib}"
    out=entry/libs/arm64-v8a
    arch=aarch64-linux-ohos
    lib="$ndk/sysroot/usr/lib/$arch"
    ohos_cj="$cj_sdk/api/lib/linux_ohos_aarch64_cjnative/ohos"
    mkdir -p "$out" target/ohos
    rm -f "$out"/*.so "$out"/*.so.*
    # Compile core Cangjie package and emit lexicore.cjo for the interop wrapper.
    cjc -p "$src" --output-type=dylib --dy-std --target="$arch" --sysroot="$ndk/sysroot" \
      -B "$CANGJIE_HOME/third_party/llvm/bin" -B "$lib" \
      -L "$lib" -L "$ndk/llvm/lib/$arch" \
      --link-options="-soname liblexicore.so" \
      --output-dir target/ohos -o liblexicore.so
    # Compile the thin N-API transport without bundling libcangjie-runtime.so;
    # HarmonyOS 7.0 (API 26) provides the cjsdk runtime in its own linker namespace.
    "$ndk/llvm/bin/clang" --target="$arch" --sysroot="$ndk/sysroot" -Wall -Wextra -Werror \
      -DLEXIGLOW_ARK_INTEROP -fPIC -c "$binding" -o target/ohos/binding.o
    cjc -p entry/src/main/cangjie/ohos --output-type=dylib --dy-std --target="$arch" --sysroot="$ndk/sysroot" \
      --import-path target/ohos --import-path "$ohos_cj" \
      -B "$CANGJIE_HOME/third_party/llvm/bin" -B "$lib" \
      -L target/ohos -L "$lib" -L "$ndk/llvm/lib/$arch" -L "$ohos_cj" \
      target/ohos/binding.o -llexicore -lohos.ark_interop -lohos.ark_interop_helper -lace_napi.z \
      --link-options="--allow-shlib-undefined -soname liblexiglow.so" \
      -o target/ohos/liblexiglow.so
    cp target/ohos/liblexicore.so target/ohos/liblexiglow.so "$out/"
    echo "ARM64 liblexicore.so, liblexiglow.so (system cjsdk runtime)"
else
    echo 'Usage: bash tools/native.sh host|test|ohos' >&2
    exit 2
fi
