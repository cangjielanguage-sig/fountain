#include <dlfcn.h>
#include <stddef.h>
#include <stdio.h>
#include <pthread.h>
#include <unistd.h>
#include <android/log.h>
typedef void (*cj_init_fn)(void);
typedef void (*cj_set_args_fn)(int, char**);
typedef void (*cj_start_fn)(void*);
typedef void (*entry_fn)(void*, void*, size_t);
typedef void (*pkg_fn)(void);
#define LOG(...) __android_log_print(ANDROID_LOG_INFO, "FountainShim", __VA_ARGS__)
static pthread_mutex_t g_lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t g_cv = PTHREAD_COND_INITIALIZER;
static int g_ready = 0;
static void* g_rt = NULL;
static void* g_mod = NULL;
static void* g_slot = NULL;

__attribute__((visibility("default"))) void shim_cj_main(void) {
    void* slot = g_slot;
    LOG("in cj main, val=%p", slot ? *(void**)slot : NULL);
    pkg_fn p_if = (pkg_fn)dlsym(g_mod, "_CGP32fountain::f_gui_showcase_androidifHv");
    pkg_fn p_il = (pkg_fn)dlsym(g_mod, "_CGP32fountain::f_gui_showcase_androidilHv");
    pkg_fn p_ii = (pkg_fn)dlsym(g_mod, "_CGP32fountain::f_gui_showcase_androidiiHv");
    LOG("pkg if=%p il=%p ii=%p", (void*)p_if, (void*)p_il, (void*)p_ii);
    if (p_if) { p_if(); LOG("after if: val=%p", slot ? *(void**)slot : NULL); }
    if (p_il) { p_il(); LOG("after il: val=%p", slot ? *(void**)slot : NULL); }
    if (p_ii) { p_ii(); LOG("after ii: val=%p", slot ? *(void**)slot : NULL); }
    pthread_mutex_lock(&g_lock); g_ready = 1; pthread_cond_broadcast(&g_cv); pthread_mutex_unlock(&g_lock);
    for (;;) sleep(3600);
}

static void* rt_thread_main(void* a) {
    (void)a;
    cj_init_fn init = (cj_init_fn)dlsym(g_rt, "CJ_MRT_CjRuntimeInit");
    LOG("init fn=%p", (void*)init);
    if (!init) return NULL;
    init();
    cj_set_args_fn setArgs = (cj_set_args_fn)dlsym(g_rt, "CJ_MRT_SetCommandLineArgs");
    if (setArgs) { char* argv[] = {"fountain-showcase", NULL}; setArgs(1, argv); }
    cj_start_fn start = (cj_start_fn)dlsym(g_rt, "CJ_MRT_CjRuntimeStart");
    if (!start) { LOG("no start fn"); return NULL; }
    start((void*)shim_cj_main);
    LOG("CjRuntimeStart returned");
    return NULL;
}

void ANativeActivity_onCreate(void* activity, void* saved, size_t size) {
    g_rt = dlopen("libcangjie-runtime.so", RTLD_NOW | RTLD_GLOBAL);
    g_mod = dlopen("libf_gui_showcase_android_fountain.so", RTLD_NOW | RTLD_GLOBAL);
    LOG("rt=%p mod=%p", g_rt, g_mod);
    if (!g_rt || !g_mod) return;
    g_slot = dlsym(RTLD_DEFAULT, "_CN19fountain:f_font.ttf19FONT_DEFAULT_LIMITSE");
    pthread_t th; pthread_create(&th, NULL, rt_thread_main, NULL); pthread_detach(th);
    pthread_mutex_lock(&g_lock); while (!g_ready) pthread_cond_wait(&g_cv, &g_lock); pthread_mutex_unlock(&g_lock);
    LOG("after init: val=%p", g_slot ? *(void**)g_slot : NULL);
    entry_fn entry = (entry_fn)dlsym(g_mod, "fountain_showcase_on_create");
    if (!entry) { LOG("dlsym entry: %s", dlerror()); return; }
    LOG("calling entry");
    entry(activity, saved, size);
    LOG("entry returned");
}
