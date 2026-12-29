// N-API transport for synchronous operations and asynchronous book preparation. The same module runs in Node for host regression tests.
#ifndef LEXIGLOW_ARK_INTEROP
#include <Cangjie.h>
#endif
#include <limits.h>
#include <math.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#ifdef __OHOS__
#include <napi/native_api.h>
#define CORE "liblexicore.so"
#else
#include <node_api.h>
#define CORE "liblexicore.dylib"
#endif

typedef int64_t (*NumericFn)(int64_t *, double *);
typedef int64_t (*CandidatesFn)(const char *, uint8_t *, int64_t);
typedef int64_t (*PracticeFn)(const double *, int64_t, double *);
typedef struct {
    const char *name;
    uint32_t inputs;
    uint32_t outputs;
    NumericFn call;
} Operation;

static Operation operations[] = {
    {"clock", 5, 4, NULL}, {"answer", 4, 5, NULL}, {"advance", 4, 3, NULL},
    {"review", 11, 10, NULL}, {"strength", 2, 1, NULL}, {"band", 1, 1, NULL},
    {"interval", 1, 1, NULL}, {"quota", 2, 1, NULL}, {"plan", 6, 4, NULL},
    {"progress", 4, 2, NULL}, {"session", 6, 3, NULL}, {"exam", 3, 2, NULL}
};
#define OP_COUNT (sizeof(operations) / sizeof(operations[0]))
static CandidatesFn candidates;
static PracticeFn practice;
static pthread_once_t once = PTHREAD_ONCE_INIT;
static const char *startup_error = "Cannot initialize Cangjie runtime";

static void load_core(void);
static napi_value fail(napi_env env, const char *message);
static bool get_float64_array(napi_env env, napi_value value, size_t *count, double **data)
{
    napi_typedarray_type type;
    size_t raw_length = 0, byte_offset = 0, buf_bytes = 0;
    napi_value arraybuffer = NULL, prop = NULL;
    void *raw_data = NULL;
    uint32_t js_length = 0;
    if (napi_get_typedarray_info(env, value, &type, &raw_length, &raw_data, &arraybuffer, &byte_offset) != napi_ok ||
        type != napi_float64_array ||
        napi_get_named_property(env, value, "length", &prop) != napi_ok ||
        napi_get_value_uint32(env, prop, &js_length) != napi_ok ||
        napi_get_arraybuffer_info(env, arraybuffer, NULL, &buf_bytes) != napi_ok)
        return false;
    // OpenHarmony's napi_get_typedarray_info reports byte length, while Node-API reports element count.
    const size_t n = (size_t)js_length;
    if (byte_offset > buf_bytes || n > (buf_bytes - byte_offset) / sizeof(double))
        return false;
    if (raw_length != n && raw_length != n * sizeof(double))
        return false;
    if (n && !raw_data)
        return false;
    *count = n;
    *data = (double *)raw_data;
    return true;
}
#include "text.h"
#include "book_work.h"

#ifdef LEXIGLOW_ARK_INTEROP
extern int64_t lg_clock(int64_t *, double *);
extern int64_t lg_answer(int64_t *, double *);
extern int64_t lg_advance(int64_t *, double *);
extern int64_t lg_review(int64_t *, double *);
extern int64_t lg_strength(int64_t *, double *);
extern int64_t lg_band(int64_t *, double *);
extern int64_t lg_interval(int64_t *, double *);
extern int64_t lg_quota(int64_t *, double *);
extern int64_t lg_plan(int64_t *, double *);
extern int64_t lg_progress(int64_t *, double *);
extern int64_t lg_session(int64_t *, double *);
extern int64_t lg_exam(int64_t *, double *);
extern int64_t lg_candidates(const char *, uint8_t *, int64_t);
extern int64_t lg_practice(const double *, int64_t, double *);
extern int64_t lg_transform(const char *, const Text *, int64_t, Text **);
extern int64_t lg_docx(const uint8_t *, int64_t, Text **);
extern int64_t lg_history(const double *, int64_t, Text **);
extern int64_t lg_backup_index(const char *, double *, int64_t, const Text *, int64_t, Text **);

static void load_core(void)
{
    static const NumericFn fns[OP_COUNT] = {
        lg_clock, lg_answer, lg_advance, lg_review, lg_strength, lg_band,
        lg_interval, lg_quota, lg_plan, lg_progress, lg_session, lg_exam
    };
    for (size_t i = 0; i < OP_COUNT; ++i) operations[i].call = fns[i];
    candidates = lg_candidates;
    practice = lg_practice;
    transform = lg_transform;
    docx = lg_docx;
    history = lg_history;
    backup_index = lg_backup_index;
    startup_error = NULL;
}
#else
static void load_core(void)
{
    struct RuntimeParam params = {0};
    params.heapParam.heapSize = 256 * 1024; // KB, shared by dictionary indexing and article parsing
    params.logParam.logLevel = RTLOG_ERROR;
    if (InitCJRuntime(&params) != E_OK) return;
    startup_error = "Cannot load " CORE;
    if (LoadCJLibraryWithInit(CORE) != E_OK) return;
    startup_error = "Invalid Cangjie module interface";
    for (size_t i = 0; i < OP_COUNT; ++i) {
        char symbol[64];
        snprintf(symbol, sizeof(symbol), "lg_%s", operations[i].name);
        operations[i].call = (NumericFn)FindCJSymbol(CORE, symbol);
        if (!operations[i].call) return;
    }
    candidates = (CandidatesFn)FindCJSymbol(CORE, "lg_candidates");
    practice = (PracticeFn)FindCJSymbol(CORE, "lg_practice");
    transform = (TransformFn)FindCJSymbol(CORE, "lg_transform");
    docx = (DocxFn)FindCJSymbol(CORE, "lg_docx");
    history = (HistoryFn)FindCJSymbol(CORE, "lg_history");
    backup_index = (IndexFn)FindCJSymbol(CORE, "lg_backup_index");
    if (candidates && practice && transform && docx && history && backup_index) startup_error = NULL;
}
#endif

static napi_value fail(napi_env env, const char *message)
{
    napi_throw_error(env, "LEXIGLOW_CORE", message);
    return NULL;
}

static bool safe_integer(double v)
{
    return isfinite(v) && fabs(v) <= 9007199254740991.0 && (double)(int64_t)v == v;
}

static napi_value numbers(napi_env env, const double *out, size_t count)
{
    napi_value item, result;
    if (napi_create_array_with_length(env, count, &result) != napi_ok)
        return fail(env, "Cannot create result");
    for (size_t i = 0; i < count; ++i) {
        if (napi_create_double(env, out[i], &item) != napi_ok || napi_set_element(env, result, i, item) != napi_ok)
            return fail(env, "Cannot return learning result");
    }
    return result;
}

static napi_value calculate(napi_env env, napi_callback_info info)
{
    size_t argc = 2;
    napi_value args[2], item;
    void *data = NULL;
    uint32_t size;
    int64_t in[12];
    double out[12] = {0};
    if (napi_get_cb_info(env, info, &argc, args, NULL, &data) != napi_ok || argc != 1 || !data)
        return fail(env, "Expected one array");
    const Operation *op = data;
    if (napi_get_array_length(env, args[0], &size) != napi_ok || size != op->inputs || size > 12)
        return fail(env, "Invalid Cangjie input length");
    for (uint32_t i = 0; i < size; ++i) {
        double v;
        if (napi_get_element(env, args[0], i, &item) != napi_ok ||
            napi_get_value_double(env, item, &v) != napi_ok || !safe_integer(v))
            return fail(env, "Expected safe integers");
        in[i] = (int64_t)v;
    }
    pthread_once(&once, load_core);
    if (startup_error) return fail(env, startup_error);
    if (op->call(in, out) != op->outputs) return fail(env, "Invalid learning request");
    return numbers(env, out, op->outputs);
}

static napi_value analyze(napi_env env, napi_callback_info info)
{
    size_t argc = 2, length = 0;
    napi_value args[2];
    double *rows = NULL;
    double out[18] = {0};
    if (napi_get_cb_info(env, info, &argc, args, NULL, NULL) != napi_ok || argc != 1 ||
        !get_float64_array(env, args[0], &length, &rows) ||
        length % 5 || length > 4096 * 5)
        return fail(env, "Invalid practice rows");
    for (size_t i = 0; i < length; ++i) {
        if (!safe_integer(rows[i])) return fail(env, "Invalid practice record");
    }
    pthread_once(&once, load_core);
    if (startup_error) return fail(env, startup_error);
    const int64_t count = practice(rows, length / 5, out);
    if (count < 13 || count > 18) return fail(env, "Invalid practice result");
    return numbers(env, out, (size_t)count);
}

static napi_value word_candidates(napi_env env, napi_callback_info info)
{
    size_t argc = 2, size = 0;
    napi_value args[2], result;
    char input[81];
    uint8_t out[1024];
    if (napi_get_cb_info(env, info, &argc, args, NULL, NULL) != napi_ok || argc != 1 ||
        napi_get_value_string_utf8(env, args[0], NULL, 0, &size) != napi_ok)
        return fail(env, "Expected a headword");
    if (size >= sizeof(input) || napi_get_value_string_utf8(env, args[0], input, sizeof(input), &size) != napi_ok ||
        memchr(input, 0, size) != NULL) {
        napi_create_string_utf8(env, "", 0, &result);
        return result;
    }
    pthread_once(&once, load_core);
    if (startup_error) return fail(env, startup_error);
    int64_t count = candidates(input, out, sizeof(out));
    if (count < 0 || count > (int64_t)sizeof(out) ||
        napi_create_string_utf8(env, (const char *)out, (size_t)count, &result) != napi_ok)
        return fail(env, "Invalid candidate list");
    return result;
}

static napi_value register_module(napi_env env, napi_value exports)
{
    napi_value prepare_fn;
    if (napi_create_function(env, "prepareBook", NAPI_AUTO_LENGTH, prepare_book, NULL, &prepare_fn) != napi_ok ||
        napi_set_named_property(env, exports, "prepareBook", prepare_fn) != napi_ok)
        return fail(env, "Cannot register book preparation");
    napi_value docx_fn;
    if (napi_create_function(env, "docx", NAPI_AUTO_LENGTH, inspect_docx, NULL, &docx_fn) != napi_ok ||
        napi_set_named_property(env, exports, "docx", docx_fn) != napi_ok)
        return fail(env, "Cannot register DOCX reader");
    napi_value transform_fn;
    if (napi_create_function(env, "transform", NAPI_AUTO_LENGTH, transform_text, NULL, &transform_fn) != napi_ok ||
        napi_set_named_property(env, exports, "transform", transform_fn) != napi_ok)
        return fail(env, "Cannot register text engine");
    napi_value index_fn;
    if (napi_create_function(env, "backupIndex", NAPI_AUTO_LENGTH, inspect_index, NULL, &index_fn) != napi_ok ||
        napi_set_named_property(env, exports, "backupIndex", index_fn) != napi_ok)
        return fail(env, "Cannot register backup index");
    napi_value history_fn;
    if (napi_create_function(env, "history", NAPI_AUTO_LENGTH, inspect_history, NULL, &history_fn) != napi_ok ||
        napi_set_named_property(env, exports, "history", history_fn) != napi_ok)
        return fail(env, "Cannot register backup history");
    napi_value analyze_fn;
    if (napi_create_function(env, "practice", NAPI_AUTO_LENGTH, analyze, NULL, &analyze_fn) != napi_ok ||
        napi_set_named_property(env, exports, "practice", analyze_fn) != napi_ok)
        return fail(env, "Cannot register practice analysis");
    for (size_t i = 0; i <= OP_COUNT; ++i) {
        Operation *op = i < OP_COUNT ? &operations[i] : NULL;
        const char *name = op ? op->name : "candidates";
        napi_value fn;
        if (napi_create_function(env, name, NAPI_AUTO_LENGTH, op ? calculate : word_candidates, op, &fn) != napi_ok ||
            napi_set_named_property(env, exports, name, fn) != napi_ok)
            return fail(env, "Cannot register learning engine");
    }
    return exports;
}

#ifdef LEXIGLOW_ARK_INTEROP
napi_value lexiglow_register_ohos(napi_env env, napi_value exports)
{
    return register_module(env, exports);
}
#elif defined(__OHOS__)
NAPI_MODULE_X(lexiglow, register_module, NULL, 0)
#else
NAPI_MODULE(lexiglow, register_module)
#endif
