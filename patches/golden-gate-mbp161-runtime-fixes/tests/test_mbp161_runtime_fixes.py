"""Unit tests for golden-gate-mbp161-runtime-fixes: edit-engine parity, WindowServer actuator interposition,
3-slice RTLD_GLOBAL MTLCompilerService, x86_64 IGC compiler plugin, Tahoe IO80211 compat wrapper, and AMD Navi 14 Metal adapter."""
import hashlib
import json
from pathlib import Path
import runpy
import struct
import subprocess
import sys
import tempfile
import unittest

PATCH = Path(__file__).resolve().parents[1]
TOP = PATCH.parents[1]
sys.path.insert(0, str(TOP / "tools/edit-engine/src"))
sys.path.insert(0, str(TOP / "tools/edit-engine/tests"))
sys.path.insert(0, str(PATCH / "src"))
import build_mtlcompiler  # noqa: E402
import engine  # noqa: E402
import fixture  # noqa: E402
import spec as S  # noqa: E402
import stub_line  # noqa: E402

SCRIPT = runpy.run_path(str(PATCH / "src/add_load_dylib.py"))
WEAK_SCRIPT = runpy.run_path(str(PATCH / "src/add_weak_dylib.py"))
DYLIB = "/usr/lib/m161_act.dylib"
AMD_SHIM = "/usr/lib/libm161_amd_mtl.dylib"
PINS = TOP / "pipeline/inputs/golden/26B131"


def resolve_pin(name: str) -> tuple[str, Path]:
    for line in (PINS / name).read_text().splitlines():
        s = line.strip()
        if s and not s.startswith("#"):
            sha, rel = s.split(None, 1)
            return sha, TOP / rel
    raise AssertionError(f"empty pin {name}")


class DeclarationAndRuntimeFixesTest(unittest.TestCase):
    def test_patch_declaration_and_pin_digests(self):
        pjson = json.loads((PATCH / "patch.json").read_text())
        expected_rows = [
            "mbp161_actuator_shim",
            "mbp161_mtlcompiler_service",
            "mbp161_io80211_tahoe",
            "mbp161_io80211_compat",
            "mbp161_igc_plugin",
            "mbp161_amd_mtl_shim",
        ]
        self.assertEqual(pjson["inputs"], expected_rows)
        for row in expected_rows:
            pin_sha, art_path = resolve_pin(row)
            self.assertTrue(art_path.is_file(), f"missing artifact for {row}: {art_path}")
            self.assertEqual(hashlib.sha256(art_path.read_bytes()).hexdigest(), pin_sha)

    def test_edit_spec_matches_add_load_dylib_and_uses_48_byte_command(self):
        self.assertEqual(((24 + len(DYLIB.encode()) + 1 + 7) & ~7), 48)
        es = S.load(PATCH / "edits/windowserver-filter.json")
        self.assertEqual(S.validate(es), [])
        data = fixture.dylib(ident=b"/usr/lib/windowserver_filter.dylib")
        out, _ = engine.apply(es, data, repo=str(TOP))
        self.assertEqual(out, SCRIPT["add"](data, DYLIB))
        self.assertEqual(SCRIPT["add"](out, DYLIB), out)

    def test_amd_mtl_driver_weak_edit_spec_and_padding(self):
        es = S.load(PATCH / "edits/amd-mtl-driver.json")
        self.assertEqual(S.validate(es), [])
        data = fixture.dylib(ident=b"/System/Library/Extensions/AMDRadeonX6000MTLDriver.bundle/Contents/MacOS/AMDRadeonX6000MTLDriver")
        out, _ = engine.apply(es, data, repo=str(TOP))
        self.assertEqual(out, WEAK_SCRIPT["add"](data, AMD_SHIM))
        self.assertEqual(WEAK_SCRIPT["add"](out, AMD_SHIM), out)
        drv_cand = TOP / "store/artifacts/tahoe-mbp161-drivers-25G342/payload/System/Library/Extensions/AMDRadeonX6000MTLDriver.bundle/Contents/MacOS/AMDRadeonX6000MTLDriver"
        if not drv_cand.is_file():
            drv_cand = TOP / "store/artifacts/tahoe-mbp161-drivers-25G342/System/Library/Extensions/AMDRadeonX6000MTLDriver.bundle/Contents/MacOS/AMDRadeonX6000MTLDriver"
        if drv_cand.is_file():
            raw = drv_cand.read_bytes()
            out_e, _ = engine.apply(es, raw, repo=str(TOP))
            out_s = WEAK_SCRIPT["add"](raw, AMD_SHIM)
            self.assertEqual(out_e, out_s)
            self.assertEqual(WEAK_SCRIPT["add"](out_s, AMD_SHIM), out_s)

    def test_real_26b131_windowserver_filter_dylib_fits_56_byte_padding(self):
        es = S.load(PATCH / "edits/windowserver-filter.json")
        wsf_pin = PINS / "windowserver_filter_shim"
        if not wsf_pin.is_file():
            self.skipTest("windowserver_filter_shim pin absent")
        _, wsf_art = resolve_pin("windowserver_filter_shim")
        if not wsf_art.is_file():
            self.skipTest("staged windowserver_filter_shim binary absent")
        raw = wsf_art.read_bytes()
        out_script = SCRIPT["add"](raw, DYLIB)
        out_engine, _ = engine.apply(es, raw, repo=str(TOP))
        self.assertEqual(out_script, out_engine)
        self.assertIn(DYLIB.encode(), out_script)
        self.assertEqual(SCRIPT["add"](out_script, DYLIB), out_script)

    def test_3slice_mtlcompiler_service_rtld_global_and_stub_line(self):
        _, mtl_art = resolve_pin("mbp161_mtlcompiler_service")
        raw = mtl_art.read_bytes()
        self.assertEqual(struct.unpack_from(">I", raw, 0)[0], 0xCAFEBABE)
        nfat = struct.unpack_from(">I", raw, 4)[0]
        self.assertEqual(nfat, 3)
        x86_slice = None
        for i in range(nfat):
            cpu, _, off, sz, _ = struct.unpack_from(">IIIII", raw, 8 + 20 * i)
            if cpu == 0x01000007:
                x86_slice = raw[off : off + sz]
        self.assertIsNotNone(x86_slice)
        self.assertIn(bytes.fromhex("be09000000e8ac000000"), x86_slice)
        self.assertNotIn(bytes.fromhex("be05000000e8ac000000"), x86_slice)
        ents = build_mtlcompiler.extract_xml_entitlements(x86_slice)
        self.assertIs(ents.get("com.apple.security.cs.disable-library-validation"), True)
        line = stub_line.make_line(mtl_art)
        self.assertTrue(line.endswith("  arm64e  " + stub_line.REL_PATH))

    def test_io80211_compat_igc_plugin_and_amd_shim_x86_64_subtypes(self):
        for row in ("mbp161_io80211_tahoe", "mbp161_io80211_compat", "mbp161_igc_plugin", "mbp161_amd_mtl_shim"):
            _, p = resolve_pin(row)
            hdr = p.read_bytes()[:16]
            self.assertEqual(struct.unpack_from(">I", hdr, 0)[0], 0xCFFAEDFE)
            ct, cs = struct.unpack_from("<II", hdr, 4)
            self.assertEqual(ct, 0x01000007)
            self.assertEqual(cs & 0xFF, 3)
            subprocess.run(["codesign", "--verify", "--strict", "--arch", "x86_64", str(p)], check=True)
        _, ioc = resolve_pin("mbp161_io80211_compat")
        syms = {
            l.strip().split()[-1]
            for l in subprocess.check_output(["nm", "-gU", str(ioc)], text=True).splitlines()
            if l.strip()
        }
        for req in ("_Apple80211Get20MhzChannelIndexBitmap", "_Apple80211GetBeaconCache", "_apple80211_motion_state_typetoStr"):
            self.assertIn(req, syms)

    def test_amd_mtl_shim_live_hardware_sync_and_fb_lowering(self):
        _, shim_art = resolve_pin("mbp161_amd_mtl_shim")
        with tempfile.TemporaryDirectory(prefix="mbp161-amd-hwtest-") as td:
            src_m = Path(td) / "hw.m"
            exe = Path(td) / "hw"
            src_m.write_text(r"""
#import <Foundation/Foundation.h>
#import <IOSurface/IOSurface.h>
#import <Metal/Metal.h>
#include <dlfcn.h>
#include <stdlib.h>
#include <string.h>
@interface NSObject (M161NoCopySPI)
- (id<MTLTexture>)newTextureWithBytesNoCopy:(void *)p length:(NSUInteger)l descriptor:(MTLTextureDescriptor *)d deallocator:(void (^)(void *, NSUInteger))b;
@end

int main(int argc, const char **argv) {
    @autoreleasepool {
        if (argc < 2) return 2;
        id<MTLDevice> amd = nil;
        for (id<MTLDevice> d in MTLCopyAllDevices()) {
            if (!d.hasUnifiedMemory) { amd = d; break; }
        }
        if (!amd) { printf("SKIP_NO_DISCRETE_AMD\n"); return 0; }
        void *h = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL);
        if (!h) { fprintf(stderr, "dlopen failed: %s\n", dlerror()); return 1; }
        void (*inst)(void) = (void (*)(void))dlsym(h, "M161AMDMetalShimInstall");
        if (inst) inst();

        id<MTLCommandQueue> q = [amd newCommandQueue];
        MTLTextureDescriptor *td = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:16 height:16 mipmapped:NO];
        td.usage = MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget;
        td.storageMode = MTLStorageModeManaged;

        MTLTextureDescriptor *sd0 = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:16 height:16 mipmapped:NO];
        sd0.usage = MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget;
        sd0.storageMode = MTLStorageModeShared;
        id<MTLTexture> t0 = [amd newTextureWithDescriptor:sd0];
        id<MTLCommandBuffer> cb0 = [q commandBuffer];
        MTLRenderPassDescriptor *rp0 = [MTLRenderPassDescriptor renderPassDescriptor];
        rp0.colorAttachments[0].texture = t0;
        rp0.colorAttachments[0].loadAction = MTLLoadActionClear;
        rp0.colorAttachments[0].storeAction = MTLStoreActionStore;
        rp0.colorAttachments[0].clearColor = MTLClearColorMake(0.5, 0.25, 0.75, 1.0);
        [[cb0 renderCommandEncoderWithDescriptor:rp0] endEncoding];
        [cb0 commit];
        [cb0 waitUntilCompleted];
        uint32_t px0 = 0; // shared_sm0_check
        [t0 getBytes:&px0 bytesPerRow:64 fromRegion:MTLRegionMake2D(8, 8, 1, 1) mipmapLevel:0];
        if (px0 != 0xffbf4080) { fprintf(stderr, "shared sm=0 readback failed: 0x%08x\n", px0); return 1; }
        if (t0.storageMode != MTLStorageModeManaged) { fprintf(stderr, "expected sm=1 coercion, got %lu\n", (unsigned long)t0.storageMode); return 1; }

        // sm0_upload_and_sample_check: verify RB::Device-style sm=0 replaceRegion upload -> GPU blit/render -> getBytes
        MTLTextureDescriptor *ud = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:4 height:4 mipmapped:NO];
        ud.usage = MTLTextureUsageShaderRead;
        ud.storageMode = MTLStorageModeShared;
        id<MTLTexture> utex = [amd newTextureWithDescriptor:ud];
        uint32_t srcPx[16];
        for (int i = 0; i < 16; ++i) srcPx[i] = 0xff2288ee;
        [utex replaceRegion:MTLRegionMake2D(0, 0, 4, 4) mipmapLevel:0 withBytes:srcPx bytesPerRow:16];
        MTLTextureDescriptor *dd = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:4 height:4 mipmapped:NO];
        dd.usage = MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget;
        dd.storageMode = MTLStorageModeShared;
        id<MTLTexture> dtex = [amd newTextureWithDescriptor:dd];
        id<MTLCommandBuffer> cbu = [q commandBuffer];
        id<MTLBlitCommandEncoder> blu = [cbu blitCommandEncoder];
        [blu copyFromTexture:utex toTexture:dtex];
        [blu endEncoding];
        [cbu commit];
        [cbu waitUntilCompleted];
        uint32_t upx = 0;
        [dtex getBytes:&upx bytesPerRow:16 fromRegion:MTLRegionMake2D(2, 2, 1, 1) mipmapLevel:0];
        if (upx != 0xff2288ee) { fprintf(stderr, "sm=0 replaceRegion upload->copy->readback failed: 0x%08x\n", upx); return 1; }

        // nocopy_nil_fallback_check
        void *ncBuf = NULL; posix_memalign(&ncBuf, 4096, 4096);
        id<MTLTexture> ncTex = [(id)amd newTextureWithBytesNoCopy:ncBuf length:4096 descriptor:sd0 deallocator:nil];
        free(ncBuf);
        if (ncTex != nil) { fprintf(stderr, "expected nil noCopy fallback\n"); return 1; }

        id<MTLTexture> t1 = [amd newTextureWithDescriptor:td];
        id<MTLCommandBuffer> cb1 = [q commandBuffer];
        MTLRenderPassDescriptor *rp1 = [MTLRenderPassDescriptor renderPassDescriptor];
        rp1.colorAttachments[0].texture = t1;
        rp1.colorAttachments[0].loadAction = MTLLoadActionClear;
        rp1.colorAttachments[0].storeAction = MTLStoreActionStore;
        rp1.colorAttachments[0].clearColor = MTLClearColorMake(0.5, 0.25, 0.75, 1.0);
        [[cb1 renderCommandEncoderWithDescriptor:rp1] endEncoding];
        [cb1 commit];
        [cb1 waitUntilCompleted];
        uint32_t px1 = 0;
        [t1 getBytes:&px1 bytesPerRow:64 fromRegion:MTLRegionMake2D(8, 8, 1, 1) mipmapLevel:0];
        if (px1 != 0xffbf4080) { fprintf(stderr, "managed sync failed: 0x%08x\n", px1); return 1; }

        NSDictionary *props = @{(id)kIOSurfaceWidth:@16, (id)kIOSurfaceHeight:@16, (id)kIOSurfaceBytesPerElement:@4, (id)kIOSurfacePixelFormat:@(0x42475241)};
        IOSurfaceRef surf = IOSurfaceCreate((__bridge CFDictionaryRef)props);
        MTLTextureDescriptor *isd = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:16 height:16 mipmapped:NO];
        isd.usage = MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget;
        id<MTLTexture> t2 = [amd newTextureWithDescriptor:isd iosurface:surf plane:0];
        id<MTLSharedEvent> ev = [amd newSharedEvent];
        id<MTLCommandBuffer> cb2 = [q commandBuffer];
        MTLRenderPassDescriptor *rp2 = [MTLRenderPassDescriptor renderPassDescriptor];
        rp2.colorAttachments[0].texture = t2;
        rp2.colorAttachments[0].loadAction = MTLLoadActionClear;
        rp2.colorAttachments[0].storeAction = MTLStoreActionStore;
        rp2.colorAttachments[0].clearColor = MTLClearColorMake(0.25, 0.5, 0.75, 1.0);
        [[cb2 renderCommandEncoderWithDescriptor:rp2] endEncoding];
        [cb2 encodeSignalEvent:ev value:17];
        [cb2 commit];
        [cb2 waitUntilCompleted];
        IOSurfaceLock(surf, kIOSurfaceLockReadOnly, NULL);
        uint32_t px2 = *(const uint32_t *)IOSurfaceGetBaseAddress(surf);
        IOSurfaceUnlock(surf, kIOSurfaceLockReadOnly, NULL);
        CFRelease(surf);
        if (ev.signaledValue != 17 || (px2 & 0xff000000) != 0xff000000) {
            fprintf(stderr, "iosurface sync failed: ev=%llu px=0x%08x\n", ev.signaledValue, px2);
            return 1;
        }

        NSString *msl = @"#include <metal_stdlib>\nusing namespace metal;\n"
                        @"vertex float4 v_full(uint vid [[vertex_id]]) {\n"
                        @"  float2 p[3] = {float2(-1,-1), float2(3,-1), float2(-1,3)};\n"
                        @"  return float4(p[vid % 3], 0, 1);\n}\n"
                        @"fragment float4 f_fb(float4 prev [[color(0)]]) {\n"
                        @"  return float4(prev.rgb + float3(0.125, 0.25, 0.0), prev.a + 0.25);\n}\n";
        NSError *err = nil;
        MTLCompileOptions *opts = [MTLCompileOptions new];
        opts.languageVersion = MTLLanguageVersion3_1;
        id<MTLLibrary> lib = [amd newLibraryWithSource:msl options:opts error:&err];
        if (!lib) { fprintf(stderr, "MSL err: %s\n", err.localizedDescription.UTF8String); return 1; }
        MTLRenderPipelineDescriptor *pd = [MTLRenderPipelineDescriptor new];
        pd.vertexFunction = [lib newFunctionWithName:@"v_full"];
        pd.fragmentFunction = [lib newFunctionWithName:@"f_fb"];
        pd.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm;
        id<MTLRenderPipelineState> ps = [amd newRenderPipelineStateWithDescriptor:pd error:&err];
        if (!ps) { fprintf(stderr, "PSO err: %s\n", err.localizedDescription.UTF8String); return 1; }

        id<MTLTexture> t3 = [amd newTextureWithDescriptor:td];
        id<MTLCommandBuffer> cb3 = [q commandBuffer];
        MTLRenderPassDescriptor *rp3 = [MTLRenderPassDescriptor renderPassDescriptor];
        rp3.colorAttachments[0].texture = t3;
        rp3.colorAttachments[0].loadAction = MTLLoadActionClear;
        rp3.colorAttachments[0].storeAction = MTLStoreActionStore;
        rp3.colorAttachments[0].clearColor = MTLClearColorMake(0.25, 0.25, 0.5, 0.25);
        id<MTLRenderCommandEncoder> re3 = [cb3 renderCommandEncoderWithDescriptor:rp3];
        [re3 setRenderPipelineState:ps];
        [re3 drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:6];
        [re3 endEncoding];
        [cb3 commit];
        [cb3 waitUntilCompleted];
        uint32_t px3 = 0;
        [t3 getBytes:&px3 bytesPerRow:64 fromRegion:MTLRegionMake2D(8, 8, 1, 1) mipmapLevel:0];
        uint8_t r = px3 & 0xff, g = (px3 >> 8) & 0xff, b = (px3 >> 16) & 0xff, a = (px3 >> 24) & 0xff;
        if (abs((int)r - 128) > 3 || abs((int)g - 192) > 3 || abs((int)b - 128) > 3 || abs((int)a - 192) > 3) {
            fprintf(stderr, "fb_read draw failed: 0x%08x\n", px3);
            return 1;
        }
        printf("PASS_AMD_HW px1=0x%08x px2=0x%08x px3=0x%08x\n", px1, px2, px3);

        // RenderBox-style dual attachment test: half4 dest [[color(0)]], float2 cov [[color(1)]],
        // unused [[position]] (triggers !"air.arg_unused"), existing texture2d::read, and RenderTarget-only usage
        NSString *dualMSL = @"#include <metal_stdlib>\nusing namespace metal;\n"
                            @"vertex float4 v_rb(uint vid [[vertex_id]]) {\n"
                            @"  float2 p[3] = {float2(-1,-1), float2(3,-1), float2(-1,3)};\n"
                            @"  return float4(p[vid % 3], 0, 1);\n}\n"
                            @"struct Out2 { half4 dest [[color(0)]]; float2 cov [[color(1)]]; };\n"
                            @"fragment Out2 f_rb_dual(float4 pos [[position]], texture2d<half, access::read> img [[texture(0)]],\n"
                            @"                        float2 prevCov [[color(1)]], half4 prevDest [[color(0)]]) {\n"
                            @"  (void)pos;\n"
                            @"  half4 s0 = img.read(uint2(0, 0));\n"
                            @"  Out2 o;\n"
                            @"  o.dest = prevDest + half4(s0.r, half(0.25), half(0.0), half(0.25));\n"
                            @"  o.cov = prevCov + float2(0.25, 0.125);\n"
                            @"  return o;\n}\n";
        id<MTLLibrary> dlib = [amd newLibraryWithSource:dualMSL options:opts error:&err];
        if (!dlib) { fprintf(stderr, "dualMSL err: %s\n", err.localizedDescription.UTF8String); return 1; }
        MTLRenderPipelineDescriptor *dpd = [MTLRenderPipelineDescriptor new];
        dpd.vertexFunction = [dlib newFunctionWithName:@"v_rb"];
        dpd.fragmentFunction = [dlib newFunctionWithName:@"f_rb_dual"];
        dpd.colorAttachments[0].pixelFormat = MTLPixelFormatRGBA8Unorm;
        dpd.colorAttachments[1].pixelFormat = MTLPixelFormatRG32Float;
        id<MTLRenderPipelineState> dps = [amd newRenderPipelineStateWithDescriptor:dpd error:&err];
        if (!dps) { fprintf(stderr, "dualPSO err: %s\n", err.localizedDescription.UTF8String); return 1; }

        MTLTextureDescriptor *rt0d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:16 height:16 mipmapped:NO];
        rt0d.usage = MTLTextureUsageRenderTarget; // intentionally omit ShaderRead to test RDNA1 usage coercion
        rt0d.storageMode = MTLStorageModeShared;
        id<MTLTexture> rt0 = [amd newTextureWithDescriptor:rt0d];

        MTLTextureDescriptor *rt1d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRG32Float width:16 height:16 mipmapped:NO];
        rt1d.usage = MTLTextureUsageRenderTarget;
        rt1d.storageMode = MTLStorageModeShared;
        id<MTLTexture> rt1 = [amd newTextureWithDescriptor:rt1d];

        MTLTextureDescriptor *imgd = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:4 height:4 mipmapped:NO];
        imgd.usage = MTLTextureUsageShaderRead;
        imgd.storageMode = MTLStorageModeShared;
        id<MTLTexture> imgTex = [amd newTextureWithDescriptor:imgd];
        uint32_t imgPx[16];
        for (int i = 0; i < 16; ++i) imgPx[i] = 0xff000020;
        [imgTex replaceRegion:MTLRegionMake2D(0, 0, 4, 4) mipmapLevel:0 withBytes:imgPx bytesPerRow:16];

        id<MTLCommandBuffer> cb4 = [q commandBuffer];
        MTLRenderPassDescriptor *rp4 = [MTLRenderPassDescriptor renderPassDescriptor];
        rp4.colorAttachments[0].texture = rt0;
        rp4.colorAttachments[0].loadAction = MTLLoadActionClear;
        rp4.colorAttachments[0].storeAction = MTLStoreActionStore;
        rp4.colorAttachments[0].clearColor = MTLClearColorMake(0.25, 0.25, 0.5, 0.25);
        rp4.colorAttachments[1].texture = rt1;
        rp4.colorAttachments[1].loadAction = MTLLoadActionClear;
        rp4.colorAttachments[1].storeAction = MTLStoreActionStore;
        rp4.colorAttachments[1].clearColor = MTLClearColorMake(0.125, 0.5, 0.0, 0.0);
        id<MTLRenderCommandEncoder> re4 = [cb4 renderCommandEncoderWithDescriptor:rp4];
        [re4 setRenderPipelineState:dps];
        [re4 setFragmentTexture:imgTex atIndex:0];
        [re4 drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:6];
        [re4 endEncoding];
        [cb4 commit];
        [cb4 waitUntilCompleted];

        uint32_t px4 = 0;
        float cov4[2] = {0.0f, 0.0f};
        [rt0 getBytes:&px4 bytesPerRow:64 fromRegion:MTLRegionMake2D(8, 8, 1, 1) mipmapLevel:0];
        [rt1 getBytes:cov4 bytesPerRow:128 fromRegion:MTLRegionMake2D(8, 8, 1, 1) mipmapLevel:0];
        uint8_t r4 = px4 & 0xff, g4 = (px4 >> 8) & 0xff, b4 = (px4 >> 16) & 0xff, a4 = (px4 >> 24) & 0xff;
        if (abs((int)r4 - 128) > 3 || abs((int)g4 - 191) > 3 || abs((int)b4 - 128) > 3 || abs((int)a4 - 191) > 3 ||
            cov4[0] < 0.62f || cov4[0] > 0.63f || cov4[1] < 0.74f || cov4[1] > 0.76f) {
            fprintf(stderr, "dual fb_read failed: px4=0x%08x cov=(%f,%f)\n", px4, cov4[0], cov4[1]);
            return 1;
        }

        // Liquid Glass discrete-VRAM checks:
        // (a) Managed MTLBuffer (& NoCopy) -> Shared coherent coercion + safe didModifyRange:/synchronizeResource: no-ops
        NSString *cohMSL = @"#include <metal_stdlib>\nusing namespace metal;\n"
                           @"kernel void k_buf(constant uint *inB [[buffer(0)]], device uint *outB [[buffer(1)]]) {\n"
                           @"  outB[0] = inB[0];\n}\n"
                           @"kernel void k_poison(texture2d<half, access::write> t [[texture(0)]], uint2 gid [[thread_position_in_grid]]) {\n"
                           @"  t.write(as_type<half4>(ushort4(0x7e00, 0x7e00, 0x7e00, 0x7e00)), gid);\n}\n"
                           @"kernel void k_backdrop(texture2d<float, access::write> t [[texture(0)]], uint2 gid [[thread_position_in_grid]]) {\n"
                           @"  t.write(float4(0.25, 0.5, 0.75, 1.0), gid);\n}\n";
        id<MTLLibrary> plib = [amd newLibraryWithSource:cohMSL options:opts error:&err];
        if (!plib) { fprintf(stderr, "cohMSL err: %s\n", err.localizedDescription.UTF8String); return 1; }
        id<MTLComputePipelineState> kbufPSO = [amd newComputePipelineStateWithFunction:[plib newFunctionWithName:@"k_buf"] error:&err];
        id<MTLComputePipelineState> pcps = [amd newComputePipelineStateWithFunction:[plib newFunctionWithName:@"k_poison"] error:&err];
        id<MTLComputePipelineState> bcps = [amd newComputePipelineStateWithFunction:[plib newFunctionWithName:@"k_backdrop"] error:&err];
        if (!kbufPSO || !pcps || !bcps) { fprintf(stderr, "compute PSO err\n"); return 1; }

        id<MTLBuffer> mbuf = [amd newBufferWithLength:256 options:MTLResourceStorageModeManaged];
        id<MTLBuffer> obuf = [amd newBufferWithLength:16 options:MTLResourceStorageModeShared];
        if (!mbuf || mbuf.storageMode != MTLStorageModeShared) {
            fprintf(stderr, "expected Managed->Shared buffer coercion, got %lu\n", mbuf ? (unsigned long)mbuf.storageMode : 999UL);
            return 1;
        }
        *(uint32_t *)mbuf.contents = 0x11223344;
        [mbuf didModifyRange:NSMakeRange(0, 4)];
        id<MTLCommandBuffer> cbb1 = [q commandBuffer];
        id<MTLBlitCommandEncoder> blb1 = [cbb1 blitCommandEncoder];
        [blb1 synchronizeResource:mbuf];
        [blb1 endEncoding];
        id<MTLComputeCommandEncoder> ceb1 = [cbb1 computeCommandEncoder];
        [ceb1 setComputePipelineState:kbufPSO];
        [ceb1 setBuffer:mbuf offset:0 atIndex:0];
        [ceb1 setBuffer:obuf offset:0 atIndex:1];
        [ceb1 dispatchThreads:MTLSizeMake(1, 1, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)];
        [ceb1 endEncoding];
        [cbb1 commit];
        [cbb1 waitUntilCompleted];
        if (*(uint32_t *)obuf.contents != 0x11223344) { fprintf(stderr, "initial mbuf read failed\n"); return 1; }

        *(uint32_t *)mbuf.contents = 0xdeadbeef;
        id<MTLCommandBuffer> cbb2 = [q commandBuffer];
        id<MTLComputeCommandEncoder> ceb2 = [cbb2 computeCommandEncoder];
        [ceb2 setComputePipelineState:kbufPSO];
        [ceb2 setBuffer:mbuf offset:0 atIndex:0];
        [ceb2 setBuffer:obuf offset:0 atIndex:1];
        [ceb2 dispatchThreads:MTLSizeMake(1, 1, 1) threadsPerThreadgroup:MTLSizeMake(1, 1, 1)];
        [ceb2 endEncoding];
        [cbb2 commit];
        [cbb2 waitUntilCompleted];
        if (*(uint32_t *)obuf.contents != 0xdeadbeef) {
            fprintf(stderr, "unsynced mbuf CPU write was stale: 0x%08x\n", *(uint32_t *)obuf.contents);
            return 1;
        }

        void *ncBuf2 = NULL;
        posix_memalign(&ncBuf2, 4096, 4096);
        *(uint32_t *)ncBuf2 = 0x55667788;
        id<MTLBuffer> ncMtlBuf = [amd newBufferWithBytesNoCopy:ncBuf2 length:4096 options:MTLResourceStorageModeManaged deallocator:nil];
        if (!ncMtlBuf || ncMtlBuf.storageMode != MTLStorageModeShared) {
            free(ncBuf2);
            fprintf(stderr, "newBufferWithBytesNoCopy Managed->Shared coercion failed\n");
            return 1;
        }
        [ncMtlBuf didModifyRange:NSMakeRange(0, 4)];
        ncMtlBuf = nil;
        free(ncBuf2);

        // (b) Recycled Private & MTLHeap-aliased RGBA16Float NaN sanitization on MTLLoadActionDontCare
        MTLHeapDescriptor *hd = [MTLHeapDescriptor new];
        hd.size = 2 * 1024 * 1024;
        hd.storageMode = MTLStorageModeShared;
        hd.hazardTrackingMode = MTLHazardTrackingModeUntracked;
        id<MTLHeap> heap = [amd newHeapWithDescriptor:hd];
        if (!heap || heap.storageMode != MTLStorageModePrivate || heap.hazardTrackingMode != MTLHazardTrackingModeTracked) {
            fprintf(stderr, "heap coercion failed: %p sm=%lu hz=%lu\n", (__bridge void *)heap,
                    heap ? (unsigned long)heap.storageMode : 999UL, heap ? (unsigned long)heap.hazardTrackingMode : 999UL);
            return 1;
        }
        MTLTextureDescriptor *htd = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA16Float width:32 height:32 mipmapped:NO];
        htd.storageMode = MTLStorageModePrivate;
        htd.hazardTrackingMode = MTLHazardTrackingModeUntracked;
        htd.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite;
        id<MTLTexture> htex1 = [heap newTextureWithDescriptor:htd];
        if (!htex1 || htex1.hazardTrackingMode != MTLHazardTrackingModeTracked) {
            fprintf(stderr, "heap tex hazard coercion failed\n"); return 1;
        }
        id<MTLCommandBuffer> cbp = [q commandBuffer];
        id<MTLComputeCommandEncoder> cep = [cbp computeCommandEncoder];
        [cep setComputePipelineState:pcps];
        [cep setTexture:htex1 atIndex:0];
        [cep dispatchThreads:MTLSizeMake(32, 32, 1) threadsPerThreadgroup:MTLSizeMake(8, 8, 1)];
        [cep endEncoding];
        [cbp commit];
        [cbp waitUntilCompleted];
        [htex1 makeAliasable];
        htex1 = nil;

        id<MTLTexture> htex2 = [heap newTextureWithDescriptor:htd];
        MTLTextureDescriptor *stgd = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA16Float width:32 height:32 mipmapped:NO];
        stgd.storageMode = MTLStorageModeManaged;
        id<MTLTexture> stg = [amd newTextureWithDescriptor:stgd];

        MTLRenderPassDescriptor *dcPass = [MTLRenderPassDescriptor renderPassDescriptor];
        dcPass.colorAttachments[0].texture = htex2;
        dcPass.colorAttachments[0].loadAction = MTLLoadActionDontCare;
        dcPass.colorAttachments[0].storeAction = MTLStoreActionStore;
        dcPass.colorAttachments[0].clearColor = MTLClearColorMake(0.9, 0.7, 0.5, 1.0);
        id<MTLCommandBuffer> cbdc = [q commandBuffer];
        [[cbdc renderCommandEncoderWithDescriptor:dcPass] endEncoding];
        if (dcPass.colorAttachments[0].loadAction != MTLLoadActionDontCare) {
            fprintf(stderr, "caller RenderPassDescriptor mutated in place\n"); return 1;
        }
        id<MTLBlitCommandEncoder> bldc = [cbdc blitCommandEncoder];
        [bldc copyFromTexture:htex2 toTexture:stg];
        [bldc endEncoding];
        [cbdc commit];
        [cbdc waitUntilCompleted];

        uint16_t hbuf[32 * 32 * 4];
        memset(hbuf, 0xff, sizeof(hbuf));
        [stg getBytes:hbuf bytesPerRow:32 * 8 fromRegion:MTLRegionMake2D(0, 0, 32, 32) mipmapLevel:0];
        for (int i = 0; i < 32 * 32 * 4; ++i) {
            if (hbuf[i] != 0) {
                fprintf(stderr, "DontCare aliased RGBA16Float retained non-zero/NaN 0x%04x at %d\n", hbuf[i], i);
                return 1;
            }
        }

        // (c) IOSurface sm=0 -> Managed uniformity + Compute->Blit barrier check
        NSDictionary *sprops2 = @{(id)kIOSurfaceWidth:@16, (id)kIOSurfaceHeight:@16, (id)kIOSurfaceBytesPerElement:@4, (id)kIOSurfacePixelFormat:@(0x42475241)};
        IOSurfaceRef surf2 = IOSurfaceCreate((__bridge CFDictionaryRef)sprops2);
        MTLTextureDescriptor *iosd = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:16 height:16 mipmapped:NO];
        iosd.storageMode = MTLStorageModeShared;
        iosd.usage = MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead;
        id<MTLTexture> ioSharedCoerced = [amd newTextureWithDescriptor:iosd iosurface:surf2 plane:0];
        CFRelease(surf2);
        if (!ioSharedCoerced || ioSharedCoerced.storageMode != MTLStorageModeManaged) {
            fprintf(stderr, "IOSurface sm=0->Managed coercion failed\n"); return 1;
        }

        MTLTextureDescriptor *cbd = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:16 height:16 mipmapped:NO];
        cbd.storageMode = MTLStorageModePrivate;
        cbd.usage = MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite;
        id<MTLTexture> ctex = [amd newTextureWithDescriptor:cbd];
        MTLTextureDescriptor *crd = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:16 height:16 mipmapped:NO];
        crd.storageMode = MTLStorageModeManaged;
        id<MTLTexture> cstage = [amd newTextureWithDescriptor:crd];
        id<MTLCommandBuffer> cbc = [q commandBuffer];
        id<MTLComputeCommandEncoder> cec = [cbc computeCommandEncoder];
        [cec setComputePipelineState:bcps];
        [cec setTexture:ctex atIndex:0];
        [cec dispatchThreads:MTLSizeMake(16, 16, 1) threadsPerThreadgroup:MTLSizeMake(8, 8, 1)];
        [cec endEncoding];
        id<MTLBlitCommandEncoder> blc = [cbc blitCommandEncoder];
        [blc copyFromTexture:ctex toTexture:cstage];
        [blc endEncoding];
        [cbc commit];
        [cbc waitUntilCompleted];
        uint32_t cpx = 0;
        [cstage getBytes:&cpx bytesPerRow:64 fromRegion:MTLRegionMake2D(4, 4, 1, 1) mipmapLevel:0];
        if (cpx != 0xffbf8040) {
            fprintf(stderr, "compute->blit barrier readback failed: 0x%08x\n", cpx); return 1;
        }
    }
    return 0;
}
""")
            subprocess.run(
                ["/usr/bin/xcrun", "clang", "-arch", "x86_64", "-fobjc-arc",
                 "-framework", "Foundation", "-framework", "Metal", "-framework", "IOSurface",
                 str(src_m), "-o", str(exe)],
                check=True,
            )
            res = subprocess.run([str(exe), str(shim_art)], capture_output=True, text=True)
            self.assertEqual(res.returncode, 0, f"AMD hw test failed: {res.stderr}\n{res.stdout}")


if __name__ == "__main__":
    unittest.main()
