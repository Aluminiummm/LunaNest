import ScreenSaver
import MetalKit

@objc(LunaNestMoonSaverView)
final class MoonSaver: ScreenSaverView {
    private let resources=Bundle(for:MoonSaver.self)
    private var surface:MTKView?
    private var renderer:Sky?
    private var poster:NSImage?
    private var active=false
    private var settings=Controls()
    @objc var renderedFrames:Int {renderer?.frameCount ?? 0}

    override init?(frame:NSRect,isPreview:Bool) {
        super.init(frame:frame,isPreview:isPreview)
        if let url=resources.url(forResource:"Moon",withExtension:"json"),
           let data=try? Data(contentsOf:url),
           let cfg=try? JSONDecoder().decode(Controls.self,from:data) {
            settings=cfg
        }
        animationTimeInterval=1/Double(min(isPreview ? 15:120,max(1,settings.fps)))
    }
    required init?(coder:NSCoder) {return nil}
    override var isOpaque:Bool {true}
    override func draw(_ rect:NSRect) {
        NSColor.black.setFill()
        rect.fill()
        if surface == nil {
            if poster == nil,let url=resources.url(forResource:"Luna",withExtension:"jpg"){poster=NSImage(contentsOf:url)}
            poster?.draw(in:bounds)
        }
    }
    override func startAnimation() {
        guard !active else{return}
        active=true
        super.startAnimation()
        do {
            let sky=try Sky(settings,resources:resources)
            let view=MTKView(frame:bounds,device:sky.gpu)
            // The host owns the only animation clock.
            view.isPaused=true
            view.enableSetNeedsDisplay=false
            view.autoresizingMask=[.width,.height]
            view.colorPixelFormat = .bgra8Unorm
            view.colorspace=CGColorSpace(name:CGColorSpace.sRGB)
            (view.layer as? CAMetalLayer)?.maximumDrawableCount=2
            view.delegate=sky
            renderer=sky
            surface=view
            addSubview(view)
            animateOneFrame()
        }catch{
            NSLog("LunaNestSaver: %@",error.localizedDescription)
            needsDisplay=true
        }
    }
    override func animateOneFrame() {
        guard active,let surface,surface.drawableSize.width>=1,surface.drawableSize.height>=1 else{return}
        surface.draw()
    }
    override func stopAnimation() {
        guard active else{return}
        active=false
        super.stopAnimation()
        renderer?.setRunning(false)
        surface?.delegate=nil
        surface?.removeFromSuperview()
        surface?.releaseDrawables()
        surface=nil
        renderer=nil
        poster=nil
    }
}
