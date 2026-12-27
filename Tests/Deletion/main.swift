import AppKit
import SwiftUI

let app=NSApplication.shared
let suite="local.lunanest.tests."+UUID().uuidString
let settings=UserDefaults(suiteName:suite)!
let library=Library(defaults:settings)
let webURL=URL(fileURLWithPath:"Tests/web",isDirectory:true)
let web=Entry.read(webURL)!
let html=try Data(contentsOf:web.file!)
library.add([webURL])
library.star(web)
library.approved.insert(web.id)
try library.removeFromLibrary(web)
library.refresh()
precondition(!library.entries.contains(web) && library.removed.contains(web))
precondition(!library.favorites.contains(web.id) && !library.approved.contains(web.id))
let second=Library(defaults:settings)
precondition(!second.entries.contains(web) && second.removed.contains(web))
second.restore(web)
precondition(second.entries.contains(web) && !second.removed.contains(web))
try second.removeFromLibrary(web)
second.add([webURL])
precondition(second.entries.filter{$0.id==web.id}.count==1 && second.removed.isEmpty)
let current=try Data(contentsOf:web.file!)
precondition(html==current)
if let mirage=second.entries.first(where:{$0.origin=="Mirage"}) {
    try second.removeFromLibrary(mirage)
    let refreshed=Library(defaults:settings)
    precondition(!refreshed.entries.contains(mirage) && refreshed.removed.contains(mirage))
    refreshed.restore(mirage)
    precondition(refreshed.entries.contains(mirage))
    print("Mirage refresh and restore passed")
}
print("Local deletion, favorites, permissions, restart, restore and reimport passed")
let videoURL=URL(fileURLWithPath:"Wallpapers/Video/Orbit.mp4")
let video=Entry.read(videoURL)!
second.add([videoURL])
try second.start()
second.controls.light=74.25
second.apply(video)
precondition(second.player?.entry.id==video.id)
try second.removeFromLibrary(video)
precondition(second.player?.entry.kind == .moon && second.controls.light==74.25)
try second.removeFromLibrary(.moon)
precondition(second.usingSystem && second.player==nil && !second.moonAvailable && second.desktop?.isVisible==false)
let restarted=Library(defaults:settings)
try restarted.start()
precondition(restarted.usingSystem && restarted.player==nil && !restarted.moonAvailable)
restarted.restore(.moon)
precondition(restarted.usingSystem && restarted.moonAvailable)
restarted.apply(.moon)
precondition(restarted.player?.entry.kind == .moon && restarted.controls.light==74.25 && restarted.desktop?.isVisible==true)
print("Active movie fallback, system desktop, restore and settings passed")
if CommandLine.arguments.contains("--interactive"){
    restarted.restore(video)
    restarted.star(.moon)
    let w=NSWindow(contentRect:NSMakeRect(0,0,1030,755),styleMask:[.titled,.closable,.resizable],backing:.buffered,defer:false)
    w.contentView=NSHostingView(rootView:LibraryView(model:restarted))
    w.title="月栖删除测试"
    w.isReleasedWhenClosed=false
    let token=NotificationCenter.default.addObserver(forName:NSWindow.willCloseNotification,object:w,queue:.main){_ in
        settings.removePersistentDomain(forName:suite)
        NSApp.terminate(nil)
    }
    w.center()
    w.makeKeyAndOrderFront(nil)
    app.activate(ignoringOtherApps:true)
    app.run()
}
settings.removePersistentDomain(forName:suite)
