/*
 * NAPI bridge for the Fountain HarmonyOS showcase host.
 * Only depends on NAPI + hilog; the Cangjie host library is loaded lazily via
 * dlopen inside start() so that module registration and diagnostics work even
 * if the native stack fails to load.
 */
#include <cstdarg>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>

#include <dlfcn.h>
#include <hilog/log.h>
#include <napi/native_api.h>

static bool g_runtimeReady = false;
static char g_lastMessage[1024] = "init";

using StartFn = int32_t (*)(uint64_t, int64_t, int64_t, double);
using InitFn = int32_t (*)(int64_t, int64_t, double);
using BindFn = int32_t (*)(uint64_t);
using RenderFn = int32_t (*)();
using ResizeFn = int32_t (*)(int64_t, int64_t, double);
using StopFn = void (*)();
using TouchFn = void (*)(int32_t, double, double);
using KeyFn = void (*)(bool, int32_t);
using TickFn = void (*)();
using IsRunningFn = int32_t (*)();
using PresentCountFn = int64_t (*)();
using SemCountFn = int64_t (*)();
using CopyTextFn = int64_t (*)(uint8_t*, int64_t);
using RuntimeInitFn = void (*)(void);
using SetArgsFn = void (*)(int, char**);

static void* g_host = nullptr;
static StartFn g_start = nullptr;
static InitFn g_init = nullptr;
static BindFn g_bind = nullptr;
static RenderFn g_render = nullptr;
static ResizeFn g_resize = nullptr;
static StopFn g_stop = nullptr;
static TouchFn g_touch = nullptr;
static KeyFn g_key = nullptr;
static TickFn g_tick = nullptr;
static IsRunningFn g_isRunning = nullptr;
static PresentCountFn g_presentedFrames = nullptr;
static SemCountFn g_semanticsCount = nullptr;
static CopyTextFn g_diagCopy = nullptr;
static CopyTextFn g_errorCopy = nullptr;
static RuntimeInitFn g_runtimeInit = nullptr;
static SetArgsFn g_setArgs = nullptr;

using LoadWithInitFn = int (*)(const char*);
using FindSymFn = void* (*)(const char*, const char*);
static LoadWithInitFn g_loadWithInit = nullptr;
static FindSymFn g_findSym = nullptr;
static char g_libDir[512] = "";
static char g_hostPath[640] = "";

static void LogLine(const char* fmt, ...)
{
    char buf[1024];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(buf, sizeof(buf), fmt, ap);
    va_end(ap);
    OH_LOG_Print(LOG_APP, LOG_INFO, 0xD001, "Fountain", "%{public}s", buf);
}

static napi_value Int32Value(napi_env env, int32_t v)
{
    napi_value result = nullptr;
    napi_create_int32(env, v, &result);
    return result;
}

static napi_value Int64Value(napi_env env, int64_t v)
{
    napi_value result = nullptr;
    napi_create_int64(env, v, &result);
    return result;
}

static napi_value UndefinedValue(napi_env env)
{
    napi_value result = nullptr;
    napi_get_undefined(env, &result);
    return result;
}

static napi_value StringValue(napi_env env, const char* text)
{
    napi_value result = nullptr;
    napi_create_string_utf8(env, text, strlen(text), &result);
    return result;
}

static void ReadCangjieText(int64_t (*copyFn)(uint8_t*, int64_t), char* out, size_t cap)
{
    if (copyFn == nullptr) {
        out[0] = 0;
        return;
    }
    out[0] = 0;
    copyFn(reinterpret_cast<uint8_t*>(out), static_cast<int64_t>(cap) - 1);
}

template <typename T>
static T Resolve(void* handle, const char* name)
{
    void* sym = dlsym(handle, name);
    LogLine("dlsym %s -> %s", name, sym != nullptr ? "ok" : "null");
    return reinterpret_cast<T>(sym);
}

template <typename T>
static T ResolveHost(const char* libPath, const char* name)
{
    void* sym = g_findSym != nullptr ? g_findSym(libPath, name) : nullptr;
    LogLine("FindCJSymbol %s -> %s", name, sym != nullptr ? "ok" : "null");
    return reinterpret_cast<T>(sym);
}

static bool ResolveOwnLibDir()
{
    if (g_libDir[0] != 0) {
        return true;
    }
    Dl_info info;
    bool located = false;
    if (dladdr(reinterpret_cast<void*>(&ResolveOwnLibDir), &info) != 0 && info.dli_fname != nullptr) {
        LogLine("own lib name=%s", info.dli_fname);
        const char* slash = strrchr(info.dli_fname, '/');
        if (slash != nullptr) {
            size_t dirLen = static_cast<size_t>(slash - info.dli_fname);
            if (dirLen > 0 && dirLen < sizeof(g_libDir)) {
                memcpy(g_libDir, info.dli_fname, dirLen);
                g_libDir[dirLen] = 0;
                located = true;
            }
        }
    }
    if (!located) {
        /* HarmonyOS 应用沙箱内 native 库目录（dladdr 仅给 soname 时的回退） */
        snprintf(g_libDir, sizeof(g_libDir), "%s", "/data/storage/el1/bundle/libs/arm64");
    }
    snprintf(g_hostPath, sizeof(g_hostPath), "%s/libf_gui_showcase_ohos@fountain.so", g_libDir);
    LogLine("own lib dir=%s", g_libDir);
    return true;
}

static bool LoadRuntime()
{
    if (g_runtimeInit != nullptr) {
        return true;
    }
    if (!ResolveOwnLibDir()) {
        snprintf(g_lastMessage, sizeof(g_lastMessage), "cannot locate own lib dir");
        return false;
    }
    char rtPath[640];
    snprintf(rtPath, sizeof(rtPath), "%s/libcangjie-runtime.so", g_libDir);
    LogLine("runtime dlopen begin: %s", rtPath);
    void* rt = dlopen(rtPath, RTLD_NOW | RTLD_GLOBAL);
    if (rt == nullptr) {
        const char* err = dlerror();
        LogLine("runtime dlopen fail: %s", err != nullptr ? err : "(null)");
        snprintf(g_lastMessage, sizeof(g_lastMessage), "runtime dlopen fail: %s", err != nullptr ? err : "(null)");
        return false;
    }
    LogLine("runtime dlopen ok");
    g_runtimeInit = Resolve<RuntimeInitFn>(rt, "CJ_MRT_CjRuntimeInit");
    g_setArgs = Resolve<SetArgsFn>(rt, "CJ_MRT_SetCommandLineArgs");
    g_loadWithInit = Resolve<LoadWithInitFn>(rt, "LoadCJLibraryWithInit");
    g_findSym = Resolve<FindSymFn>(rt, "FindCJSymbol");
    return g_runtimeInit != nullptr && g_loadWithInit != nullptr && g_findSym != nullptr;
}

static bool LoadHost()
{
    if (g_host != nullptr) {
        return true;
    }
    if (!LoadRuntime()) {
        return false;
    }
    LogLine("host load begin: %s", g_hostPath);
    int lrc = g_loadWithInit(g_hostPath);
    LogLine("LoadCJLibraryWithInit rc=%d", lrc);
    if (lrc != 0) {
        snprintf(g_lastMessage, sizeof(g_lastMessage), "LoadCJLibraryWithInit rc=%d", lrc);
        return false;
    }
    g_host = reinterpret_cast<void*>(1);
    g_start = ResolveHost<StartFn>(g_hostPath, "fv_showcase_start");
    g_init = ResolveHost<InitFn>(g_hostPath, "fv_showcase_init");
    g_bind = ResolveHost<BindFn>(g_hostPath, "fv_showcase_bind");
    g_render = ResolveHost<RenderFn>(g_hostPath, "fv_showcase_render");
    g_resize = ResolveHost<ResizeFn>(g_hostPath, "fv_showcase_resize");
    g_stop = ResolveHost<StopFn>(g_hostPath, "fv_showcase_stop");
    g_touch = ResolveHost<TouchFn>(g_hostPath, "fv_showcase_touch");
    g_key = ResolveHost<KeyFn>(g_hostPath, "fv_showcase_key");
    g_tick = ResolveHost<TickFn>(g_hostPath, "fv_showcase_tick");
    g_isRunning = ResolveHost<IsRunningFn>(g_hostPath, "fv_showcase_is_running");
    g_presentedFrames = ResolveHost<PresentCountFn>(g_hostPath, "fv_showcase_presented_frames");
    g_semanticsCount = ResolveHost<SemCountFn>(g_hostPath, "fv_showcase_semantics_count");
    g_diagCopy = ResolveHost<CopyTextFn>(g_hostPath, "fv_showcase_diag_copy");
    g_errorCopy = ResolveHost<CopyTextFn>(g_hostPath, "fv_showcase_error_copy");
    return g_init != nullptr && g_bind != nullptr && g_render != nullptr;
}

static void EnsureCangjieRuntime()
{
    if (g_runtimeReady) {
        return;
    }
    LogLine("runtime init begin");
    if (g_runtimeInit != nullptr) {
        g_runtimeInit();
        static char arg0[] = "fountain";
        static char* argv[] = { arg0, nullptr };
        if (g_setArgs != nullptr) {
            g_setArgs(1, argv);
        }
    }
    LogLine("runtime init done");
    g_runtimeReady = true;
}

static napi_value Start(napi_env env, napi_callback_info info)
{
    size_t argc = 4;
    napi_value args[4] = { nullptr, nullptr, nullptr, nullptr };
    if (napi_get_cb_info(env, info, &argc, args, nullptr, nullptr) != napi_ok || argc < 4) {
        LogLine("Start: bad argc=%zu", argc);
        snprintf(g_lastMessage, sizeof(g_lastMessage), "Start: bad args");
        return Int32Value(env, -100);
    }
    char surfaceBuf[64] = { 0 };
    size_t surfaceLen = 0;
    if (napi_get_value_string_utf8(env, args[0], surfaceBuf, sizeof(surfaceBuf) - 1, &surfaceLen) != napi_ok) {
        LogLine("Start: surfaceId is not a string");
        snprintf(g_lastMessage, sizeof(g_lastMessage), "Start: surfaceId not a string");
        return Int32Value(env, -101);
    }
    double width = 0.0;
    double height = 0.0;
    double dpr = 1.0;
    napi_get_value_double(env, args[1], &width);
    napi_get_value_double(env, args[2], &height);
    napi_get_value_double(env, args[3], &dpr);
    if (width <= 0.0 || height <= 0.0 || dpr <= 0.0) {
        LogLine("Start: bad size %f x %f dpr %f", width, height, dpr);
        snprintf(g_lastMessage, sizeof(g_lastMessage), "Start: bad size");
        return Int32Value(env, -102);
    }
    uint64_t surfaceId = 0;
    if (surfaceLen > 0) {
        surfaceId = strtoull(surfaceBuf, nullptr, 10);
    }
    LogLine("Start: surfaceId=%s (%llu) size=%fx%f dpr=%f", surfaceBuf, (unsigned long long)surfaceId, width,
        height, dpr);
    if (surfaceId == 0) {
        snprintf(g_lastMessage, sizeof(g_lastMessage), "Start: invalid surfaceId=%s", surfaceBuf);
        return Int32Value(env, -103);
    }
    if (!LoadRuntime()) {
        return Int32Value(env, -104);
    }
    EnsureCangjieRuntime();
    if (!LoadHost()) {
        return Int32Value(env, -106);
    }
    int32_t rc = 0;
    char diag[512];
    char err[512];
    if (g_init != nullptr && g_bind != nullptr && g_render != nullptr) {
        rc = g_init(static_cast<int64_t>(width), static_cast<int64_t>(height), dpr);
        ReadCangjieText(g_diagCopy, diag, sizeof(diag));
        ReadCangjieText(g_errorCopy, err, sizeof(err));
        LogLine("stage init rc=%d diag=%s err=%s", rc, diag, err);
        if (rc == 0) {
            rc = g_bind(surfaceId);
            ReadCangjieText(g_diagCopy, diag, sizeof(diag));
            ReadCangjieText(g_errorCopy, err, sizeof(err));
            LogLine("stage bind rc=%d diag=%s err=%s", rc, diag, err);
        }
        if (rc == 0) {
            rc = g_render();
            ReadCangjieText(g_diagCopy, diag, sizeof(diag));
            ReadCangjieText(g_errorCopy, err, sizeof(err));
            LogLine("stage render rc=%d diag=%s err=%s", rc, diag, err);
        }
        if (rc == 2) {
            /* bind 失败（未取得 native window）返回 2 与旧行为一致 */
        }
    } else {
        rc = g_start(surfaceId, static_cast<int64_t>(width), static_cast<int64_t>(height), dpr);
        ReadCangjieText(g_diagCopy, diag, sizeof(diag));
        ReadCangjieText(g_errorCopy, err, sizeof(err));
        LogLine("stage start rc=%d diag=%s err=%s", rc, diag, err);
    }
    ReadCangjieText(g_diagCopy, diag, sizeof(diag));
    ReadCangjieText(g_errorCopy, err, sizeof(err));
    if (err[0] != 0) {
        snprintf(g_lastMessage, sizeof(g_lastMessage), "rc=%d diag=%s err=%s", rc, diag, err);
    } else {
        snprintf(g_lastMessage, sizeof(g_lastMessage), "rc=%d diag=%s", rc, diag);
    }
    LogLine("Start: %s", g_lastMessage);
    return Int32Value(env, rc);
}

static napi_value Resize(napi_env env, napi_callback_info info)
{
    size_t argc = 3;
    napi_value args[3] = { nullptr, nullptr, nullptr };
    if (napi_get_cb_info(env, info, &argc, args, nullptr, nullptr) != napi_ok || argc < 3) {
        return Int32Value(env, -100);
    }
    double width = 0.0;
    double height = 0.0;
    double dpr = 1.0;
    napi_get_value_double(env, args[0], &width);
    napi_get_value_double(env, args[1], &height);
    napi_get_value_double(env, args[2], &dpr);
    if (width <= 0.0 || height <= 0.0 || dpr <= 0.0) {
        return Int32Value(env, -102);
    }
    if (!g_runtimeReady || g_resize == nullptr) {
        LogLine("Resize: not ready");
        return Int32Value(env, -3);
    }
    int32_t rc = g_resize(static_cast<int64_t>(width), static_cast<int64_t>(height), dpr);
    char diag[512];
    char err[512];
    ReadCangjieText(g_diagCopy, diag, sizeof(diag));
    ReadCangjieText(g_errorCopy, err, sizeof(err));
    snprintf(g_lastMessage, sizeof(g_lastMessage), "resize rc=%d diag=%s err=%s", rc, diag, err);
    LogLine("Resize: w=%f h=%f dpr=%f rc=%d err=%s", width, height, dpr, rc, err);
    return Int32Value(env, rc);
}

static napi_value Stop(napi_env env, napi_callback_info info)
{
    (void)info;
    if (g_runtimeReady && g_stop != nullptr) {
        g_stop();
    }
    return UndefinedValue(env);
}

static napi_value Touch(napi_env env, napi_callback_info info)
{
    size_t argc = 3;
    napi_value args[3] = { nullptr, nullptr, nullptr };
    if (napi_get_cb_info(env, info, &argc, args, nullptr, nullptr) != napi_ok || argc < 3) {
        return UndefinedValue(env);
    }
    int32_t action = 0;
    double x = 0.0;
    double y = 0.0;
    napi_get_value_int32(env, args[0], &action);
    napi_get_value_double(env, args[1], &x);
    napi_get_value_double(env, args[2], &y);
    if (g_runtimeReady && g_touch != nullptr) {
        g_touch(action, x, y);
    }
    return UndefinedValue(env);
}

static napi_value Key(napi_env env, napi_callback_info info)
{
    size_t argc = 2;
    napi_value args[2] = { nullptr, nullptr };
    if (napi_get_cb_info(env, info, &argc, args, nullptr, nullptr) != napi_ok || argc < 2) {
        return UndefinedValue(env);
    }
    bool down = false;
    int32_t code = 0;
    napi_get_value_bool(env, args[0], &down);
    napi_get_value_int32(env, args[1], &code);
    if (g_runtimeReady && g_key != nullptr) {
        g_key(down, code);
    }
    return UndefinedValue(env);
}

static napi_value Tick(napi_env env, napi_callback_info info)
{
    (void)info;
    if (g_runtimeReady && g_tick != nullptr) {
        g_tick();
    }
    return UndefinedValue(env);
}

static napi_value IsRunning(napi_env env, napi_callback_info info)
{
    (void)info;
    return Int32Value(env, (g_runtimeReady && g_isRunning != nullptr) ? g_isRunning() : 0);
}

static napi_value PresentedFrames(napi_env env, napi_callback_info info)
{
    (void)info;
    return Int64Value(env, (g_runtimeReady && g_presentedFrames != nullptr) ? g_presentedFrames() : 0);
}

static napi_value SemanticsCount(napi_env env, napi_callback_info info)
{
    (void)info;
    return Int64Value(env, (g_runtimeReady && g_semanticsCount != nullptr) ? g_semanticsCount() : 0);
}

static napi_value LastMessage(napi_env env, napi_callback_info info)
{
    (void)info;
    char msg[1024];
    snprintf(msg, sizeof(msg), "%s", g_lastMessage);
    if (g_runtimeReady) {
        char err[512];
        ReadCangjieText(g_errorCopy, err, sizeof(err));
        if (err[0] != 0) {
            size_t used = strlen(msg);
            snprintf(msg + used, sizeof(msg) - used, " | err=%s", err);
        }
    }
    return StringValue(env, msg);
}

static napi_value Init(napi_env env, napi_value exports)
{
    LogLine("module init");
    napi_property_descriptor desc[] = {
        { "start", nullptr, Start, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "resize", nullptr, Resize, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "stop", nullptr, Stop, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "touch", nullptr, Touch, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "key", nullptr, Key, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "tick", nullptr, Tick, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "isRunning", nullptr, IsRunning, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "presentedFrames", nullptr, PresentedFrames, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "semanticsCount", nullptr, SemanticsCount, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "lastMessage", nullptr, LastMessage, nullptr, nullptr, nullptr, napi_default, nullptr },
    };
    napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
    return exports;
}

static napi_module g_fountainModule = {
    1,
    0,
    nullptr,
    Init,
    "fountainview",
    nullptr,
    { 0 },
};

extern "C" __attribute__((constructor)) void RegisterFountainViewModule(void)
{
    OH_LOG_Print(LOG_APP, LOG_INFO, 0xD001, "Fountain", "%{public}s", "bridge constructor");
    napi_module_register(&g_fountainModule);
}
