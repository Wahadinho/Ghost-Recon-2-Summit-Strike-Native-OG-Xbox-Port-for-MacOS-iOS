/**
 * Summit Strike - XDK Direct3D (LTCG, recompiled from the XBE's D3D section)
 *
 * The title's own D3D8 writes NV2A pushbuffers, which the runtime's
 * pushbuffer executor (RECOMP_PB_EXEC=1) runs on its poll thread. D3D's fence
 * wait spins on the GPU semaphore at *(device + 0x30), which only advances if
 * the executor knows where it lives. This replaces the fence wait with the
 * "honest" version from xboxrecomp docs/technical/d3d8ltcg-device-context.md.
 *
 * Addresses (Summit Strike, Title ID 0x5553004D, XDK 5849). Found by the
 * opcode shape of the XDK 5849 D3D8 library, which is the same code in both
 * titles but linked at different addresses (the function order differs, so
 * the addresses do not simply shift):
 *   0x00456908  D3D device pointer global (in the D3D section)
 *   0x0044C0B0  D3D_BlockOnTime(fence, flags), ret 8
 *   0x0044BFF0  KickOff(flags), ret 4 -- what BlockOnTime does first when the
 *               fence is the newest one (== device + 0x2C)
 *   0x0007F9FD  the title's frame limiter; its target in ms lives at
 *               0x0059A33C
 *
 * The generated body of 0x0044C0B0 is excluded via manual_functions.json
 * (tools.recomp --manual-functions), so this definition is what every caller
 * links against.
 */

#define RECOMP_GENERATED_CODE
#include "gen/recomp_funcs.h"

#include <stdio.h>
#include <stdlib.h>
#include <windows.h>

#include "port/port_title.h"

#define SS_D3D_DEVICE_PTR   0x00456908u
#define SS_FENCE_WAIT_MS    2000   /* with no GPU progress at all */

extern void nv2a_pb_set_semaphore_target(uint32_t guest_va);

/* Has the GPU (the executor) consumed the pushbuffer up to `fence`?
 * Same test as the original: done once write - fence >= write - gpu_read. */
static int ss_fence_passed(uint32_t dev, uint32_t fence)
{
    uint32_t write = MEM32(dev + 0x2C);
    uint32_t read  = MEM32(MEM32(dev + 0x30));
    return (uint32_t)(write - fence) >= (uint32_t)(write - read);
}

/* The frame-time target: -2 = not read yet, -1 = the title's own, 0 = no
 * limit, else milliseconds. s_title_frame_ms is the title's value, kept the
 * first time it is overridden so "original" can put it back. */
static volatile float s_frame_ms = -2.0f;
static float s_title_frame_ms;

void ss_set_frame_ms(float ms)
{
    s_frame_ms = ms;
}

float ss_get_frame_ms(void)
{
    float v = s_frame_ms;
    if (v == -2.0f) {
        const char *e = getenv("RECOMP_SS_FRAME_MS");
        v = e ? (float)atof(e) : -1.0f;
    }
    return v;
}

/* D3D_BlockOnTime(DWORD fence, DWORD flags) -- ret 8 */
void sub_0044C0B0(void)
{
    static uint32_t s_semaphore_va;
    uint32_t fence = MEM32(esp + 4);
    uint32_t dev   = MEM32(SS_D3D_DEVICE_PTR);

    if (!dev) {
        esp += 12; return;
    }

    {
        /* The title's frame limiter (0x0007F9FD): when the frame took less
         * than *(float *)0x59A33C ms it sleeps the rest. RECOMP_SS_FRAME_MS,
         * or the options menu (ss_set_frame_ms), overrides that target
         * (0 = no limit); logged when it changes. */
        static float last = -1.0f;
        float cur = MEMF(PORT_FRAME_MS_GLOBAL);
        float want = s_frame_ms;
        if (want == -2.0f) {
            const char *e = getenv("RECOMP_SS_FRAME_MS");
            s_frame_ms = want = e ? (float)atof(e) : -1.0f;
        }
        if (want < 0.0f && s_title_frame_ms > 0.0f && cur != s_title_frame_ms)
            MEMF(PORT_FRAME_MS_GLOBAL) = s_title_frame_ms;    /* back to the title's own */
        else if (want >= 0.0f && cur != want && cur > 0.0f) {
            if (s_title_frame_ms <= 0.0f)
                s_title_frame_ms = cur;                 /* remember the original */
            MEMF(PORT_FRAME_MS_GLOBAL) = want;
        }
        int ovr = want >= 0.0f;
        if (cur != last) {
            fprintf(stderr, "  [SS] frame limiter target %.3f ms%s\n", cur,
                    ovr ? " (overridden)" : "");
            last = cur;
        }
    }

    /* Hand the executor the semaphore once; re-check in case D3D moved it
     * (device reset rewrites the field). */
    if (MEM32(dev + 0x30) != s_semaphore_va) {
        s_semaphore_va = MEM32(dev + 0x30);
        nv2a_pb_set_semaphore_target(s_semaphore_va);
        fprintf(stderr, "  [D3D] GPU semaphore at 0x%08X (device 0x%08X)\n",
                s_semaphore_va, dev);
        fflush(stderr);
    }

    if (!ss_fence_passed(dev, fence)) {
        /* Kick off whatever has been written before waiting: the release
         * for this fence may still sit in the unsubmitted part of the
         * pushbuffer. Kicking only when the fence was the newest one left
         * older fences waiting the whole timeout for commands nobody had
         * sent -- several 250 ms stalls a frame, 1-3 FPS in a mission. A
         * kick with nothing new to send costs one register write. */
        /* KickOff itself waits on fences (for ring space) through this very
         * function: kicking from inside that wait recursed until the native
         * stack overflowed. The outer call has already kicked, so the inner
         * one only waits. */
        static __declspec(thread) int s_in_kick;
        if (!s_in_kick) {
            s_in_kick = 1;
            PUSH32(esp, 0);              /* KickOff flags */
            PUSH32(esp, 0x0044C0DFu);   /* return address, as the original */
            sub_0044BFF0();              /* ret 4: pops ret + arg */
            s_in_kick = 0;
        }

        /* Give up only when the GPU has stopped: SS_FENCE_WAIT_MS with its
         * read pointer not moving. A fixed 250 ms from the start gave up on
         * a GPU that was merely busy -- the executor compiling a new vertex
         * program or pipeline can take that long -- and the title then
         * rewrote vertex buffers and pushbuffer the GPU had not read yet:
         * a frame of exploded vertices and wrong colours, at the moments
         * new effects first appeared. */
        DWORD start = GetTickCount();
        uint32_t last_read = MEM32(MEM32(dev + 0x30));
        while (!ss_fence_passed(dev, fence)) {
            uint32_t rd = MEM32(MEM32(dev + 0x30));
            if (rd != last_read) {
                last_read = rd;
                start = GetTickCount();          /* still moving: keep waiting */
            }
            if (GetTickCount() - start >= SS_FENCE_WAIT_MS) {
                static int warned;
                static unsigned timeouts;
                if (++timeouts % 50 == 0)
                    fprintf(stderr, "  [D3D] %u fence waits timed out so far\n", timeouts);
                if (warned++ < 8) {
                    fprintf(stderr, "  [D3D] fence 0x%08X not reached: GPU idle for %d ms "
                            "(write=0x%08X gpu=0x%08X)\n", fence, SS_FENCE_WAIT_MS,
                            MEM32(dev + 0x2C), MEM32(MEM32(dev + 0x30)));
                    fflush(stderr);
                }
                break;
            }
            Sleep(0);
        }
    }

    esp += 12; return; /* ret 8 */
}
