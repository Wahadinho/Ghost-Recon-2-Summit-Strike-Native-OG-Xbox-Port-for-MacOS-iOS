#include <dirent.h>
#include <TargetConditionals.h>
/**
 * Summit Strike port - where things live, and running without a launcher.
 *
 * The exe runs on its own (double click, a shortcut): what the .bat
 * launchers used to set are now defaults here, and the working directory
 * is the exe's, so the game data is found in <exe dir>\game whatever
 * started it. A variable already set (by a launcher, a test script) wins.
 *
 * Everything the port writes goes to the title's own folder,
 * %LOCALAPPDATA%\GhostRecon2SummitStrike -- one per title, so Ghost Recon 2
 * and Summit Strike never mix:
 *   SaveData\      the console's hard disk: saves (UDATA), caches, images
 *   shadercache\   SPIR-V and pipeline caches (vk_glsl.c, vk_backend.c)
 *   ss.ini         the options menu's settings (port_settings.c)
 *   logs\          summitstrike.log (when no console or redirect catches
 *                  stderr; the previous one as .old) and xbox_kernel.log
 */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <windows.h>
#include <shlobj.h>

#include "port_title.h"

static char s_data[MAX_PATH];

/* %LOCALAPPDATA%\GhostRecon2SummitStrike, created on first use. */
const char *ss_data_dir(void)
{
    if (!s_data[0]) {
        char base[MAX_PATH];
        if (SUCCEEDED(SHGetFolderPathA(NULL, CSIDL_LOCAL_APPDATA, NULL, 0, base)))
            snprintf(s_data, sizeof s_data, "%s/%s", base, PORT_DATA_DIR);
        else
            snprintf(s_data, sizeof s_data, "%s", PORT_DATA_DIR);
        SHCreateDirectoryExA(NULL, s_data, NULL);
    }
    return s_data;
}

static void set_default(const char *name, const char *value)
{
    if (!getenv(name))
        _putenv_s(name, value);
}

/* stderr goes nowhere when the exe is started without a console or a
 * redirect (it is a GUI program): then to logs\summitstrike.log. */
static void open_log(const char *logs)
{
    HANDLE h = GetStdHandle(STD_ERROR_HANDLE);
    char path[MAX_PATH], old[MAX_PATH];

    if (h && h != INVALID_HANDLE_VALUE && GetFileType(h) != FILE_TYPE_UNKNOWN)
        return;
    snprintf(path, sizeof path, "%s/%s", logs, PORT_LOG_NAME);
    snprintf(old, sizeof old, "%s/%s.old", logs, PORT_LOG_NAME);
    MoveFileExA(path, old, MOVEFILE_REPLACE_EXISTING);
    if (freopen(path, "w", stderr))
        setvbuf(stderr, NULL, _IONBF, 0);
    if (freopen(path, "a", stdout))
        setvbuf(stdout, NULL, _IONBF, 0);
}

static char s_save[MAX_PATH];

/* The save dir for xbox_path_init (after ss_startup).
 *
 * No migration from %LOCALAPPDATA%\xboxrecomp: that folder was Ghost
 * Recon 2's, and it was already moved into GR2's own SaveData. */
static void save_dir(char *out, size_t n)
{
    snprintf(out, n, "%s/SaveData", ss_data_dir());
}

/* The save dir for xbox_path_init (after ss_startup). */
const char *ss_save_dir(void)
{
    return s_save;
}

void ss_startup(void)
{
    char exe[MAX_PATH], logs[MAX_PATH], klog[MAX_PATH], *slash;

    /* <exe dir> as the working directory: game\ and relative paths resolve
     * there however the exe was started. */
    if (GetModuleFileNameA(NULL, exe, MAX_PATH) && (slash = (strrchr(exe, '/') ? strrchr(exe, '/') : strrchr(exe, '\\')))) {
        *slash = '\0';
        SetCurrentDirectoryA(exe);
    }
#if defined(__APPLE__) && TARGET_OS_IOS
    if (GetFileAttributesA("game/default.xbe") == INVALID_FILE_ATTRIBUTES) {
        const char *home = getenv("HOME");
        if (home) {
            char docs[MAX_PATH];
            snprintf(docs, sizeof docs, "%s/Documents", home);
            SetCurrentDirectoryA(docs);
        }
    }
#endif

    snprintf(logs, sizeof logs, "%s/logs", ss_data_dir());
    SHCreateDirectoryExA(NULL, logs, NULL);
    open_log(logs);
    snprintf(klog, sizeof klog, "%s/xbox_kernel.log", logs);
    set_default("XBOX_KERNEL_LOG", klog);

    /* What the launcher used to set: the Vulkan renderer in the SDL
     * window, the emulated APU, USB pads (and keyboard + mouse), the 60 Hz
     * vblank the movies and the frame pacing run on, two executor threads
     * and the kickoff answered at once. The frame limit, volume and the
     * rest come from ss.ini. */
    set_default("RECOMP_PB_EXEC", "1");
    set_default("RECOMP_WINDOW", "sdl");
    set_default("RECOMP_RENDERER", "vk");
    set_default("RECOMP_AC97_READY", "1");
    set_default("RECOMP_KEYBOARD", "1");
    set_default("RECOMP_MKB", "1");
    set_default("RECOMP_TITLE_KEVENTS", "1");
#if defined(__APPLE__) && !TARGET_OS_IOS
    set_default("VK_ICD_FILENAMES", "/opt/homebrew/etc/vulkan/icd.d/MoltenVK_icd.json");
    set_default("VK_DRIVER_FILES", "/opt/homebrew/etc/vulkan/icd.d/MoltenVK_icd.json");
    set_default("SDL_VULKAN_LIBRARY", "/opt/homebrew/lib/libvulkan.dylib");
#endif
    /* The mouse reaches the stick's full throw at 4 counts a frame (the
     * toolkit's 8 turned the camera barely at all at desk speeds). */
    set_default("RECOMP_MKB_FULL", "4");
    set_default("RECOMP_USB", "1");
    set_default("RECOMP_VBLANK", "1");
    set_default("RECOMP_VK_NOCULL", "1");
    set_default("RECOMP_TRACE_BUDGET", "0");
    set_default("RECOMP_NV2A_KICK_SPIN", "1");
    set_default("RECOMP_PB_THREADS", "2");
    set_default("RECOMP_SS_FRAME_MS", "0");
    set_default("RECOMP_AUDIO_VOLUME", "100");
    set_default("RECOMP_AUDIO_MIXDOWN", "1");
    set_default("SDL_AUDIO_SAMPLES", "2048");
    /* Summit Strike's DirectSound resets the audio hardware unless the effects
     * DSP's heartbeat word (0xFE85A018, read through the pointer at
     * 0x005226E0) holds 0x00CCCCCC; there is no DSP, so the APU keeps it. */
    set_default("RECOMP_APU_EP_HEARTBEAT", "0x5A018");

    save_dir(s_save, sizeof s_save);
}
