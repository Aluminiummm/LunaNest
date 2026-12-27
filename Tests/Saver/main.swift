import ScreenSaver
import MetalKit

let app=NSApplication.shared
app.setActivationPolicy(.prohibited)
let path=CommandLine.arguments[1]
guard let bundle=Bundle(url:URL(fileURLWithPath:path)),
      let principal=bundle.principalClass as? ScreenSaverView.Type else{print("No screen saver principal class");exit(1)}
for small in [true,false] {
    let rect=NSMakeRect(0,0,small ? 240:1920,small ? 135:1080)
    let window=NSWindow(contentRect:rect,styleMask:.borderless,backing:.buffered,defer:false)
    window.ignoresMouseEvents=true
    window.level=NSWindow.Level(rawValue:Int(CGWindowLevelForKey(.desktopWindow))-1)
    guard let saver=principal.init(frame:rect,isPreview:small) else{exit(2)}
    window.contentView=saver
    window.orderFrontRegardless()
    for run in 1...2 {
        saver.startAnimation()
        guard let view=saver.subviews.first as? MTKView,view.isPaused else{exit(3)}
        let start=Date()
        for _ in 0..<24 {
            RunLoop.main.run(until:Date().addingTimeInterval(saver.animationTimeInterval))
            saver.animateOneFrame()
        }
        let frames=saver.value(forKey:"renderedFrames") as? Int ?? 0
        print("preview=\(small) size=\(view.drawableSize) run=\(run) interval=\(saver.animationTimeInterval) elapsed=\(-start.timeIntervalSinceNow) frames=\(frames)")
        guard frames>15 else{exit(4)}
        saver.stopAnimation()
        guard saver.subviews.isEmpty && view.delegate==nil else{exit(5)}
    }
    window.orderOut(nil)
}
print("ScreenSaver plug-in load, preview, rendering, stop and restart OK")
