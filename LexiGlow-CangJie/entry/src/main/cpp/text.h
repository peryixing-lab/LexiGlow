// Length-delimited UTF-8. The input belongs to this adapter, the returned
// buffers use the platform allocator and are released after the N-API copy.
#include <stdlib.h>
typedef struct { char *data; int64_t bytes; } Text;
typedef int64_t (*TransformFn)(const char *, const Text *, int64_t, Text **);
static TransformFn transform;
enum { MAX_FIELDS = 600000, MAX_BYTES = 64 * 1024 * 1024 };

static void release_fields(Text *fields, size_t count)
{
    if (!fields) return;
    for (size_t i = 0; i < count; ++i) free(fields[i].data);
    free(fields);
}

typedef int64_t (*DocxFn)(const uint8_t *, int64_t, Text **);
static DocxFn docx;
typedef int64_t (*HistoryFn)(const double *, int64_t, Text **);
static HistoryFn history;

static napi_value return_fields(napi_env env, int64_t n, Text *outputs)
{
    napi_value field, result = NULL;
    if (n < 0) {
        napi_value error = fail(env, outputs ? outputs[0].data : "Cannot transform text");
        release_fields(outputs, 1);
        return error;
    }
    if (n > MAX_FIELDS || (n && !outputs) || napi_create_array_with_length(env, n, &result) != napi_ok) {
        release_fields(outputs, n);
        return fail(env, "Invalid text result");
    }
    for (int64_t i = 0; i < n; ++i) {
        if (napi_create_string_utf8(env, outputs[i].data, outputs[i].bytes, &field) != napi_ok ||
            napi_set_element(env, result, (uint32_t)i, field) != napi_ok) {
            result = fail(env, "Cannot return text");
            break;
        }
    }
    release_fields(outputs, n);
    return result;
}

static napi_value inspect_docx(napi_env env, napi_callback_info info)
{
    size_t argc = 2, length;
    napi_value args[2];
    napi_typedarray_type type;
    void *data;
    if (napi_get_cb_info(env, info, &argc, args, NULL, NULL) != napi_ok || argc != 1 ||
        napi_get_typedarray_info(env, args[0], &type, &length, &data, NULL, NULL) != napi_ok ||
        type != napi_uint8_array || (length && !data) || length > INT64_MAX)
        return fail(env, "Expected a DOCX byte array");
    pthread_once(&once, load_core);
    if (startup_error) return fail(env, startup_error);
    Text *outputs = NULL;
    const int64_t count = docx(data, (int64_t)length, &outputs);
    return return_fields(env, count, outputs);
}

static napi_value inspect_history(napi_env env, napi_callback_info info)
{
    size_t argc = 2, length = 0;
    napi_value args[2];
    double *data = NULL;
    if (napi_get_cb_info(env, info, &argc, args, NULL, NULL) != napi_ok || argc != 1 ||
        !get_float64_array(env, args[0], &length, &data) ||
        !data || length < 13 || length > 2818 || (length - 2) % 11)
        return fail(env, "Invalid history page");
    pthread_once(&once, load_core);
    if (startup_error) return fail(env, startup_error);
    Text *outputs = NULL;
    const int64_t count = history(data, (int64_t)length, &outputs);
    return return_fields(env, count, outputs);
}

// Copy all JS strings before using a typed-array pointer or scheduling work.
// Limit temporary N-API handles even for a 100,000-word dictionary.
static Text *copy_fields(napi_env env, napi_value array, uint32_t count)
{
    size_t remaining = MAX_BYTES;
    Text *fields = calloc(count + 1, sizeof(Text));
    if (!fields) return NULL;
    for (uint32_t start = 0; start < count; start += 256) {
        napi_handle_scope scope;
        if (napi_open_handle_scope(env, &scope) != napi_ok) {
            release_fields(fields, count);
            return NULL;
        }
        for (uint32_t i = start; i < count && i < start + 256; ++i) {
            size_t size, copied;
            napi_value field;
            if (napi_get_element(env, array, i, &field) != napi_ok ||
                napi_get_value_string_utf8(env, field, NULL, 0, &size) != napi_ok || size > remaining ||
                !(fields[i].data = malloc(size + 1)) ||
                napi_get_value_string_utf8(env, field, fields[i].data, size + 1, &copied) != napi_ok || copied != size) {
                napi_close_handle_scope(env, scope);
                release_fields(fields, count);
                return NULL;
            }
            fields[i].bytes = (int64_t)size;
            remaining -= size;
        }
        napi_close_handle_scope(env, scope);
    }
    return fields;
}

static bool action_name(napi_env env, napi_value arg, char *name, size_t capacity)
{
    size_t size;
    return napi_get_value_string_utf8(env, arg, NULL, 0, &size) == napi_ok && size < capacity &&
        napi_get_value_string_utf8(env, arg, name, capacity, &size) == napi_ok && strlen(name) == size;
}

typedef int64_t (*IndexFn)(const char *, double *, int64_t, const Text *, int64_t, Text **);
static IndexFn backup_index;

static napi_value inspect_index(napi_env env, napi_callback_info info)
{
    size_t argc = 4, length = 0;
    napi_value args[4], result;
    uint32_t count;
    double *data = NULL;
    char name[32];
    if (napi_get_cb_info(env, info, &argc, args, NULL, NULL) != napi_ok || argc != 3 ||
        !action_name(env, args[0], name, sizeof(name)) ||
        napi_get_array_length(env, args[2], &count) != napi_ok || count > 300000)
        return fail(env, "Invalid index arguments");
    pthread_once(&once, load_core);
    if (startup_error) return fail(env, startup_error);
    Text *labels = copy_fields(env, args[2], count), *error = NULL;
    if (!labels) return fail(env, "Expected bounded UTF-8 labels");
    if (!get_float64_array(env, args[1], &length, &data) || length > 1200000) {
        release_fields(labels, count);
        return fail(env, "Invalid index buffer");
    }
    const int64_t used = backup_index(name, data, (int64_t)length, labels, count, &error);
    release_fields(labels, count);
    if (used < 0) return return_fields(env, used, error);
    if ((size_t)used > length || napi_create_int64(env, used, &result) != napi_ok)
        return fail(env, "Invalid backup index result");
    return result;
}

static napi_value transform_text(napi_env env, napi_callback_info info)
{
    size_t argc = 3;
    char name[80];
    napi_value args[3];
    uint32_t count;
    if (napi_get_cb_info(env, info, &argc, args, NULL, NULL) != napi_ok || argc != 2 ||
        !action_name(env, args[0], name, sizeof(name)) ||
        napi_get_array_length(env, args[1], &count) != napi_ok || count > MAX_FIELDS)
        return fail(env, "Invalid text operation or field count");

    pthread_once(&once, load_core);
    if (startup_error) return fail(env, startup_error);
    Text *inputs = copy_fields(env, args[1], count), *outputs = NULL;
    if (!inputs) return fail(env, "Expected bounded UTF-8 fields");
    int64_t n = transform(name, inputs, count, &outputs);
    release_fields(inputs, count);
    return return_fields(env, n, outputs);
}
