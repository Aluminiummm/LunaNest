#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>
#import <Metal/Metal.h>
#import <ImageIO/ImageIO.h>
#import <CoreImage/CoreImage.h>
#define check(b) if(!(b)){ NSLog(@"Failed at %d: %@",__LINE__,error);exit(1); }
static NSError *error;
static id<MTLTexture> map(id<MTLDevice> gpu, NSString *path, BOOL elev){
    NSURL *url=[NSURL fileURLWithPath:path];
    CGImageSourceRef source=CGImageSourceCreateWithURL((__bridge CFURLRef)url,NULL);
    check(source);
    CGImageRef img=CGImageSourceCreateImageAtIndex(source,0,NULL);
    check(img);
    size_t w=CGImageGetWidth(img),h=CGImageGetHeight(img);
    NSLog(@"%@ %zu x %zu, %zu bpc",path,w,h,CGImageGetBitsPerComponent(img));
    MTLTextureDescriptor *desc=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:elev?MTLPixelFormatR16Unorm:MTLPixelFormatRGBA8Unorm width:w height:h mipmapped:YES];
    desc.storageMode=MTLStorageModeShared;
    id<MTLTexture> tex=[gpu newTextureWithDescriptor:desc];
    if(elev){
        check(CGImageGetBitsPerPixel(img)==16);
        CFDataRef bytes=CGDataProviderCopyData(CGImageGetDataProvider(img));
        NSLog(@"terrain endian info: %u, first sampled height: %d",CGImageGetBitmapInfo(img),((uint16_t*)CFDataGetBytePtr(bytes))[w*h/2+w/2]);
        [tex replaceRegion:MTLRegionMake2D(0,0,w,h) mipmapLevel:0 withBytes:CFDataGetBytePtr(bytes) bytesPerRow:CGImageGetBytesPerRow(img)];
        CFRelease(bytes);
    }else{
        CGColorSpaceRef rgb=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        CGContextRef c=CGBitmapContextCreate(NULL,w,h,8,w*4,rgb,kCGImageAlphaNoneSkipLast|kCGBitmapByteOrder32Big);
        CGContextDrawImage(c,CGRectMake(0,0,w,h),img);
        [tex replaceRegion:MTLRegionMake2D(0,0,w,h) mipmapLevel:0 withBytes:CGBitmapContextGetData(c) bytesPerRow:w*4];
        CGContextRelease(c);CGColorSpaceRelease(rgb);
    }
    CGImageRelease(img);CFRelease(source);return tex;
}
int main(int argc,char **argv){@autoreleasepool{
    NSError *error=nil;
    BOOL movie=argc>1 && strcmp(argv[1],"movie")==0;
    const int w=3840,h=2160,fps=24,seconds=240,frames=movie?fps*seconds:1;
    id<MTLDevice> gpu=MTLCreateSystemDefaultDevice();check(gpu);
    id<MTLCommandQueue> q=[gpu newCommandQueue];
    NSString *shader=[NSString stringWithContentsOfFile:@"Tools/moon.metal" encoding:NSUTF8StringEncoding error:&error];
    id<MTLLibrary> lib=[gpu newLibraryWithSource:shader options:nil error:&error];check(lib);
    id<MTLComputePipelineState> pipeline=[gpu newComputePipelineStateWithFunction:[lib newFunctionWithName:@"moon"] error:&error];check(pipeline);
    id<MTLTexture> color=map(gpu,@"Originals/lroc_color_poles_8k.tif",NO),terrain=map(gpu,@"Originals/ldem_16_uint.tif",YES);
    id<MTLCommandBuffer> init=[q commandBuffer];
    id<MTLBlitCommandEncoder> blit=[init blitCommandEncoder];
    [blit generateMipmapsForTexture:color];[blit generateMipmapsForTexture:terrain];[blit endEncoding];[init commit];
    CVMetalTextureCacheRef cache;
    CVMetalTextureCacheCreate(NULL,NULL,gpu,NULL,&cache);
    NSDictionary *attrs=@{(id)kCVPixelBufferWidthKey:@(w),(id)kCVPixelBufferHeightKey:@(h),(id)kCVPixelBufferPixelFormatTypeKey:@(kCVPixelFormatType_32BGRA),(id)kCVPixelBufferMetalCompatibilityKey:@YES,(id)kCVPixelBufferIOSurfacePropertiesKey:@{}};
    AVAssetWriter *writer=nil; AVAssetWriterInput *input=nil;AVAssetWriterInputPixelBufferAdaptor *adaptor=nil;
    if(movie){
        writer=[[AVAssetWriter alloc] initWithURL:[NSURL fileURLWithPath:@"Wallpapers/Video/Orbit.mp4"] fileType:AVFileTypeMPEG4 error:&error];check(writer);
        NSDictionary *settings=@{AVVideoCodecKey:AVVideoCodecTypeHEVC,AVVideoWidthKey:@(w),AVVideoHeightKey:@(h),AVVideoColorPropertiesKey:@{AVVideoColorPrimariesKey:AVVideoColorPrimaries_ITU_R_709_2,AVVideoTransferFunctionKey:AVVideoTransferFunction_ITU_R_709_2,AVVideoYCbCrMatrixKey:AVVideoYCbCrMatrix_ITU_R_709_2},AVVideoCompressionPropertiesKey:@{AVVideoAverageBitRateKey:@(22000000),AVVideoExpectedSourceFrameRateKey:@(fps),AVVideoMaxKeyFrameIntervalKey:@(fps*5),AVVideoAllowFrameReorderingKey:@YES}};
        input=[AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo outputSettings:settings];
        adaptor=[AVAssetWriterInputPixelBufferAdaptor assetWriterInputPixelBufferAdaptorWithAssetWriterInput:input sourcePixelBufferAttributes:attrs];
        [writer addInput:input];check([writer startWriting]);[writer startSessionAtSourceTime:kCMTimeZero];
    }
    for(int i=0;i<frames;i++)@autoreleasepool{
        CVPixelBufferRef buf=nil;
        if(movie){
            while(!input.readyForMoreMediaData){if(writer.error){NSLog(@"%@",writer.error);exit(2);}[NSThread sleepForTimeInterval:0.002];}
            check(CVPixelBufferPoolCreatePixelBuffer(NULL,adaptor.pixelBufferPool,&buf)==0);
        }else{check(CVPixelBufferCreate(NULL,w,h,kCVPixelFormatType_32BGRA,(__bridge CFDictionaryRef)attrs,&buf)==0);}
        CVMetalTextureRef dst=NULL;
        check(CVMetalTextureCacheCreateTextureFromImage(NULL,cache,buf,NULL,MTLPixelFormatBGRA8Unorm,w,h,0,&dst)==0);
        id<MTLCommandBuffer> cb=[q commandBuffer];id<MTLComputeCommandEncoder> enc=[cb computeCommandEncoder];
        [enc setComputePipelineState:pipeline];[enc setTexture:color atIndex:0];[enc setTexture:terrain atIndex:1];[enc setTexture:CVMetalTextureGetTexture(dst) atIndex:2];
        float time=movie?(float)i/frames:(argc>1?atof(argv[1]):0);
        [enc setBytes:&time length:4 atIndex:0];[enc dispatchThreads:MTLSizeMake(w,h,1) threadsPerThreadgroup:MTLSizeMake(16,16,1)];[enc endEncoding];[cb commit];[cb waitUntilCompleted];check(cb.status==MTLCommandBufferStatusCompleted);
        if(movie){
            if(![adaptor appendPixelBuffer:buf withPresentationTime:CMTimeMake(i,fps)]){NSLog(@"%@",writer.error);return 2;}
            if(i%240==0) NSLog(@"%d / %d",i,frames);
        }else{
            CIContext *ci=[CIContext contextWithMTLDevice:gpu];
            CGColorSpaceRef cs=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
            CIImage *img=[CIImage imageWithCVPixelBuffer:buf options:@{kCIImageColorSpace:(__bridge id)cs}];
            [ci writePNGRepresentationOfImage:img toURL:[NSURL fileURLWithPath:@"build/test.png"] format:kCIFormatRGBA8 colorSpace:cs options:@{} error:&error];check(!error);CGColorSpaceRelease(cs);
        }
        CFRelease(dst);CVPixelBufferRelease(buf);
    }
    if(movie){
        [writer endSessionAtSourceTime:CMTimeMake(frames,fps)];[input markAsFinished];dispatch_semaphore_t sem=dispatch_semaphore_create(0);
        [writer finishWritingWithCompletionHandler:^{dispatch_semaphore_signal(sem);}];dispatch_semaphore_wait(sem,DISPATCH_TIME_FOREVER);NSLog(@"status %ld %@",writer.status,writer.error);check(writer.status==AVAssetWriterStatusCompleted);
    }
    CFRelease(cache);
}return 0;}
