// R155PixelProbe.m
//
// Independent reference Metal draw/readback probe for the R155 handover.
// Public macOS SDK Metal + Foundation APIs only.  No interposition, no hooks,
// no private frameworks, no driver calls, no system changes.
//
// It deliberately does four separate things and tags each one:
//   1. source compilation  (newLibraryWithSource:)
//   2. pipeline creation    (newRenderPipelineStateWithDescriptor:)
//   3. draw + command completion
//   4. blit readback + byte-for-byte verification of an RGBA8 target
//
// A full-screen triangle returns fixed red over a contrasting blue clear.
// The render target is tiny (37 x 29) and its readback pitch is padded to 256
// bytes so pitch handling is exercised.  Any wrong byte, zero device, failed
// compile, failed pipeline, unfinished command buffer or blit failure is a
// non-zero exit, never PASS.
//
// VESA guard: before any Metal device request, read kern.bootargs and exit
// cleanly with SKIP_VESA if the token -igfxvesa is present.
//
// Offline self-test: --self-test exercises only the comparator (no Metal API
// call, no device) on synthetic buffers.

#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/sysctl.h>
#include <time.h>
#include <unistd.h>

#define TEX_W 37
#define TEX_H 29
#define BPP 4
#define PITCH_ALIGN 256
#define PROBE_VERSION "R155PixelProbe/1"

static char g_boot_uuid[128] = "unknown";
static char g_bootargs[2048] = "";

static const char *arch_name(void)
{
#if defined(__x86_64__)
    return "x86_64";
#elif defined(__aarch64__)
    return "arm64";
#else
    return "unknown";
#endif
}

static void now_iso(char *buf, size_t cap)
{
    time_t t = time(NULL);
    struct tm tm;
    if (localtime_r(&t, &tm) == NULL) {
        snprintf(buf, cap, "unknown");
        return;
    }
    strftime(buf, cap, "%Y-%m-%dT%H:%M:%S%z", &tm);
}

static void load_sysctl_string(const char *name, char *dst, size_t cap)
{
    size_t len = cap;
    if (sysctlbyname(name, dst, &len, NULL, 0) != 0 || len == 0) {
        snprintf(dst, cap, "unknown");
        return;
    }
    dst[cap - 1] = '\0';
    size_t n = strnlen(dst, cap - 1);
    while (n > 0 && (dst[n - 1] == '\n' || dst[n - 1] == '\r' || dst[n - 1] == '\0'))
        dst[--n] = '\0';
}

static int boot_arg_present(const char *args, const char *arg)
{
    size_t want = strlen(arg);
    const char *p = args;
    while (*p) {
        while (*p == ' ' || *p == '\t' || *p == '\n')
            p++;
        const char *start = p;
        while (*p && *p != ' ' && *p != '\t' && *p != '\n')
            p++;
        if ((size_t)(p - start) == want && strncmp(start, arg, want) == 0)
            return 1;
    }
    return 0;
}

static void emit_stage(const char *stage, const char *status, NSString *detail)
{
    char ts[64];
    char clean[1024];
    const char *src = detail ? [detail UTF8String] : "";
    size_t j = 0;
    now_iso(ts, sizeof(ts));
    for (size_t i = 0; src[i] && j + 1 < sizeof(clean); i++) {
        char c = src[i];
        if (c == '\n' || c == '\r' || c == '\t')
            c = ' ';
        if (c == '"')
            c = '\'';
        clean[j++] = c;
    }
    clean[j] = '\0';
    printf("STAGE boot=%s stage=%s status=%s detail=\"%s\" time=%s\n",
           g_boot_uuid, stage, status, clean, ts);
    fflush(stdout);
}

static int finish_fail(const char *stage, int rc, NSString *detail)
{
    emit_stage(stage, "FAIL", detail);
    printf("RESULT status=FAIL boot=%s stage=%s rc=%d arch=%s version=%s\n",
           g_boot_uuid, stage, rc, arch_name(), PROBE_VERSION);
    fflush(stdout);
    return rc;
}

static int finish_pass(const char *stage, NSString *detail)
{
    emit_stage(stage, "PASS", detail);
    printf("RESULT status=PASS boot=%s stage=%s rc=0 arch=%s version=%s\n",
           g_boot_uuid, stage, arch_name(), PROBE_VERSION);
    fflush(stdout);
    return 0;
}

static NSString *error_text(NSError *e)
{
    if (!e)
        return @"none";
    return [NSString stringWithFormat:@"domain=%@ code=%ld desc=%@",
            e.domain, (long)e.code,
            e.localizedDescription ? e.localizedDescription : @"(nil)"];
}

static const char *cb_status_name(MTLCommandBufferStatus s)
{
    switch (s) {
    case MTLCommandBufferStatusNotEnqueued: return "not_enqueued";
    case MTLCommandBufferStatusEnqueued:    return "enqueued";
    case MTLCommandBufferStatusCommitted:   return "committed";
    case MTLCommandBufferStatusScheduled:   return "scheduled";
    case MTLCommandBufferStatusCompleted:   return "completed";
    case MTLCommandBufferStatusError:       return "error";
    default:                                return "unknown";
    }
}

typedef struct {
    int ok;
    size_t bytes_checked;
    size_t bad_bytes;
    size_t bad_pixels;
    int first_x, first_y, first_byte;
    size_t first_offset;
    unsigned char expected[4];
    unsigned char got[4];
} VerifyResult;

// Compare every RGBA byte of every pixel.  Bytes in the row padding are not
// pixels and are intentionally ignored.
static void verify_red(const unsigned char *base, size_t row_bytes, int w, int h,
                       VerifyResult *out)
{
    static const unsigned char red[4] = { 255, 0, 0, 255 };
    memset(out, 0, sizeof(*out));
    out->ok = 1;

    for (int y = 0; y < h; y++) {
        const unsigned char *row = base + (size_t)y * row_bytes;
        for (int x = 0; x < w; x++) {
            const unsigned char *px = row + (size_t)x * BPP;
            int pixel_bad = 0;
            for (int b = 0; b < BPP; b++) {
                out->bytes_checked++;
                if (px[b] == red[b])
                    continue;
                if (out->ok) {
                    out->first_x = x;
                    out->first_y = y;
                    out->first_byte = b;
                    out->first_offset = (size_t)y * row_bytes + (size_t)x * BPP + (size_t)b;
                    memcpy(out->expected, red, 4);
                    memcpy(out->got, px, 4);
                }
                out->ok = 0;
                out->bad_bytes++;
                pixel_bad = 1;
            }
            if (pixel_bad)
                out->bad_pixels++;
        }
    }
}

static void fill_red(unsigned char *buf, size_t row_bytes, int w, int h)
{
    for (int y = 0; y < h; y++) {
        unsigned char *row = buf + (size_t)y * row_bytes;
        for (int x = 0; x < w; x++) {
            row[(size_t)x * BPP + 0] = 255;
            row[(size_t)x * BPP + 1] = 0;
            row[(size_t)x * BPP + 2] = 0;
            row[(size_t)x * BPP + 3] = 255;
        }
    }
}

// Explicitly offline: no Metal object is created and no device is requested.
static int run_self_test(void)
{
    // Use the production geometry and pitch so the offline test covers the
    // same layout the Metal path will verify.
    const int w = TEX_W;
    const int h = TEX_H;
    const size_t row_bytes =
        (((size_t)(w * BPP) + PITCH_ALIGN - 1) / PITCH_ALIGN) * PITCH_ALIGN;
    unsigned char *buf = calloc((size_t)h, row_bytes);
    if (!buf)
        return finish_fail("selftest_alloc", 18, @"calloc failed");

    VerifyResult v;
    int pass = 1;

    fill_red(buf, row_bytes, w, h);
    verify_red(buf, row_bytes, w, h, &v);
    int case_all_red = v.ok && v.bad_bytes == 0 && v.bad_pixels == 0 &&
                       v.bytes_checked == (size_t)w * (size_t)h * BPP;
    printf("SELFTEST case=all_red status=%s bytes_checked=%zu bad_bytes=%zu\n",
           case_all_red ? "PASS" : "FAIL", v.bytes_checked, v.bad_bytes);
    pass = pass && case_all_red;

    size_t bad_off = (size_t)1 * row_bytes + (size_t)2 * BPP + 1;
    unsigned char saved = buf[bad_off];
    buf[bad_off] = 0x7f;
    verify_red(buf, row_bytes, w, h, &v);
    int case_bad_pixel = !v.ok && v.bad_bytes == 1 && v.bad_pixels == 1 &&
                         v.first_x == 2 && v.first_y == 1 && v.first_byte == 1 &&
                         v.first_offset == bad_off &&
                         v.got[0] == 255 && v.got[1] == 0x7f &&
                         v.got[2] == 0 && v.got[3] == 255;
    printf("SELFTEST case=one_wrong_byte status=%s bad_bytes=%zu bad_pixels=%zu first=(%d,%d) byte=%d offset=%zu\n",
           case_bad_pixel ? "PASS" : "FAIL", v.bad_bytes, v.bad_pixels,
           v.first_x, v.first_y, v.first_byte, v.first_offset);
    pass = pass && case_bad_pixel;

    buf[bad_off] = saved;
    size_t pad_off = (size_t)1 * row_bytes + (size_t)w * BPP;
    unsigned char pad_saved = buf[pad_off];
    buf[pad_off] = 0xaa;
    verify_red(buf, row_bytes, w, h, &v);
    int case_padding = v.ok && v.bad_bytes == 0 &&
                       v.bytes_checked == (size_t)w * (size_t)h * BPP;
    printf("SELFTEST case=padding_ignored status=%s bytes_checked=%zu bad_bytes=%zu\n",
           case_padding ? "PASS" : "FAIL", v.bytes_checked, v.bad_bytes);
    pass = pass && case_padding;

    buf[pad_off] = pad_saved;
    free(buf);

    if (!pass)
        return finish_fail("selftest", 18, @"offline comparator self-test failed");

    printf("SELFTEST mode=offline metal_api_calls=0\n");
    return finish_pass("selftest", @"offline comparator self-test 3/3 PASS");
}

static NSString *shader_source(void)
{
    return @
    "#include <metal_stdlib>\n"
    "using namespace metal;\n"
    "struct VOut { float4 position [[position]]; };\n"
    "vertex VOut fullscreen_triangle(uint vid [[vertex_id]]) {\n"
    "    float2 p;\n"
    "    if (vid == 0) p = float2(-1.0, -1.0);\n"
    "    else if (vid == 1) p = float2(3.0, -1.0);\n"
    "    else p = float2(-1.0, 3.0);\n"
    "    VOut o;\n"
    "    o.position = float4(p, 0.0, 1.0);\n"
    "    return o;\n"
    "}\n"
    "fragment float4 fixed_red() {\n"
    "    return float4(1.0, 0.0, 0.0, 1.0);\n"
    "}\n";
}

static int run_metal_probe(void)
{
    alarm(120);

    // Stage: device.  Never request anything before the VESA guard in main().
    id<MTLDevice> dev = MTLCreateSystemDefaultDevice();
    if (!dev)
        return finish_fail("device", 11, @"MTLCreateSystemDefaultDevice returned nil");

    NSString *device_detail = [NSString stringWithFormat:
        @"name=%@ registryID=%llu unified=%d",
        [dev name] ? [dev name] : @"(nil)",
        (unsigned long long)dev.registryID,
        (int)dev.hasUnifiedMemory];
    emit_stage("device", "PASS", device_detail);

    // Stage: runtime source compilation, kept distinct from pipeline creation.
    MTLCompileOptions *opts = [MTLCompileOptions new];
    NSError *err = nil;
    id<MTLLibrary> lib = [dev newLibraryWithSource:shader_source() options:opts error:&err];
    if (!lib)
        return finish_fail("source_compile", 12, error_text(err));
    emit_stage("source_compile", "PASS",
               [NSString stringWithFormat:@"library_created=1 functions=%lu",
                (unsigned long)[lib functionNames].count]);

    id<MTLFunction> vfn = [lib newFunctionWithName:@"fullscreen_triangle"];
    id<MTLFunction> ffn = [lib newFunctionWithName:@"fixed_red"];
    if (!vfn || !ffn)
        return finish_fail("function_lookup", 12,
                           [NSString stringWithFormat:@"vertex=%d fragment=%d",
                            vfn != nil, ffn != nil]);
    emit_stage("function_lookup", "PASS", @"vertex=1 fragment=1");

    // Stage: pipeline creation, distinct from source compilation.
    MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
    pd.label = @"R155PixelProbe fixed red";
    pd.vertexFunction = vfn;
    pd.fragmentFunction = ffn;
    pd.rasterSampleCount = 1;
    pd.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm;

    NSError *perr = nil;
    id<MTLRenderPipelineState> pso =
        [dev newRenderPipelineStateWithDescriptor:pd error:&perr];
    if (!pso)
        return finish_fail("pipeline", 13, error_text(perr));
    emit_stage("pipeline", "PASS", @"fmt=RGBA8Unorm samples=1");

    // Stage: resources.
    MTLTextureDescriptor *td =
        [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm
                                                          width:TEX_W
                                                         height:TEX_H
                                                      mipmapped:NO];
    td.usage = MTLTextureUsageRenderTarget;
    td.storageMode = MTLStorageModePrivate;
    id<MTLTexture> tex = [dev newTextureWithDescriptor:td];
    if (!tex)
        return finish_fail("texture", 14,
                           [NSString stringWithFormat:@"texture %dx%d RGBA8 private failed",
                            TEX_W, TEX_H]);

    NSUInteger row_bytes =
        ((NSUInteger)(TEX_W * BPP) + PITCH_ALIGN - 1) & ~(NSUInteger)(PITCH_ALIGN - 1);
    NSUInteger buffer_bytes = row_bytes * TEX_H;
    id<MTLBuffer> readback =
        [dev newBufferWithLength:buffer_bytes options:MTLResourceStorageModeShared];
    if (!readback)
        return finish_fail("readback_buffer", 16,
                           [NSString stringWithFormat:@"shared buffer %lu bytes failed",
                            (unsigned long)buffer_bytes]);

    id<MTLCommandQueue> queue = [dev newCommandQueue];
    if (!queue)
        return finish_fail("command_queue", 14, @"newCommandQueue returned nil");

    id<MTLCommandBuffer> cb = [queue commandBuffer];
    if (!cb)
        return finish_fail("command_buffer", 14, @"commandBuffer returned nil");
    cb.label = @"R155 draw + blit readback";

    // Stage: draw.  A full-screen triangle covers every pixel; clear is blue
    // so any uncovered pixel is visible as a mismatch.
    @try {
        MTLRenderPassDescriptor *rp = [MTLRenderPassDescriptor renderPassDescriptor];
        rp.colorAttachments[0].texture = tex;
        rp.colorAttachments[0].loadAction = MTLLoadActionClear;
        rp.colorAttachments[0].storeAction = MTLStoreActionStore;
        rp.colorAttachments[0].clearColor = MTLClearColorMake(0.0, 0.0, 1.0, 1.0);

        id<MTLRenderCommandEncoder> enc = [cb renderCommandEncoderWithDescriptor:rp];
        if (!enc)
            return finish_fail("draw", 14, @"renderCommandEncoder returned nil");
        [enc setRenderPipelineState:pso];
        MTLViewport vp = { 0.0, 0.0, (double)TEX_W, (double)TEX_H, 0.0, 1.0 };
        [enc setViewport:vp];
        [enc setCullMode:MTLCullModeNone];
        [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
        [enc endEncoding];
        emit_stage("draw", "PASS",
                   [NSString stringWithFormat:@"triangle vertices=3 viewport=%dx%d clear=blue",
                    TEX_W, TEX_H]);
    } @catch (NSException *e) {
        return finish_fail("draw", 14,
                           [NSString stringWithFormat:@"exception=%@ reason=%@",
                            e.name, e.reason ? e.reason : @"(nil)"]);
    }

    // Blit the private render target into the shared readback buffer using the
    // explicit aligned destination pitch.
    @try {
        id<MTLBlitCommandEncoder> blit = [cb blitCommandEncoder];
        if (!blit)
            return finish_fail("readback", 16, @"blitCommandEncoder returned nil");
        [blit copyFromTexture:tex
                  sourceSlice:0
                  sourceLevel:0
                 sourceOrigin:MTLOriginMake(0, 0, 0)
                   sourceSize:MTLSizeMake(TEX_W, TEX_H, 1)
                     toBuffer:readback
            destinationOffset:0
       destinationBytesPerRow:row_bytes
     destinationBytesPerImage:buffer_bytes];
        [blit endEncoding];
    } @catch (NSException *e) {
        return finish_fail("readback", 16,
                           [NSString stringWithFormat:@"exception=%@ reason=%@",
                            e.name, e.reason ? e.reason : @"(nil)"]);
    }

    [cb commit];
    [cb waitUntilCompleted];

    // Stage: command completion.
    if (cb.status != MTLCommandBufferStatusCompleted) {
        return finish_fail("completion", 15,
                           [NSString stringWithFormat:@"status=%s error=%@",
                            cb_status_name(cb.status), error_text(cb.error)]);
    }
    if (cb.error != nil)
        return finish_fail("completion", 15,
                           [NSString stringWithFormat:@"status=completed error=%@",
                            error_text(cb.error)]);
    emit_stage("completion", "PASS", @"status=completed");

    emit_stage("readback", "PASS",
               [NSString stringWithFormat:
                @"bytes=%lu row_bytes=%lu aligned=%d target=%dx%d",
                (unsigned long)buffer_bytes, (unsigned long)row_bytes,
                (int)(row_bytes % PITCH_ALIGN == 0), TEX_W, TEX_H]);

    // Stage: verify every RGBA byte.  Padding is excluded by row pitch.
    VerifyResult vr;
    verify_red((const unsigned char *)[readback contents], row_bytes, TEX_W, TEX_H, &vr);
    if (!vr.ok) {
        NSString *detail = [NSString stringWithFormat:
            @"mismatch bytes=%zu pixels=%zu first=(%d,%d) byte=%d offset=%zu expected=%02x%02x%02x%02x got=%02x%02x%02x%02x checked_bytes=%zu",
            vr.bad_bytes, vr.bad_pixels, vr.first_x, vr.first_y, vr.first_byte,
            vr.first_offset,
            vr.expected[0], vr.expected[1], vr.expected[2], vr.expected[3],
            vr.got[0], vr.got[1], vr.got[2], vr.got[3], vr.bytes_checked];
        return finish_fail("verify", 17, detail);
    }

    return finish_pass("verify",
                       [NSString stringWithFormat:
                        @"all_red bytes_checked=%zu pixels=%d expected=ff0000ff",
                        vr.bytes_checked, TEX_W * TEX_H]);
}

int main(int argc, char **argv)
{
    int want_self_test = 0;
    setvbuf(stdout, NULL, _IONBF, 0);

    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "--self-test") == 0)
            want_self_test = 1;
        else if (strcmp(argv[i], "--help") == 0) {
            printf("usage: %s [--self-test]\n", argv[0]);
            printf("  default      VESA guard, then Metal draw/readback\n");
            printf("  --self-test  offline comparator self-test (no Metal calls)\n");
            return 0;
        }
    }

    load_sysctl_string("kern.bootsessionuuid", g_boot_uuid, sizeof(g_boot_uuid));
    load_sysctl_string("kern.bootargs", g_bootargs, sizeof(g_bootargs));

    printf("PROBE name=%s version=%s arch=%s boot_uuid=%s pid=%d\n",
           PROBE_VERSION, "1", arch_name(), g_boot_uuid, (int)getpid());
    printf("BOOTARGS=%s\n", g_bootargs);
    fflush(stdout);

    if (want_self_test)
        return run_self_test();

    // Guard: must run before MTLCreateSystemDefaultDevice (inside the probe).
    if (boot_arg_present(g_bootargs, "-igfxvesa")) {
        emit_stage("guard", "SKIP", @"kern.bootargs contains -igfxvesa");
        printf("RESULT status=SKIP_VESA boot=%s stage=guard rc=0 arch=%s version=%s\n",
               g_boot_uuid, arch_name(), PROBE_VERSION);
        fflush(stdout);
        return 0;
    }
    emit_stage("guard", "PASS", @"no -igfxvesa token in kern.bootargs");

    @autoreleasepool {
        return run_metal_probe();
    }
}
