// Ordered encoder half of the AIR lowering ABI, shared by the driver and probes.
// Pipelines are selected by synthesized reflection, never client/function names.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <IOSurface/IOSurfaceRef.h>
#import <objc/runtime.h>
#include <os/log.h>
#include <stdint.h>
#include <string.h>
#import "mbp161_amd_mtl_frontend.h"

typedef id (*FBNewPipeline)(id,SEL,id,NSUInteger,id *,NSError **) __attribute__((ns_returns_retained));
typedef id (*FBNewQueue)(id,SEL) __attribute__((ns_returns_retained));
typedef id (*FBNewQueueCount)(id,SEL,NSUInteger) __attribute__((ns_returns_retained));
typedef id (*M161NewQueueDesc)(id,SEL,id) __attribute__((ns_returns_retained));
typedef id (*M161NewTexture)(id,SEL,id) __attribute__((ns_returns_retained));
typedef id (*M161NewIOTexture)(id,SEL,id,IOSurfaceRef,NSUInteger) __attribute__((ns_returns_retained));
typedef id (*M161NewHeap)(id,SEL,id) __attribute__((ns_returns_retained));
typedef id (*M161NewHeapTex)(id,SEL,id) __attribute__((ns_returns_retained));
typedef id (*M161NewHeapTexOff)(id,SEL,id,NSUInteger) __attribute__((ns_returns_retained));
typedef id (*M161NewBufLen)(id,SEL,NSUInteger,MTLResourceOptions) __attribute__((ns_returns_retained));
typedef id (*M161NewBufBytes)(id,SEL,const void *,NSUInteger,MTLResourceOptions) __attribute__((ns_returns_retained));
typedef id (*M161NewBufNoCopy)(id,SEL,void *,NSUInteger,MTLResourceOptions,id) __attribute__((ns_returns_retained));
typedef id (*M161NewHeapBufOff)(id,SEL,NSUInteger,MTLResourceOptions,NSUInteger) __attribute__((ns_returns_retained));

static char pipelineKey, encoderKey, hooksKey, parallelKey, parallelHooksKey, deviceHooksKey, queueHooksKey, commandHooksKey;
static char gM161ComputeHooksKey, gM161ComputeDispatchedKey, gM161BlitHooksKey, gM161HeapHooksKey, gM161MtlBufferHooksKey, gM161CmdStateKey, gM161WeakCBKey;
static ptrdiff_t gM161CurrentEncoderIvarOffset = -1;
@interface FBState : NSObject
@property MTLRenderPassDescriptor *pass;
@property NSArray<NSDictionary *> *bindings;
@property NSMutableDictionary<NSNumber *, id<MTLTexture>> *clientTextures;
@property NSMutableSet<NSNumber *> *overridden;
@property BOOL busy;
@property NSMutableArray *resources;
@property NSMutableDictionary *views;
@property MTLWinding winding;
@property NSInteger vertexDrawSlot;
@property NSInteger fragmentDrawSlot;
@property NSMutableDictionary *vertexBuffers;
@property NSMutableDictionary *fragmentBuffers;
@end
@implementation FBState
- (instancetype)init { if ((self = [super init])) {
    _clientTextures = [NSMutableDictionary new]; _overridden = [NSMutableSet new];
    _resources = [NSMutableArray new]; _views = [NSMutableDictionary new];
    _vertexDrawSlot=-1;_fragmentDrawSlot=-1;_vertexBuffers=[NSMutableDictionary new];_fragmentBuffers=[NSMutableDictionary new];
} return self; }
@end

static void fail(NSString *why) {
    @throw [NSException exceptionWithName:@"FramebufferEmulationUnsupported" reason:why userInfo:nil];
}
static void hook(Class c, SEL selector, id block) {
    Method method = class_getInstanceMethod(c, selector);
    if (!method) return;
    class_replaceMethod(c, selector, imp_implementationWithBlock(block), method_getTypeEncoding(method));
}
static void record(id pipeline, MTLRenderPipelineReflection *reflection) {
    if (!pipeline) return;
    NSMutableArray *bindings = [NSMutableArray new];
    for (MTLArgument *arg in reflection.fragmentArguments) {
        if (!arg.active || arg.type != MTLArgumentTypeTexture || ![arg.name hasPrefix:@"__fbcompat_fb_attachment_"]) continue;
        NSString *number = [arg.name substringFromIndex:@"__fbcompat_fb_attachment_".length];
        NSScanner *scan = [NSScanner scannerWithString:number]; NSInteger attachment = -1;
        if (![scan scanInteger:&attachment] || !scan.atEnd || attachment < 0 || attachment > 7)
            fail(@"Invalid lowered attachment metadata");
        [bindings addObject:@{@"slot":@(arg.index), @"attachment":@(attachment), @"type":@(arg.textureType)}];
    }
    NSInteger vertex=-1,fragment=-1;
    for(MTLArgument *arg in reflection.vertexArguments)if(arg.active && arg.type==MTLArgumentTypeBuffer && [arg.name isEqual:@"__fbcompat_fb_draw"])vertex=arg.index;
    for(MTLArgument *arg in reflection.fragmentArguments)if(arg.active && arg.type==MTLArgumentTypeBuffer && [arg.name isEqual:@"__fbcompat_fb_draw"])fragment=arg.index;
    objc_setAssociatedObject(pipeline, &pipelineKey, @{@"bindings":bindings,@"vertex":@(vertex),@"fragment":@(fragment)}, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static NSUInteger width(MTLPrimitiveType type) {
    switch (type) {
        case MTLPrimitiveTypePoint: return 1;
        case MTLPrimitiveTypeLine: return 2;
        case MTLPrimitiveTypeTriangle: return 3;
        case MTLPrimitiveTypeLineStrip: return 2;
        case MTLPrimitiveTypeTriangleStrip: return 3;
        default: fail(@"Strip topology requires preserving winding and primitive identity"); return 0;
    }
}
static BOOL strip(MTLPrimitiveType type) {return type==MTLPrimitiveTypeLineStrip || type==MTLPrimitiveTypeTriangleStrip;}
static NSUInteger primitiveCount(MTLPrimitiveType type,NSUInteger count) {
    NSUInteger size=width(type);return strip(type)?(count<size?0:count-size+1):count/size;
}
static void prepare(id<MTLRenderCommandEncoder> encoder, FBState *state,NSInteger vertex,NSUInteger instance,NSUInteger primitive) {
    if (!state.pass) fail(@"Framebuffer pipeline has no tracked render pass");
    if (state.pass.renderTargetArrayLength > 1) fail(@"Layered framebuffer input requires layer-aware lowering");
    for (NSDictionary *binding in state.bindings) {
        NSUInteger slot = [binding[@"slot"] unsignedIntegerValue];
        MTLRenderPassColorAttachmentDescriptor *attachment = state.pass.colorAttachments[[binding[@"attachment"] unsignedIntegerValue]];
        id<MTLTexture> texture = state.views[@(slot)] ?: attachment.texture;
        if (!texture) fail(@"Framebuffer input attachment is absent");
        if (attachment.depthPlane) fail(@"3D attachment depth-plane views require a separate lowering");
        if (!state.views[@(slot)] && (attachment.level || attachment.slice || texture.textureType == MTLTextureType2DArray || texture.textureType == MTLTextureTypeCube)) {
            texture = [texture newTextureViewWithPixelFormat:texture.pixelFormat
                textureType:(MTLTextureType)[binding[@"type"] unsignedIntegerValue]
                levels:NSMakeRange(attachment.level, 1) slices:NSMakeRange(attachment.slice, 1)];
            if (!texture) fail(@"Cannot make framebuffer subresource view");
        }
        if (texture.textureType != [binding[@"type"] unsignedIntegerValue]) fail(@"Framebuffer texture type differs from shader lowering");
        if (!state.views[@(slot)]) {state.views[@(slot)]=texture;[state.resources addObject:texture];}
        [encoder setFragmentTexture:texture atIndex:slot];
        [state.overridden addObject:@(slot)];
    }
    uint32_t draw[4]={(uint32_t)vertex,(uint32_t)instance,(uint32_t)primitive,0};
    if(state.vertexDrawSlot>=0)[encoder setVertexBytes:draw length:sizeof(draw) atIndex:state.vertexDrawSlot];
    if(state.fragmentDrawSlot>=0)[encoder setFragmentBytes:draw length:sizeof(draw) atIndex:state.fragmentDrawSlot];
    [encoder textureBarrier];
}
static NSMutableDictionary *bufferState(FBState *state,BOOL vertex) {return vertex?state.vertexBuffers:state.fragmentBuffers;}
static void restoreBuffer(id<MTLRenderCommandEncoder> e,FBState *state,BOOL vertex,NSInteger slot) {
    if(slot<0)return;NSDictionary *binding=bufferState(state,vertex)[@(slot)];
    if(binding[@"bytes"]) {
        NSData *data=binding[@"bytes"];
        if(vertex)[e setVertexBytes:data.bytes length:data.length atIndex:slot];else [e setFragmentBytes:data.bytes length:data.length atIndex:slot];
    } else {
        id buffer=binding[@"buffer"];if(buffer==NSNull.null)buffer=nil;NSUInteger offset=[binding[@"offset"] unsignedIntegerValue];
        if(vertex)[e setVertexBuffer:buffer offset:offset atIndex:slot];else [e setFragmentBuffer:buffer offset:offset atIndex:slot];
    }
}
static void bufferHooks(Class c,BOOL vertex) {
    NSString *stage=vertex?@"Vertex":@"Fragment";
    SEL s=NSSelectorFromString([NSString stringWithFormat:@"set%@Buffer:offset:atIndex:",stage]);IMP p=class_getMethodImplementation(c,s);
    hook(c,s,^(id e,id buffer,NSUInteger offset,NSUInteger index) {
        FBState *state=objc_getAssociatedObject(e,&encoderKey);
        if(state && !state.busy)bufferState(state,vertex)[@(index)]=@{@"buffer":buffer?:NSNull.null,@"offset":@(offset)};
        ((void(*)(id,SEL,id,NSUInteger,NSUInteger))p)(e,s,buffer,offset,index);
    });
    s=NSSelectorFromString([NSString stringWithFormat:@"set%@Bytes:length:atIndex:",stage]);p=class_getMethodImplementation(c,s);
    hook(c,s,^(id e,const void *bytes,NSUInteger length,NSUInteger index) {
        FBState *state=objc_getAssociatedObject(e,&encoderKey);
        if(state && !state.busy && bytes && length)bufferState(state,vertex)[@(index)]=@{@"bytes":[NSData dataWithBytes:bytes length:length]};
        ((void(*)(id,SEL,const void *,NSUInteger,NSUInteger))p)(e,s,bytes,length,index);
    });
    s=NSSelectorFromString([NSString stringWithFormat:@"set%@Buffers:offsets:withRange:",stage]);p=class_getMethodImplementation(c,s);
    hook(c,s,^(id e,const id<MTLBuffer> *buffers,const NSUInteger *offsets,NSRange range) {
        FBState *state=objc_getAssociatedObject(e,&encoderKey);
        if(state && !state.busy && buffers && offsets)for(NSUInteger i=0;i<range.length;++i)bufferState(state,vertex)[@(range.location+i)]=@{@"buffer":(id)buffers[i]?:NSNull.null,@"offset":@(offsets[i])};
        ((void(*)(id,SEL,const id *,const NSUInteger *,NSRange))p)(e,s,buffers,offsets,range);
    });
    s=NSSelectorFromString([NSString stringWithFormat:@"set%@BufferOffset:atIndex:",stage]);p=class_getMethodImplementation(c,s);
    hook(c,s,^(id e,NSUInteger offset,NSUInteger index) {
        FBState *state=objc_getAssociatedObject(e,&encoderKey);
        if(state && !state.busy) {
            NSDictionary *old=bufferState(state,vertex)[@(index)];
            bufferState(state,vertex)[@(index)]=@{@"buffer":old[@"buffer"]?:NSNull.null,@"offset":@(offset)};
        }
        ((void(*)(id,SEL,NSUInteger,NSUInteger))p)(e,s,offset,index);
    });
}

static BOOL m161HasHook(Class c, const void *key) {
    for (Class cur = c; cur; cur = class_getSuperclass(cur)) {
        if (objc_getAssociatedObject(cur, key)) return YES;
    }
    return NO;
}
@interface M161WeakCB : NSObject
@property (weak) id<MTLCommandBuffer> cb;
@end
@implementation M161WeakCB
@end
static void m161AttachWeakCB(id enc, id<MTLCommandBuffer> cb) {
    if (!enc || !cb) return;
    M161WeakCB *box = [M161WeakCB new];
    box.cb = cb;
    objc_setAssociatedObject(enc, &gM161WeakCBKey, box, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static id<MTLCommandBuffer> m161WeakCBFor(id enc) {
    M161WeakCB *box = enc ? objc_getAssociatedObject(enc, &gM161WeakCBKey) : nil;
    return box ? box.cb : nil;
}
@interface M161CmdState : NSObject
@property NSMutableArray<id<MTLTexture>> *managedDirty;
@property BOOL flushing;
@end
@implementation M161CmdState
- (instancetype)init {
    if ((self = [super init])) { _managedDirty = [NSMutableArray new]; }
    return self;
}
@end
static id<MTLTexture> m161RootManagedTexture(id<MTLTexture> tex) {
    if (!tex) return nil;
    id<MTLTexture> cur = tex;
    while (cur.parentTexture) cur = cur.parentTexture;
    if (cur.buffer || cur.iosurface || cur.framebufferOnly || cur.storageMode != MTLStorageModeManaged || cur.sampleCount > 1) return nil;
    return cur;
}
static M161CmdState *m161CmdStateFor(id cb, BOOL create) {
    if (!cb) return nil;
    M161CmdState *cs = objc_getAssociatedObject(cb, &gM161CmdStateKey);
    if (!cs && create) {
        cs = [M161CmdState new];
        objc_setAssociatedObject(cb, &gM161CmdStateKey, cs, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return cs;
}
static void m161MarkManagedTextureDirty(id cb, id<MTLTexture> tex) {
    id<MTLTexture> root = m161RootManagedTexture(tex);
    if (!root || !cb) return;
    M161CmdState *cs = m161CmdStateFor(cb, YES);
    @synchronized(cs) {
        if (![cs.managedDirty containsObject:root]) [cs.managedDirty addObject:root];
    }
}
static void m161UnmarkManagedResource(id cb, id res) {
    M161CmdState *cs = m161CmdStateFor(cb, NO);
    if (!cs || !res) return;
    @synchronized(cs) { [cs.managedDirty removeObject:res]; }
}
static void m161RecordPassManagedTargets(id cb, MTLRenderPassDescriptor *passCopy) {
    if (!cb || !passCopy) return;
    for (NSUInteger i = 0; i < 8; ++i) {
        MTLRenderPassColorAttachmentDescriptor *ca = passCopy.colorAttachments[i];
        if (!ca) continue;
        MTLStoreAction sa = ca.storeAction;
        if (ca.texture && sa != MTLStoreActionDontCare && sa != MTLStoreActionMultisampleResolve)
            m161MarkManagedTextureDirty(cb, ca.texture);
        if (ca.resolveTexture && (sa == MTLStoreActionMultisampleResolve || sa == MTLStoreActionStoreAndMultisampleResolve))
            m161MarkManagedTextureDirty(cb, ca.resolveTexture);
    }
}
static MTLRenderPassDescriptor *m161SanitizeDiscreteRenderPass(MTLRenderPassDescriptor *desc) {
    if (!desc) return desc;
    BOOL needsClear = NO;
    for (NSUInteger i = 0; i < 8; ++i) {
        MTLRenderPassColorAttachmentDescriptor *ca = desc.colorAttachments[i];
        if (ca && ca.texture && !ca.texture.device.hasUnifiedMemory && ca.loadAction == MTLLoadActionDontCare) {
            needsClear = YES;
            break;
        }
    }
    if (!needsClear) return desc;
    MTLRenderPassDescriptor *clean = [desc copy];
    for (NSUInteger i = 0; i < 8; ++i) {
        MTLRenderPassColorAttachmentDescriptor *ca = clean.colorAttachments[i];
        if (ca && ca.texture && !ca.texture.device.hasUnifiedMemory && ca.loadAction == MTLLoadActionDontCare) {
            ca.loadAction = MTLLoadActionClear;
            ca.clearColor = MTLClearColorMake(0.0, 0.0, 0.0, 0.0);
        }
    }
    return clean;
}
static BOOL m161HasActiveEncoder(id cb) {
    if (!cb || gM161CurrentEncoderIvarOffset < 0) return NO;
    const char *raw = (const char *)(__bridge const void *)cb;
    uintptr_t enc = 0;
    memcpy(&enc, raw + gM161CurrentEncoderIvarOffset, sizeof(enc));
    return enc != 0;
}
static void m161FlushManagedDirty(id<MTLCommandBuffer> cb) {
    M161CmdState *cs = m161CmdStateFor(cb, NO);
    if (!cs || cs.flushing || cb.status >= MTLCommandBufferStatusCommitted || m161HasActiveEncoder(cb)) return;
    NSArray<id<MTLTexture>> *toSync = nil;
    @synchronized(cs) {
        if (!cs.managedDirty.count || cs.flushing) return;
        cs.flushing = YES;
        toSync = [cs.managedDirty copy];
        [cs.managedDirty removeAllObjects];
    }
    @try {
        id<MTLBlitCommandEncoder> blit = [cb blitCommandEncoder];
        if (blit) {
            for (id<MTLTexture> t in toSync) [blit synchronizeResource:t];
            [blit endEncoding];
        }
    } @catch (NSException *ex) {
        os_log_error(OS_LOG_DEFAULT, "mbp161_amd_mtl sync exception: %{public}@", ex.reason);
    } @finally {
        @synchronized(cs) { cs.flushing = NO; }
    }
}
static void m161MtlBufferHooks(Class c) { @synchronized(FBState.class) {
    if (!c || m161HasHook(c, &gM161MtlBufferHooksKey)) return;
    objc_setAssociatedObject(c, &gM161MtlBufferHooksKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SEL s = @selector(didModifyRange:);
    if (class_getInstanceMethod(c, s)) {
        IMP bp = class_getMethodImplementation(c, s);
        hook(c, s, ^(id<MTLBuffer> buf, NSRange range) {
            if (buf.storageMode != MTLStorageModeManaged) return;
            ((void(*)(id,SEL,NSRange))bp)(buf, s, range);
        });
    }
}}
static void m161ComputeHooks(Class c) { @synchronized(FBState.class) {
    if (!c || m161HasHook(c, &gM161ComputeHooksKey)) return;
    objc_setAssociatedObject(c, &gM161ComputeHooksKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SEL s = @selector(setTexture:atIndex:); IMP p = class_getMethodImplementation(c, s);
    hook(c, s, ^(id enc, id<MTLTexture> tex, NSUInteger idx) {
        if (tex && (tex.usage & MTLTextureUsageShaderWrite)) m161MarkManagedTextureDirty(m161WeakCBFor(enc), tex);
        ((void(*)(id,SEL,id,NSUInteger))p)(enc, s, tex, idx);
    });
    s = @selector(setTextures:withRange:); p = class_getMethodImplementation(c, s);
    hook(c, s, ^(id enc, const id<MTLTexture> *textures, NSRange range) {
        if (textures) {
            id cb = m161WeakCBFor(enc);
            for (NSUInteger i = 0; i < range.length; ++i)
                if (textures[i] && (textures[i].usage & MTLTextureUsageShaderWrite)) m161MarkManagedTextureDirty(cb, textures[i]);
        }
        ((void(*)(id,SEL,const id *,NSRange))p)(enc, s, textures, range);
    });
    s = @selector(dispatchThreadgroups:threadsPerThreadgroup:);
    if (class_getInstanceMethod(c, s)) {
        IMP dp = class_getMethodImplementation(c, s);
        hook(c, s, ^(id enc, MTLSize tg, MTLSize tptg) {
            objc_setAssociatedObject(enc, &gM161ComputeDispatchedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            ((void(*)(id,SEL,MTLSize,MTLSize))dp)(enc, s, tg, tptg);
        });
    }
    s = @selector(dispatchThreadgroupsWithIndirectBuffer:indirectBufferOffset:threadsPerThreadgroup:);
    if (class_getInstanceMethod(c, s)) {
        IMP dp = class_getMethodImplementation(c, s);
        hook(c, s, ^(id enc, id buf, NSUInteger off, MTLSize tptg) {
            objc_setAssociatedObject(enc, &gM161ComputeDispatchedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            ((void(*)(id,SEL,id,NSUInteger,MTLSize))dp)(enc, s, buf, off, tptg);
        });
    }
    s = @selector(dispatchThreads:threadsPerThreadgroup:);
    if (class_getInstanceMethod(c, s)) {
        IMP dp = class_getMethodImplementation(c, s);
        hook(c, s, ^(id enc, MTLSize th, MTLSize tptg) {
            objc_setAssociatedObject(enc, &gM161ComputeDispatchedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            ((void(*)(id,SEL,MTLSize,MTLSize))dp)(enc, s, th, tptg);
        });
    }
    s = @selector(endEncoding);
    if (class_getInstanceMethod(c, s)) {
        IMP ep = class_getMethodImplementation(c, s);
        hook(c, s, ^(id enc) {
            if (objc_getAssociatedObject(enc, &gM161ComputeDispatchedKey)) {
                @try {
                    [(id<MTLComputeCommandEncoder>)enc memoryBarrierWithScope:(MTLBarrierScopeBuffers | MTLBarrierScopeTextures)];
                } @catch (NSException *ex) {
                    (void)ex;
                }
            }
            ((void(*)(id,SEL))ep)(enc, s);
        });
    }
}}
static void m161BlitHooks(Class c) { @synchronized(FBState.class) {
    if (!c || m161HasHook(c, &gM161BlitHooksKey)) return;
    objc_setAssociatedObject(c, &gM161BlitHooksKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SEL s = @selector(synchronizeResource:); IMP p = class_getMethodImplementation(c, s);
    hook(c, s, ^(id enc, id<MTLResource> res) {
        if (!res || res.storageMode != MTLStorageModeManaged) return;
        id cb = m161WeakCBFor(enc);
        M161CmdState *cs = m161CmdStateFor(cb, NO);
        if (cs && !cs.flushing) m161UnmarkManagedResource(cb, res);
        ((void(*)(id,SEL,id))p)(enc, s, res);
    });
    s = @selector(synchronizeTexture:slice:level:); p = class_getMethodImplementation(c, s);
    hook(c, s, ^(id enc, id<MTLTexture> tex, NSUInteger slice, NSUInteger level) {
        if (!tex || tex.storageMode != MTLStorageModeManaged) return;
        id cb = m161WeakCBFor(enc);
        M161CmdState *cs = m161CmdStateFor(cb, NO);
        if (cs && !cs.flushing) m161UnmarkManagedResource(cb, m161RootManagedTexture(tex) ?: tex);
        ((void(*)(id,SEL,id,NSUInteger,NSUInteger))p)(enc, s, tex, slice, level);
    });
    s = @selector(copyFromTexture:toTexture:);
    if (class_getInstanceMethod(c, s)) {
        IMP cp = class_getMethodImplementation(c, s);
        hook(c, s, ^(id enc, id<MTLTexture> src, id<MTLTexture> dst) {
            m161MarkManagedTextureDirty(m161WeakCBFor(enc), dst);
            ((void(*)(id,SEL,id,id))cp)(enc, s, src, dst);
        });
    }
    s = @selector(copyFromTexture:sourceSlice:sourceLevel:toTexture:destinationSlice:destinationLevel:sliceCount:levelCount:);
    if (class_getInstanceMethod(c, s)) {
        IMP cp = class_getMethodImplementation(c, s);
        hook(c, s, ^(id enc, id<MTLTexture> src, NSUInteger ss, NSUInteger sl, id<MTLTexture> dst, NSUInteger ds, NSUInteger dl, NSUInteger sc, NSUInteger lc) {
            m161MarkManagedTextureDirty(m161WeakCBFor(enc), dst);
            ((void(*)(id,SEL,id,NSUInteger,NSUInteger,id,NSUInteger,NSUInteger,NSUInteger,NSUInteger))cp)(enc, s, src, ss, sl, dst, ds, dl, sc, lc);
        });
    }
    s = @selector(copyFromTexture:sourceSlice:sourceLevel:sourceOrigin:sourceSize:toTexture:destinationSlice:destinationLevel:destinationOrigin:);
    if (class_getInstanceMethod(c, s)) {
        IMP cp = class_getMethodImplementation(c, s);
        hook(c, s, ^(id enc, id<MTLTexture> src, NSUInteger ss, NSUInteger sl, MTLOrigin so, MTLSize sz, id<MTLTexture> dst, NSUInteger ds, NSUInteger dl, MTLOrigin dorig) {
            m161MarkManagedTextureDirty(m161WeakCBFor(enc), dst);
            ((void(*)(id,SEL,id,NSUInteger,NSUInteger,MTLOrigin,MTLSize,id,NSUInteger,NSUInteger,MTLOrigin))cp)(enc, s, src, ss, sl, so, sz, dst, ds, dl, dorig);
        });
    }
    s = @selector(copyFromTexture:sourceSlice:sourceLevel:sourceOrigin:sourceSize:toTexture:destinationSlice:destinationLevel:destinationOrigin:options:);
    if (class_getInstanceMethod(c, s)) {
        IMP cp = class_getMethodImplementation(c, s);
        hook(c, s, ^(id enc, id<MTLTexture> src, NSUInteger ss, NSUInteger sl, MTLOrigin so, MTLSize sz, id<MTLTexture> dst, NSUInteger ds, NSUInteger dl, MTLOrigin dorig, MTLBlitOption opt) {
            m161MarkManagedTextureDirty(m161WeakCBFor(enc), dst);
            ((void(*)(id,SEL,id,NSUInteger,NSUInteger,MTLOrigin,MTLSize,id,NSUInteger,NSUInteger,MTLOrigin,MTLBlitOption))cp)(enc, s, src, ss, sl, so, sz, dst, ds, dl, dorig, opt);
        });
    }
}}
static BOOL m161IsDepthOrStencilFormat(MTLPixelFormat fmt) {
    return (fmt >= 250 && fmt <= 262);
}
static MTLTextureDescriptor *m161CoerceDiscreteTextureDescriptor(id<MTLDevice> dev, MTLTextureDescriptor *desc, BOOL forIOSurface) {
    if (!desc || !dev || dev.hasUnifiedMemory) return desc;
    BOOL isMultiOrDepth = (desc.sampleCount > 1 ||
                           desc.textureType == MTLTextureType2DMultisample ||
                           desc.textureType == MTLTextureType2DMultisampleArray ||
                           m161IsDepthOrStencilFormat(desc.pixelFormat));
    BOOL fixStorage = (desc.storageMode == MTLStorageModeShared);
    BOOL fixHazard = (desc.hazardTrackingMode == MTLHazardTrackingModeUntracked);
    BOOL fixUsage = (!isMultiOrDepth && (desc.usage & MTLTextureUsageRenderTarget) && !(desc.usage & MTLTextureUsageShaderRead));
    if (!fixStorage && !fixHazard && !fixUsage) return desc;
    MTLTextureDescriptor *copy = [desc copy];
    if (fixStorage) copy.storageMode = (!forIOSurface && isMultiOrDepth) ? MTLStorageModePrivate : MTLStorageModeManaged;
    if (fixHazard) copy.hazardTrackingMode = MTLHazardTrackingModeTracked;
    if (fixUsage) copy.usage |= MTLTextureUsageShaderRead;
    return copy;
}
static MTLResourceOptions m161CoerceDiscreteBufferOptions(id<MTLDevice> dev, MTLResourceOptions opts) {
    if (!dev || dev.hasUnifiedMemory) return opts;
    if ((opts & MTLResourceStorageModeMask) == MTLResourceStorageModeManaged) {
        opts = (opts & ~MTLResourceStorageModeMask) | MTLResourceStorageModeShared;
    }
    if ((opts & MTLResourceHazardTrackingModeMask) == MTLResourceHazardTrackingModeUntracked) {
        opts = (opts & ~MTLResourceHazardTrackingModeMask) | MTLResourceHazardTrackingModeTracked;
    }
    return opts;
}
static MTLHeapDescriptor *m161CoerceDiscreteHeapDescriptor(id<MTLDevice> dev, MTLHeapDescriptor *desc) {
    if (!desc || !dev || dev.hasUnifiedMemory) return desc;
    BOOL fixStorage = (desc.storageMode == MTLStorageModeShared);
    BOOL fixHazard = (desc.type == MTLHeapTypeAutomatic && desc.hazardTrackingMode != MTLHazardTrackingModeTracked);
    if (!fixStorage && !fixHazard) return desc;
    MTLHeapDescriptor *copy = [desc copy];
    if (fixStorage) copy.storageMode = MTLStorageModePrivate;
    if (fixHazard) copy.hazardTrackingMode = MTLHazardTrackingModeTracked;
    return copy;
}
static MTLTextureDescriptor *m161CoerceHeapTextureDescriptor(id<MTLHeap> heap, MTLTextureDescriptor *desc) {
    if (!desc || !heap || heap.device.hasUnifiedMemory) return desc;
    BOOL fixStorage = (desc.storageMode != heap.storageMode);
    BOOL fixHazard = (heap.hazardTrackingMode == MTLHazardTrackingModeTracked &&
                      desc.hazardTrackingMode == MTLHazardTrackingModeUntracked);
    if (!fixStorage && !fixHazard) return desc;
    MTLTextureDescriptor *copy = [desc copy];
    if (fixStorage) copy.storageMode = heap.storageMode;
    if (fixHazard) copy.hazardTrackingMode = MTLHazardTrackingModeTracked;
    return copy;
}
static MTLResourceOptions m161CoerceHeapBufferOptions(id<MTLHeap> heap, MTLResourceOptions opts) {
    if (!heap || heap.device.hasUnifiedMemory) return opts;
    MTLResourceOptions modeBits = ((MTLResourceOptions)heap.storageMode) << MTLResourceStorageModeShift;
    opts = (opts & ~MTLResourceStorageModeMask) | modeBits;
    if (heap.hazardTrackingMode == MTLHazardTrackingModeTracked &&
        (opts & MTLResourceHazardTrackingModeMask) == MTLResourceHazardTrackingModeUntracked) {
        opts = (opts & ~MTLResourceHazardTrackingModeMask) | MTLResourceHazardTrackingModeTracked;
    }
    return opts;
}
static void m161HeapHooks(Class c) { @synchronized(FBState.class) {
    if (!c || m161HasHook(c, &gM161HeapHooksKey)) return;
    objc_setAssociatedObject(c, &gM161HeapHooksKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SEL s = @selector(newTextureWithDescriptor:);
    if (class_getInstanceMethod(c, s)) {
        IMP hp = class_getMethodImplementation(c, s);
        hook(c, s, ^id(id<MTLHeap> heap, MTLTextureDescriptor *desc) __attribute__((ns_returns_retained)) {
            return ((M161NewHeapTex)hp)(heap, s, m161CoerceHeapTextureDescriptor(heap, desc));
        });
    }
    s = @selector(newTextureWithDescriptor:offset:);
    if (class_getInstanceMethod(c, s)) {
        IMP hp = class_getMethodImplementation(c, s);
        hook(c, s, ^id(id<MTLHeap> heap, MTLTextureDescriptor *desc, NSUInteger off) __attribute__((ns_returns_retained)) {
            return ((M161NewHeapTexOff)hp)(heap, s, m161CoerceHeapTextureDescriptor(heap, desc), off);
        });
    }
    s = @selector(newBufferWithLength:options:);
    if (class_getInstanceMethod(c, s)) {
        IMP hp = class_getMethodImplementation(c, s);
        hook(c, s, ^id(id<MTLHeap> heap, NSUInteger len, MTLResourceOptions opts) __attribute__((ns_returns_retained)) {
            id b = ((M161NewBufLen)hp)(heap, s, len, m161CoerceHeapBufferOptions(heap, opts));
            if (b) m161MtlBufferHooks(object_getClass(b));
            return b;
        });
    }
    s = @selector(newBufferWithLength:options:offset:);
    if (class_getInstanceMethod(c, s)) {
        IMP hp = class_getMethodImplementation(c, s);
        hook(c, s, ^id(id<MTLHeap> heap, NSUInteger len, MTLResourceOptions opts, NSUInteger off) __attribute__((ns_returns_retained)) {
            id b = ((M161NewHeapBufOff)hp)(heap, s, len, m161CoerceHeapBufferOptions(heap, opts), off);
            if (b) m161MtlBufferHooks(object_getClass(b));
            return b;
        });
    }
}}

static void encoderHooks(Class c) { @synchronized(FBState.class) {
    if (!c || m161HasHook(c, &hooksKey)) return;
    objc_setAssociatedObject(c, &hooksKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    bufferHooks(c,YES);bufferHooks(c,NO);
    SEL s = @selector(setFragmentTexture:atIndex:); IMP p = class_getMethodImplementation(c, s);
    hook(c,s,^(id e,id texture,NSUInteger index) {
        FBState *state = objc_getAssociatedObject(e,&encoderKey);
        if (state && !state.busy) { if (texture) state.clientTextures[@(index)] = texture; else [state.clientTextures removeObjectForKey:@(index)]; }
        ((void(*)(id,SEL,id,NSUInteger))p)(e,s,texture,index);
    });
    s=@selector(setFrontFacingWinding:);p=class_getMethodImplementation(c,s);
    hook(c,s,^(id e,MTLWinding winding) {
        FBState *state=objc_getAssociatedObject(e,&encoderKey);if(state && !state.busy)state.winding=winding;
        ((void(*)(id,SEL,MTLWinding))p)(e,s,winding);
    });
    s = @selector(setFragmentTextures:withRange:); p = class_getMethodImplementation(c,s);
    hook(c,s,^(id e,const id<MTLTexture> *textures,NSRange range) {
        FBState *state = objc_getAssociatedObject(e,&encoderKey);
        if (state && !state.busy && textures) for (NSUInteger i=0;i<range.length;++i) {
            if (textures[i]) state.clientTextures[@(range.location+i)] = textures[i];
            else [state.clientTextures removeObjectForKey:@(range.location+i)];
        }
        ((void(*)(id,SEL,const id *,NSRange))p)(e,s,textures,range);
    });
    s = @selector(setRenderPipelineState:); p = class_getMethodImplementation(c,s);
    hook(c,s,^(id<MTLRenderCommandEncoder> e,id ps) {
        FBState *state = objc_getAssociatedObject(e,&encoderKey);
        if(!state){((void(*)(id,SEL,id))p)(e,s,ps);return;}
        state.busy = YES;
        @try {
            for (NSNumber *slot in state.overridden) [e setFragmentTexture:state.clientTextures[slot] atIndex:slot.unsignedIntegerValue];
            restoreBuffer(e,state,YES,state.vertexDrawSlot);restoreBuffer(e,state,NO,state.fragmentDrawSlot);
        }
        @finally { state.busy = NO; }
        [state.overridden removeAllObjects]; [state.views removeAllObjects]; NSDictionary *info=objc_getAssociatedObject(ps,&pipelineKey);
        state.bindings=info[@"bindings"];state.vertexDrawSlot=info?[info[@"vertex"] integerValue]:-1;state.fragmentDrawSlot=info?[info[@"fragment"] integerValue]:-1;
        ((void(*)(id,SEL,id))p)(e,s,ps);
    });
    SEL direct = @selector(drawPrimitives:vertexStart:vertexCount:instanceCount:baseInstance:);
    IMP directIMP = class_getMethodImplementation(c,direct);
    void (^drawDirect)(id,MTLPrimitiveType,NSUInteger,NSUInteger,NSUInteger,NSUInteger) =
        ^(id e,MTLPrimitiveType type,NSUInteger start,NSUInteger count,NSUInteger instances,NSUInteger base) {
        FBState *state = objc_getAssociatedObject(e,&encoderKey);
        if (!state.bindings.count || state.busy) {
            ((void(*)(id,SEL,NSUInteger,NSUInteger,NSUInteger,NSUInteger,NSUInteger))directIMP)(e,direct,type,start,count,instances,base); return;
        }
        NSUInteger size = width(type);
        state.busy = YES;
        @try {
            for (NSUInteger instance=0;instance<instances;++instance)
                for (NSUInteger primitive=0;primitive<primitiveCount(type,count);++primitive) {
                    prepare(e,state,start,base,primitive);
                    if(type==MTLPrimitiveTypeTriangleStrip)[e setFrontFacingWinding:state.winding^(primitive&1)];
                    ((void(*)(id,SEL,NSUInteger,NSUInteger,NSUInteger,NSUInteger,NSUInteger))directIMP)(e,direct,type,start+primitive*(strip(type)?1:size),size,1,base+instance);
                }
        } @finally { if(type==MTLPrimitiveTypeTriangleStrip)[e setFrontFacingWinding:state.winding];state.busy = NO; }
    };
    hook(c,direct,^(id e,NSUInteger a,NSUInteger b,NSUInteger n,NSUInteger i,NSUInteger base){drawDirect(e,a,b,n,i,base);});
    s=@selector(drawPrimitives:vertexStart:vertexCount:instanceCount:); p=class_getMethodImplementation(c,s);
    hook(c,s,^(id e,NSUInteger a,NSUInteger b,NSUInteger n,NSUInteger i){
        FBState *state=objc_getAssociatedObject(e,&encoderKey);
        if (state.bindings.count && !state.busy) drawDirect(e,a,b,n,i,0);
        else ((void(*)(id,SEL,NSUInteger,NSUInteger,NSUInteger,NSUInteger))p)(e,s,a,b,n,i);
    });
    s=@selector(drawPrimitives:vertexStart:vertexCount:); p=class_getMethodImplementation(c,s);
    hook(c,s,^(id e,NSUInteger a,NSUInteger b,NSUInteger n){
        FBState *state=objc_getAssociatedObject(e,&encoderKey);
        if (state.bindings.count && !state.busy) drawDirect(e,a,b,n,1,0);
        else ((void(*)(id,SEL,NSUInteger,NSUInteger,NSUInteger))p)(e,s,a,b,n);
    });
    SEL indexed=@selector(drawIndexedPrimitives:indexCount:indexType:indexBuffer:indexBufferOffset:instanceCount:baseVertex:baseInstance:);
    IMP indexedIMP=class_getMethodImplementation(c,indexed);
    void (^drawIndexed)(id,MTLPrimitiveType,NSUInteger,MTLIndexType,id,NSUInteger,NSUInteger,NSInteger,NSUInteger)=
        ^(id e,MTLPrimitiveType type,NSUInteger count,MTLIndexType it,id buffer,NSUInteger offset,NSUInteger instances,NSInteger vertex,NSUInteger base) {
        FBState *state=objc_getAssociatedObject(e,&encoderKey);
        if (!state.bindings.count || state.busy) {
            ((void(*)(id,SEL,NSUInteger,NSUInteger,NSUInteger,id,NSUInteger,NSUInteger,NSInteger,NSUInteger))indexedIMP)(e,indexed,type,count,it,buffer,offset,instances,vertex,base); return;
        }
        NSUInteger size=width(type),stride=it==MTLIndexTypeUInt16?2:4;
        state.busy=YES;
        @try {
            for(NSUInteger instance=0;instance<instances;++instance)
                for(NSUInteger primitive=0;primitive<primitiveCount(type,count);++primitive) {
                    prepare(e,state,vertex,base,primitive);
                    if(type==MTLPrimitiveTypeTriangleStrip)[e setFrontFacingWinding:state.winding^(primitive&1)];
                    ((void(*)(id,SEL,NSUInteger,NSUInteger,NSUInteger,id,NSUInteger,NSUInteger,NSInteger,NSUInteger))indexedIMP)(e,indexed,type,size,it,buffer,offset+primitive*(strip(type)?1:size)*stride,1,vertex,base+instance);
                }
        } @finally {if(type==MTLPrimitiveTypeTriangleStrip)[e setFrontFacingWinding:state.winding];state.busy=NO;}
    };
    hook(c,indexed,^(id e,NSUInteger a,NSUInteger n,NSUInteger t,id b,NSUInteger o,NSUInteger i,NSInteger v,NSUInteger base){drawIndexed(e,a,n,t,b,o,i,v,base);});
    s=@selector(drawIndexedPrimitives:indexCount:indexType:indexBuffer:indexBufferOffset:instanceCount:);p=class_getMethodImplementation(c,s);
    hook(c,s,^(id e,NSUInteger a,NSUInteger n,NSUInteger t,id b,NSUInteger o,NSUInteger i){
        FBState *state=objc_getAssociatedObject(e,&encoderKey);
        if(state.bindings.count && !state.busy)drawIndexed(e,a,n,t,b,o,i,0,0);
        else ((void(*)(id,SEL,NSUInteger,NSUInteger,NSUInteger,id,NSUInteger,NSUInteger))p)(e,s,a,n,t,b,o,i);
    });
    s=@selector(drawIndexedPrimitives:indexCount:indexType:indexBuffer:indexBufferOffset:);p=class_getMethodImplementation(c,s);
    hook(c,s,^(id e,NSUInteger a,NSUInteger n,NSUInteger t,id b,NSUInteger o){
        FBState *state=objc_getAssociatedObject(e,&encoderKey);
        if(state.bindings.count && !state.busy)drawIndexed(e,a,n,t,b,o,1,0,0);
        else ((void(*)(id,SEL,NSUInteger,NSUInteger,NSUInteger,id,NSUInteger))p)(e,s,a,n,t,b,o);
    });
    // Do not silently execute a lowered shader with unbound attachments.
    s=@selector(drawPrimitives:indirectBuffer:indirectBufferOffset:);p=class_getMethodImplementation(c,s);
    hook(c,s,^(id e,NSUInteger a,id b,NSUInteger o){
        FBState *state=objc_getAssociatedObject(e,&encoderKey);
        if(state.bindings.count)fail(@"Indirect draws need GPU-side primitive expansion");
        ((void(*)(id,SEL,NSUInteger,id,NSUInteger))p)(e,s,a,b,o);
    });
    s=@selector(drawIndexedPrimitives:indexType:indexBuffer:indexBufferOffset:indirectBuffer:indirectBufferOffset:);p=class_getMethodImplementation(c,s);
    hook(c,s,^(id e,NSUInteger a,NSUInteger t,id b,NSUInteger o,id indirect,NSUInteger io){
        FBState *state=objc_getAssociatedObject(e,&encoderKey);
        if(state.bindings.count)fail(@"Indirect indexed draws need GPU-side primitive expansion");
        ((void(*)(id,SEL,NSUInteger,NSUInteger,id,NSUInteger,id,NSUInteger))p)(e,s,a,t,b,o,indirect,io);
    });
}}

static FBState *trackEncoder(id e,MTLRenderPassDescriptor *desc) {
    if(!e)return nil;
    encoderHooks(object_getClass(e));FBState *state=[FBState new];state.pass=[desc copy];
    objc_setAssociatedObject(e,&encoderKey,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);return state;
}
static void parallelHooks(Class c) { @synchronized(FBState.class) {
    if(!c || m161HasHook(c,&parallelHooksKey))return;
    objc_setAssociatedObject(c,&parallelHooksKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SEL selector=@selector(renderCommandEncoder);IMP original=class_getMethodImplementation(c,selector);
    hook(c,selector,^id(id parent) {
        id e=((id(*)(id,SEL))original)(parent,selector);if(!e)return nil;
        NSDictionary *context=objc_getAssociatedObject(parent,&parallelKey);
        FBState *state=trackEncoder(e,context[@"pass"]);NSMutableArray *lifetime=context[@"lifetime"];
        @synchronized(lifetime){[lifetime addObject:state];}return e;
    });
}}

static void commandHooks(Class c) { @synchronized(FBState.class) {
    if(!c || m161HasHook(c,&commandHooksKey))return;
    objc_setAssociatedObject(c,&commandHooksKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SEL s=@selector(renderCommandEncoderWithDescriptor:);IMP p=class_getMethodImplementation(c,s);
    hook(c,s,^id(id command,MTLRenderPassDescriptor *desc){
        MTLRenderPassDescriptor *clean=m161SanitizeDiscreteRenderPass(desc);
        id e=((id(*)(id,SEL,id))p)(command,s,clean);if(!e)return nil;
        FBState *state=trackEncoder(e,clean);
        m161RecordPassManagedTargets(command,state.pass);
        [command addCompletedHandler:^(id<MTLCommandBuffer> finished){(void)finished;(void)state.resources;}];
        return e;
    });
    s=@selector(parallelRenderCommandEncoderWithDescriptor:);p=class_getMethodImplementation(c,s);
    hook(c,s,^id(id command,MTLRenderPassDescriptor *desc) {
        MTLRenderPassDescriptor *clean=m161SanitizeDiscreteRenderPass(desc);
        id parent=((id(*)(id,SEL,id))p)(command,s,clean);if(!parent)return nil;
        MTLRenderPassDescriptor *passCopy=[clean copy];
        m161RecordPassManagedTargets(command,passCopy);
        parallelHooks(object_getClass(parent));NSMutableArray *lifetime=[NSMutableArray new];
        objc_setAssociatedObject(parent,&parallelKey,@{@"pass":passCopy,@"lifetime":lifetime},OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [command addCompletedHandler:^(id<MTLCommandBuffer> finished){(void)finished;(void)lifetime.count;}];return parent;
    });
    SEL cs=@selector(computeCommandEncoder);
    if(class_getInstanceMethod(c,cs)){IMP cp=class_getMethodImplementation(c,cs);hook(c,cs,^id(id cb){id e=((id(*)(id,SEL))cp)(cb,cs);if(e){m161AttachWeakCB(e,cb);m161ComputeHooks(object_getClass(e));}return e;});}
    cs=@selector(computeCommandEncoderWithDispatchType:);
    if(class_getInstanceMethod(c,cs)){IMP cp=class_getMethodImplementation(c,cs);hook(c,cs,^id(id cb,MTLDispatchType dt){id e=((id(*)(id,SEL,MTLDispatchType))cp)(cb,cs,dt);if(e){m161AttachWeakCB(e,cb);m161ComputeHooks(object_getClass(e));}return e;});}
    cs=@selector(computeCommandEncoderWithDescriptor:);
    if(class_getInstanceMethod(c,cs)){IMP cp=class_getMethodImplementation(c,cs);hook(c,cs,^id(id cb,id d){id e=((id(*)(id,SEL,id))cp)(cb,cs,d);if(e){m161AttachWeakCB(e,cb);m161ComputeHooks(object_getClass(e));}return e;});}
    s=@selector(blitCommandEncoder);p=class_getMethodImplementation(c,s);
    hook(c,s,^id(id cb){id e=((id(*)(id,SEL))p)(cb,s);if(e){m161AttachWeakCB(e,cb);m161BlitHooks(object_getClass(e));}return e;});
    s=@selector(blitCommandEncoderWithDescriptor:);
    if(class_getInstanceMethod(c,s)){IMP bp=class_getMethodImplementation(c,s);hook(c,s,^id(id cb,id d){id e=((id(*)(id,SEL,id))bp)(cb,s,d);if(e){m161AttachWeakCB(e,cb);m161BlitHooks(object_getClass(e));}return e;});}
    s=@selector(encodeSignalEvent:value:);
    if(class_getInstanceMethod(c,s)){IMP sp=class_getMethodImplementation(c,s);hook(c,s,^(id<MTLCommandBuffer> cb,id ev,uint64_t val){m161FlushManagedDirty(cb);((void(*)(id,SEL,id,uint64_t))sp)(cb,s,ev,val);});}
    s=@selector(commit);p=class_getMethodImplementation(c,s);
    hook(c,s,^(id<MTLCommandBuffer> cb){m161FlushManagedDirty(cb);((void(*)(id,SEL))p)(cb,s);});
}}

static void queueHooks(Class c) { @synchronized(FBState.class) {
    if(!c || m161HasHook(c,&queueHooksKey))return;
    objc_setAssociatedObject(c,&queueHooksKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    for(NSString *name in @[@"commandBuffer",@"commandBufferWithUnretainedReferences"]) {
        SEL selector=NSSelectorFromString(name);IMP original=class_getMethodImplementation(c,selector);
        hook(c,selector,^id(id queue){id cb=((id(*)(id,SEL))original)(queue,selector);if(cb)commandHooks(object_getClass(cb));return cb;});
    }
    SEL selector=@selector(commandBufferWithDescriptor:);
    if(class_getInstanceMethod(c,selector)) {
        IMP original=class_getMethodImplementation(c,selector);
        hook(c,selector,^id(id queue,id desc){id cb=((id(*)(id,SEL,id))original)(queue,selector,desc);if(cb)commandHooks(object_getClass(cb));return cb;});
    }
}}
static void deviceHooks(Class c) { @synchronized(FBState.class) {
    if(!c || m161HasHook(c,&deviceHooksKey))return;
    objc_setAssociatedObject(c,&deviceHooksKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SEL options=@selector(newRenderPipelineStateWithDescriptor:options:reflection:error:);
    IMP optionsIMP=class_getMethodImplementation(c,options);
    id (^create)(id,id,NSUInteger,id *,NSError **)=^id(id d,id desc,NSUInteger flags,id *reflection,NSError **error){
        if(!desc || (flags & MTLPipelineOptionFailOnBinaryArchiveMiss))
            return ((FBNewPipeline)optionsIMP)(d,options,desc,flags,reflection,error);
        MTLRenderPipelineDescriptor *lowered=[desc copy];
        lowered.fragmentFunction=FBFramebufferFunction(lowered.fragmentFunction,lowered.rasterSampleCount,error);
        if(!lowered.fragmentFunction || lowered.fragmentFunction==[desc fragmentFunction])
            return ((FBNewPipeline)optionsIMP)(d,options,desc,flags,reflection,error);
        lowered.vertexFunction=FBFramebufferVertexFunction(lowered.vertexFunction,error);
        lowered.binaryArchives=@[];
        MTLRenderPipelineReflection *internal=nil;
        id ps=((FBNewPipeline)optionsIMP)(d,options,lowered,flags|MTLPipelineOptionArgumentInfo,&internal,error);
        record(ps,internal);if(reflection)*reflection=internal;return ps;
    };
    hook(c,options,^id(id d,id desc,NSUInteger flags,id *reflection,NSError **error) __attribute__((ns_returns_retained)) {return create(d,desc,flags,reflection,error);});
    SEL s=@selector(newRenderPipelineStateWithDescriptor:error:);
    hook(c,s,^id(id d,id desc,NSError **error) __attribute__((ns_returns_retained)) {return create(d,desc,0,NULL,error);});
    s=@selector(newRenderPipelineStateWithDescriptor:completionHandler:);
    hook(c,s,^(id d,MTLRenderPipelineDescriptor *desc,void (^completion)(id,NSError *)) {
        MTLRenderPipelineDescriptor *copy=[desc copy];
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT,0),^{
            NSError *error=nil;id ps=create(d,copy,0,NULL,&error);completion(ps,error);
        });
    });
    s=@selector(newRenderPipelineStateWithDescriptor:options:completionHandler:);
    hook(c,s,^(id d,MTLRenderPipelineDescriptor *desc,NSUInteger flags,void (^completion)(id,id,NSError *)) {
        MTLRenderPipelineDescriptor *copy=[desc copy];
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT,0),^{
            NSError *error=nil;id reflection=nil;id ps=create(d,copy,flags,&reflection,&error);completion(ps,reflection,error);
        });
    });

    s=@selector(newTextureWithDescriptor:);
    if(class_getInstanceMethod(c,s)){
        IMP tp=class_getMethodImplementation(c,s);
        hook(c,s,^id(id<MTLDevice> dev,MTLTextureDescriptor *desc) __attribute__((ns_returns_retained)) {
            return ((M161NewTexture)tp)(dev,s,m161CoerceDiscreteTextureDescriptor(dev,desc,NO));
        });
    }
    s=@selector(newTextureWithDescriptor:iosurface:plane:);
    if(class_getInstanceMethod(c,s)){
        IMP itp=class_getMethodImplementation(c,s);
        hook(c,s,^id(id<MTLDevice> dev,MTLTextureDescriptor *desc,IOSurfaceRef surf,NSUInteger plane) __attribute__((ns_returns_retained)) {
            return ((M161NewIOTexture)itp)(dev,s,m161CoerceDiscreteTextureDescriptor(dev,desc,YES),surf,plane);
        });
    }
    s=@selector(newHeapWithDescriptor:);
    if(class_getInstanceMethod(c,s)){
        IMP hp=class_getMethodImplementation(c,s);
        hook(c,s,^id(id<MTLDevice> dev,MTLHeapDescriptor *desc) __attribute__((ns_returns_retained)) {
            id heap=((M161NewHeap)hp)(dev,s,m161CoerceDiscreteHeapDescriptor(dev,desc));
            if(heap)m161HeapHooks(object_getClass(heap));
            return heap;
        });
    }
    s=@selector(newBufferWithLength:options:);
    if(class_getInstanceMethod(c,s)){
        IMP bp=class_getMethodImplementation(c,s);
        hook(c,s,^id(id<MTLDevice> dev,NSUInteger len,MTLResourceOptions opts) __attribute__((ns_returns_retained)) {
            id b=((M161NewBufLen)bp)(dev,s,len,m161CoerceDiscreteBufferOptions(dev,opts));
            if(b)m161MtlBufferHooks(object_getClass(b));
            return b;
        });
    }
    s=@selector(newBufferWithBytes:length:options:);
    if(class_getInstanceMethod(c,s)){
        IMP bp=class_getMethodImplementation(c,s);
        hook(c,s,^id(id<MTLDevice> dev,const void *bytes,NSUInteger len,MTLResourceOptions opts) __attribute__((ns_returns_retained)) {
            id b=((M161NewBufBytes)bp)(dev,s,bytes,len,m161CoerceDiscreteBufferOptions(dev,opts));
            if(b)m161MtlBufferHooks(object_getClass(b));
            return b;
        });
    }
    s=@selector(newBufferWithBytesNoCopy:length:options:deallocator:);
    if(class_getInstanceMethod(c,s)){
        IMP bp=class_getMethodImplementation(c,s);
        hook(c,s,^id(id<MTLDevice> dev,void *ptr,NSUInteger len,MTLResourceOptions opts,id dealloc) __attribute__((ns_returns_retained)) {
            id b=((M161NewBufNoCopy)bp)(dev,s,ptr,len,m161CoerceDiscreteBufferOptions(dev,opts),dealloc);
            if(b)m161MtlBufferHooks(object_getClass(b));
            return b;
        });
    }
    SEL noCopySel=NSSelectorFromString(@"newTextureWithBytesNoCopy:length:descriptor:deallocator:");
    class_replaceMethod(c,noCopySel,imp_implementationWithBlock(^id(id<MTLDevice> dev,void *ptr,NSUInteger len,id desc,id dealloc) __attribute__((ns_returns_retained)) {
        (void)dev;(void)ptr;(void)len;(void)desc;(void)dealloc;return nil;
    }),"@48@0:8^v16Q24@32@?40");
    s=@selector(newCommandQueue);IMP p=class_getMethodImplementation(c,s);
    hook(c,s,^id(id device) __attribute__((ns_returns_retained)) {id queue=((FBNewQueue)p)(device,s);if(queue)queueHooks(object_getClass(queue));return queue;});
    s=@selector(newCommandQueueWithMaxCommandBufferCount:);p=class_getMethodImplementation(c,s);
    hook(c,s,^id(id device,NSUInteger count) __attribute__((ns_returns_retained)) {id queue=((FBNewQueueCount)p)(device,s,count);if(queue)queueHooks(object_getClass(queue));return queue;});
    s=@selector(newCommandQueueWithDescriptor:);
    if(class_getInstanceMethod(c,s)){IMP qp=class_getMethodImplementation(c,s);hook(c,s,^id(id device,id d) __attribute__((ns_returns_retained)) {id queue=((M161NewQueueDesc)qp)(device,s,d);if(queue)queueHooks(object_getClass(queue));return queue;});}
}}

__attribute__((visibility("default"))) void M161AMDMetalShimInstall(void) {
    @autoreleasepool {
        Class baseCb = objc_getClass("_MTLCommandBuffer");
        if (baseCb && gM161CurrentEncoderIvarOffset < 0) {
            Ivar iv = class_getInstanceVariable(baseCb, "_currentCommandEncoder");
            if (iv) gM161CurrentEncoderIvarOffset = ivar_getOffset(iv);
        }
        Class amdDev = objc_getClass("GFX10_MtlDevice");
        if (amdDev) deviceHooks(amdDev);
        static BOOL ioHooked = NO;
        Class ioDev = objc_getClass("MTLIOAccelDevice");
        SEL initSel = NSSelectorFromString(@"initWithAcceleratorPort:");
        Method m = ioDev ? class_getInstanceMethod(ioDev, initSel) : NULL;
        if (!ioHooked && m && strncmp(method_getTypeEncoding(m), "@20@0:8I16", 10) == 0) {
            ioHooked = YES;
            IMP orig = class_getMethodImplementation(ioDev, initSel);
            hook(ioDev, initSel, ^id(id selfObj, uint32_t port) {
                id res = ((id(*)(id,SEL,uint32_t))orig)(selfObj, initSel, port);
                if (res) {
                    const char *cn = object_getClassName(res);
                    if (cn && (strncmp(cn, "GFX", 3) == 0 || strstr(cn, "AMD") != NULL))
                        deviceHooks(object_getClass(res));
                }
                return res;
            });
        }
    }
}
__attribute__((constructor)) static void install(void) { M161AMDMetalShimInstall(); }
