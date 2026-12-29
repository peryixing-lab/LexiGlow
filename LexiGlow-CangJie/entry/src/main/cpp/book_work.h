// No JS handles or borrowed backing stores are used on the worker. All
// input strings are copied before queuing, and each job owns both buffers.
typedef struct {
    napi_async_work work;
    napi_deferred promise;
    Text *input;
    Text *output;
    uint32_t count;
    int64_t used;
} BookWork;

static void execute_book(napi_env env, void *data)
{
    (void)env;
    BookWork *job = data;
    job->used = transform("bookTask", job->input, job->count, &job->output);
    release_fields(job->input, job->count);
    job->input = NULL;
}

static void complete_book(napi_env env, napi_status status, void *data)
{
    BookWork *job = data;
    napi_value result = NULL, error = NULL, message;
    if (status == napi_ok && job->used >= 0) {
        result = return_fields(env, job->used, job->output);
        job->output = NULL;
    }
    if (result) {
        napi_resolve_deferred(env, job->promise, result);
    } else {
        bool pending = false;
        napi_is_exception_pending(env, &pending);
        if (pending) {
            napi_get_and_clear_last_exception(env, &error);
        } else {
            const char *why = job->used < 0 && job->output ? job->output[0].data : "词书预处理未完成";
            if (napi_create_string_utf8(env, why, NAPI_AUTO_LENGTH, &message) == napi_ok)
                napi_create_error(env, NULL, message, &error);
        }
        if (error) napi_reject_deferred(env, job->promise, error);
    }
    release_fields(job->input, job->count);
    release_fields(job->output, job->used < 0 ? 1 : (size_t)job->used);
    napi_delete_async_work(env, job->work);
    free(job);
}

static napi_value prepare_book(napi_env env, napi_callback_info info)
{
    napi_value args[2], name, promise;
    uint32_t count;
    size_t argc = 2;
    if (napi_get_cb_info(env, info, &argc, args, NULL, NULL) != napi_ok || argc != 1 ||
        napi_get_array_length(env, args[0], &count) != napi_ok || count == 0 || count > 100004)
        return fail(env, "Invalid book task");
    pthread_once(&once, load_core);
    if (startup_error) return fail(env, startup_error);
    BookWork *job = calloc(1, sizeof(BookWork));
    if (!job) return fail(env, "Cannot allocate book task");
    job->count = count;
    job->input = copy_fields(env, args[0], count);
    if (!job->input ||
        napi_create_string_utf8(env, "LexiGlowBook", NAPI_AUTO_LENGTH, &name) != napi_ok ||
        napi_create_promise(env, &job->promise, &promise) != napi_ok ||
        napi_create_async_work(env, NULL, name, execute_book, complete_book, job, &job->work) != napi_ok ||
        napi_queue_async_work(env, job->work) != napi_ok) {
        if (job->work) napi_delete_async_work(env, job->work);
        release_fields(job->input, count);
        free(job);
        return fail(env, "Cannot queue book task");
    }
    return promise;
}
