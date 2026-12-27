import Foundation
import AVFoundation
import MetalKit

func testField()throws {
    var cfg=Controls()
    let old=try JSONDecoder().decode(Controls.self,from:JSONEncoder().encode(cfg))
    precondition(old.dust==100 && old.twinkle==65 && old.grain==68)
    cfg.drift=0
    var field=DustField()
    field.advance(0,cfg,width:3840,height:2160)
    let initial=field.vertices.map{$0.position}
    var peaks=initial.map{$0.w},lows=peaks
    var biggest:Float=0,prev=peaks
    for _ in 0..<360{
        field.advance(1.0/30,cfg,width:3840,height:2160)
        for (i,v) in field.vertices.enumerated(){
            precondition(v.position.x==initial[i].x && v.position.y==initial[i].y && v.position.w.isFinite)
            peaks[i]=max(peaks[i],v.position.w);lows[i]=min(lows[i],v.position.w)
            biggest=max(biggest,abs(prev[i]-v.position.w));prev[i]=v.position.w
        }
    }
    print("Dust count, max single-frame change, highest intensity, motes with glints",initial.count,biggest,peaks.max()!,zip(peaks,lows).filter{$0-$1>0.3}.count)
    cfg.twinkle=0
    field.advance(0,cfg,width:3840,height:2160)
    let still=field.vertices.map{$0.position}
    field.advance(1,cfg,width:3840,height:2160)
    precondition(still==field.vertices.map{$0.position})
    cfg.grain=90
    field.advance(0,cfg,width:3840,height:2160)
    precondition(zip(still,field.vertices).contains{$0.z<$1.position.z})
    cfg.grain=old.grain
    cfg.azimuth+=90
    field.advance(0,cfg,width:3840,height:2160)
    precondition(still != field.vertices.map{$0.position})
    cfg.dust=0
    field.advance(0,cfg,width:3840,height:2160)
    let legacy=field.vertices.map{$0.position}
    cfg.twinkle=100
    field.advance(1,cfg,width:3840,height:2160)
    precondition(legacy==field.vertices.map{$0.position})
    cfg.density=0;field.advance(0,cfg,width:3840,height:2160)
    precondition(field.vertices.isEmpty)
    print("Light response, no flicker, original stars, zero density: OK")
}
func movie()throws{
    let sky=try Sky(Controls())
    let width=1920,height=1080,fps:Int32=30,frames=360
    let dst=URL(fileURLWithPath:CommandLine.arguments[1])
    let writer=try AVAssetWriter(outputURL:dst,fileType:.mp4)
    let params:[String:Any]=[AVVideoCodecKey:AVVideoCodecType.h264,AVVideoWidthKey:width,AVVideoHeightKey:height,AVVideoCompressionPropertiesKey:[AVVideoAverageBitRateKey:14500000,AVVideoMaxKeyFrameIntervalKey:60]]
    let input=AVAssetWriterInput(mediaType:.video,outputSettings:params)
    let attrs:[String:Any]=[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,kCVPixelBufferWidthKey as String:width,kCVPixelBufferHeightKey as String:height,kCVPixelBufferMetalCompatibilityKey as String:true,kCVPixelBufferIOSurfacePropertiesKey as String:[:] as [String:Any]]
    let adaptor=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:attrs)
    writer.add(input)
    guard writer.startWriting() else {throw writer.error!}
    writer.startSession(atSourceTime:.zero)
    var cache:CVMetalTextureCache?
    CVMetalTextureCacheCreate(nil,nil,sky.gpu,nil,&cache)
    for i in 0..<frames{
        try autoreleasepool{
            while !input.isReadyForMoreMediaData{if let e=writer.error {throw e};Thread.sleep(forTimeInterval:0.003)}
            var buffer:CVPixelBuffer?,surface:CVMetalTexture?
            CVPixelBufferPoolCreatePixelBuffer(nil,adaptor.pixelBufferPool!,&buffer)
            CVMetalTextureCacheCreateTextureFromImage(nil,cache!,buffer!,nil,.bgra8Unorm,width,height,0,&surface)
            let cb=sky.queue.makeCommandBuffer()!
            sky.encode(cb,CVMetalTextureGetTexture(surface!)!,1/Double(fps))
            cb.commit();cb.waitUntilCompleted()
            if let e=cb.error{throw e}
            if !adaptor.append(buffer!,withPresentationTime:CMTime(value:Int64(i),timescale:fps)){throw writer.error!}
            if i==60 {try sky.snapshot(width:3840).write(to:dst.deletingPathExtension().appendingPathExtension("jpg"))}
        }
    }
    input.markAsFinished()
    let wait=DispatchSemaphore(value:0)
    writer.finishWriting{wait.signal()};wait.wait()
    if let e=writer.error {throw e}
    let movie=AVURLAsset(url:dst)
    print("Seconds",movie.duration.seconds)
    let test=AVAssetImageGenerator(asset:movie)
    test.requestedTimeToleranceBefore = .zero;test.requestedTimeToleranceAfter = .zero
    for frame in [0,90,180,270,359]{
        let img=try test.copyCGImage(at:CMTime(value:Int64(frame),timescale:fps),actualTime:nil)
        try NSBitmapImageRep(cgImage:img).representation(using:.jpeg,properties:[.compressionFactor:0.98])!.write(to:URL(fileURLWithPath:"build/frame-\(frame).jpg"))
    }
}
do{try testField();if CommandLine.arguments.count>1 {try movie()}}catch{print(error);exit(1)}
