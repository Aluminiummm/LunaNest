import Cocoa
import MetalKit

struct Controls: Codable, Equatable {
    var light = 78.0, speed = 20.0, density = 58.0, drift = 12.0, shine = 48.0, glow = 65.0
    var radius = 59.0, x = 83.9, y = 53.5, azimuth = 123.7, phase = 54.0
    var fps = 30
    var zoom = 100.0, dx = 0.0, dy = 0.0, rate = 100.0, volume = 0.0
    var fit = false
    // Optional storage keeps existing per-wallpaper settings decodable.
    private var dustValue:Double?, twinkleValue:Double?, grainValue:Double?
    var grain:Double {get{grainValue ?? 68} set{grainValue=newValue}}
    var dust:Double {get{dustValue ?? 100} set{dustValue=newValue}}
    var twinkle:Double {get{twinkleValue ?? 65} set{twinkleValue=newValue}}
}
enum Failure: LocalizedError {
    case issue(String)
    var errorDescription: String? { switch self {case .issue(let message): return message} }
}
final class Sky: NSObject, MTKViewDelegate {
    let gpu: MTLDevice, queue: MTLCommandQueue
    let surface, dots: MTLRenderPipelineState
    let albedo, terrain: MTLTexture
    var settings: Controls
    private var turn=0.0, previous=0.0
    private(set) var frameCount=0
    private var field=DustField()
    private var active=true
    private var outstanding=DispatchSemaphore(value:2)
    init(_ cfg:Controls, resources:Bundle = .main) throws {
        guard let device=MTLCreateSystemDefaultDevice(),let commands=device.makeCommandQueue(),
              let folder=resources.resourceURL else {throw Failure.issue("当前设备没有可用的 Metal 渲染器")}
        gpu=device;queue=commands;settings=cfg
        let src=try String(contentsOf:folder.appendingPathComponent("Sky.metal"),encoding:.utf8)
        let library=try device.makeLibrary(source:src,options:nil)
        func pipeline(_ vert:String,_ frag:String) throws -> MTLRenderPipelineState {
            let p=MTLRenderPipelineDescriptor()
            p.vertexFunction=library.makeFunction(name:vert);p.fragmentFunction=library.makeFunction(name:frag)
            let color=p.colorAttachments[0]!
            color.pixelFormat = .bgra8Unorm
            if frag=="star" {color.isBlendingEnabled=true;color.sourceRGBBlendFactor = .one;color.destinationRGBBlendFactor = .one}
            return try device.makeRenderPipelineState(descriptor:p)
        }
        surface=try pipeline("screenQuad","moon");dots=try pipeline("points","star")
        func map(_ file:String,_ w:Int,_ h:Int,_ stride:Int) throws -> MTLTexture {
            let bytes=try Data(contentsOf:folder.appendingPathComponent(file),options:.alwaysMapped)
            let d=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:stride==1 ? .r8Unorm : .rgba8Unorm,width:w,height:h,mipmapped:true)
            d.storageMode = .shared;d.usage = .shaderRead
            guard bytes.count==w*h*stride,let t=device.makeTexture(descriptor:d) else {throw Failure.issue("月面数据损坏")}
            bytes.withUnsafeBytes{t.replace(region:MTLRegionMake2D(0,0,w,h),mipmapLevel:0,withBytes:$0.baseAddress!,bytesPerRow:w*stride)}
            return t
        }
        albedo=try map("moon.bin",8192,4096,1);terrain=try map("terrain.bin",5760,2880,4)
        guard let cb=commands.makeCommandBuffer(),let b=cb.makeBlitCommandEncoder() else {throw Failure.issue("无法初始化月面纹理")}
        b.generateMipmaps(for:albedo);b.generateMipmaps(for:terrain);b.endEncoding();cb.commit()
        super.init()
    }
    func setRunning(_ enabled: Bool) { active=enabled; previous=0 }
    func mtkView(_ view:MTKView,drawableSizeWillChange size:CGSize){}
    func draw(in view:MTKView) {
        guard active, outstanding.wait(timeout:.now()) == .success else{return}
        guard let cb=queue.makeCommandBuffer(),let target=view.currentDrawable else {outstanding.signal();return}
        let now=CACurrentMediaTime()
        let limit=max(0.15,1.5/Double(max(1,settings.fps)))
        let dt=previous==0 ? 0:min(limit,now-previous)
        previous=now
        encode(cb,target.texture,dt)
        frameCount+=1
        cb.addCompletedHandler{[outstanding] _ in outstanding.signal()}
        cb.present(target);cb.commit()
    }
    func encode(_ cb:MTLCommandBuffer,_ target:MTLTexture,_ dt:Double){
        let pass=MTLRenderPassDescriptor()
        let color=pass.colorAttachments[0]!
        color.texture=target;color.loadAction = .clear;color.storeAction = .store
        color.clearColor=MTLClearColorMake(0,0,0,1)
        guard let enc=cb.makeRenderCommandEncoder(descriptor:pass) else{return}
        let w=Double(target.width),h=Double(target.height),cfg=settings
        let x=w*cfg.x/100,y=h*cfg.y/100,r=h*cfg.radius/100
        turn=(turn+dt*cfg.speed/24000).truncatingRemainder(dividingBy:1)
        var args=(SIMD4<Float>(Float(x),Float(y),Float(r),Float(turn)),SIMD4<Float>(Float(cfg.light/100),Float(cfg.azimuth * .pi/180),Float(cfg.phase/100),Float(h)))
        let left=max(0,Int(x-r*1.01)),top=max(0,Int(y-r*1.01))
        enc.setScissorRect(MTLScissorRect(x:left,y:top,width:min(Int(w),Int(x+r*1.01)+1)-left,height:min(Int(h),Int(y+r*1.01)+1)-top))
        enc.setRenderPipelineState(surface)
        enc.setFragmentTexture(albedo,index:0);enc.setFragmentTexture(terrain,index:1)
        enc.setFragmentBytes(&args,length:32,index:0)
        enc.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
        field.advance(dt,cfg,width:w,height:h)
        if !field.vertices.isEmpty {
            enc.setScissorRect(MTLScissorRect(x:0,y:0,width:Int(w),height:Int(h)))
            enc.setRenderPipelineState(dots)
            var halo=Float(cfg.glow/100)
            enc.setFragmentBytes(&halo,length:4,index:0)
            field.vertices.withUnsafeBytes{ bytes in
                for offset in stride(from:0,to:bytes.count,by:3840){
                    let len=min(3840,bytes.count-offset)
                    enc.setVertexBytes(bytes.baseAddress!.advanced(by:offset),length:len,index:0)
                    enc.drawPrimitives(type:.point,vertexStart:0,vertexCount:len/MemoryLayout<DustVertex>.stride)
                }
            }
        }
        enc.endEncoding()
    }
    func snapshot(width:Int=1920) throws -> Data {
        let h=width*9/16
        let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.bgra8Unorm,width:width,height:h,mipmapped:false)
        desc.storageMode = .shared;desc.usage = [.renderTarget,.shaderRead]
        guard let t=gpu.makeTexture(descriptor:desc),let cb=queue.makeCommandBuffer() else {throw Failure.issue("无法渲染预览")}
        encode(cb,t,0);cb.commit();cb.waitUntilCompleted()
        if let e=cb.error {throw e}
        var data=Data(count:width*h*4)
        data.withUnsafeMutableBytes {t.getBytes($0.baseAddress!,bytesPerRow:width*4,from:MTLRegionMake2D(0,0,width,h),mipmapLevel:0)}
        let space=CGColorSpace(name:CGColorSpace.sRGB)!
        let flags=CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        guard let image=CGImage(width:width,height:h,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:width*4,space:space,bitmapInfo:CGBitmapInfo(rawValue:flags),provider:CGDataProvider(data:data as CFData)!,decode:nil,shouldInterpolate:true,intent:.defaultIntent),
              let jpg=NSBitmapImageRep(cgImage:image).representation(using:.jpeg,properties:[.compressionFactor:0.96]) else {throw Failure.issue("无法生成预览")}
        return jpg
    }
}
