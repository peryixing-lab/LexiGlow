package lexiglow

import lexicore.strengthBand
import ohos.ark_interop.*
import ohos.ark_interop_helper.arktsValuetoNapiValue

foreign func lexiglow_register_ohos(env: napi_env, exports: napi_value): napi_value

// Register the native module through HarmonyOS's ark_interop loader so
// liblexiglow.so runs inside the system cjsdk linker namespace.
let EXPORT_LEXIGLOW = JSModule.registerModule { context, exports =>
    let _ = strengthBand(0)
    let env = context.getNapiEnv()
    let rawExports = arktsValuetoNapiValue(env, exports.toJSValue())
    unsafe { lexiglow_register_ohos(env, rawExports) }
}
