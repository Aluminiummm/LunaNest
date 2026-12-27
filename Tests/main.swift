import Cocoa
import WebKit
import AVFoundation
let app=NSApplication.shared
app.setActivationPolicy(.prohibited)
let bounds=NSMakeRect(0,0,64,36)
let test=NSWindow(contentRect:bounds,styleMask:.borderless,backing:.buffered,defer:false)
test.ignoresMouseEvents=true
func after(_ delay:Double,_ body:@escaping ()->Void){DispatchQueue.main.asyncAfter(deadline:.now()+delay,execute:body)}
let items=Entry.scan([])
print("library",items.map{$0.kind.rawValue+" "+$0.title})
guard let video=Entry.read(URL(fileURLWithPath:"Wallpapers/Video/Orbit.mp4")) ?? items.first(where:{$0.kind == .video}),let web=Entry.read(URL(fileURLWithPath:"Tests/web")) else{exit(2)}
var renderer:Player?
weak var old:Player?
func change(_ e:Entry){
    old=renderer
    renderer=try! Player(e,bounds,Controls())
    test.contentView=renderer!.stage
    print("released previous player:",old == nil)
    renderer?.failure={message in print("Error",message);exit(3)}
}
change(video);test.orderFrontRegardless()
after(2.0){
    let sec=renderer!.player!.currentTime().seconds
    print("movie advanced",sec)
    guard sec>0 else{exit(4)}
    renderer?.play(false)
    guard renderer?.player?.rate==0 else{exit(5)}
    change(web)
    after(3.0){
        let title=renderer?.web?.view.title ?? "no title"
        print("web",title)
        guard title.contains("ready") else{exit(6)}
        change(.moon)
        after(2.0){
            let frames=renderer?.sky?.frameCount ?? 0
            print("Metal frames",frames)
            guard frames>15 else{exit(7)}
            renderer?.play(false)
            after(0.6){
                guard renderer?.sky?.frameCount==frames else{exit(8)}
                print("paused")
                exit(0)
            }
        }
    }
}
after(18){exit(9)}
app.run()
