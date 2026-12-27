import Cocoa
import SwiftUI

final class App: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    let library=Library()
    var status:NSStatusItem!
    var window:NSWindow?
    func applicationDidFinishLaunching(_ n:Notification){
        NSApp.setActivationPolicy(.accessory)
        do{try library.start()}catch{library.showError(error.localizedDescription);NSApp.terminate(nil);return}
        status=NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        status.button?.image=NSImage(systemSymbolName:"moon.stars.fill",accessibilityDescription:"月栖")
        library.changed={[weak self] in self?.sync()}
        let menu=NSMenu();menu.delegate=self;status.menu=menu
        sync()
        let bar=NSMenu()
        func addMenu(_ title:String)->NSMenu{
            let m=NSMenu(title:title),item=NSMenuItem();bar.addItem(item);item.submenu=m;return m
        }
        let app=addMenu("月栖")
        app.addItem(withTitle:"打开壁纸库",action:#selector(show),keyEquivalent:",").target=self
        app.addItem(withTitle:"退出月栖",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        let edit=addMenu("编辑")
        for (title,sel,key) in [("撤销","undo:","z"),("剪切","cut:","x"),("拷贝","copy:","c"),("粘贴","paste:","v"),("全选","selectAll:","a")]{
            edit.addItem(withTitle:title,action:NSSelectorFromString(sel),keyEquivalent:key)
        }
        let win=addMenu("窗口");win.addItem(withTitle:"关闭",action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        NSApp.mainMenu=bar
        if CommandLine.arguments.contains("--library"){show()}
        if CommandLine.arguments.contains("--verify"){
            DispatchQueue.main.asyncAfter(deadline:.now()+6){[weak self] in
                guard let self,let p=self.library.player else{return}
                let path=FileManager.default.urls(for:.cachesDirectory,in:.userDomainMask)[0].appendingPathComponent("local.lunanest.wallpaper")
                try? FileManager.default.createDirectory(at:path,withIntermediateDirectories:true)
                let msg="\(p.entry.title) / running=\(p.running) / size=\(p.metal?.drawableSize ?? .zero) / frames=\(p.sky?.frameCount ?? 0) / login=\(self.library.login) / count=\(self.library.entries.count)"
                try? msg.write(to:path.appendingPathComponent("startup.txt"),atomically:true,encoding:.utf8)
            }
        }
    }
    func sync(){status?.button?.toolTip="月栖 · "+library.currentTitle+(!library.usingSystem && library.paused ? "（已暂停）":"")}
    func menuNeedsUpdate(_ menu:NSMenu){
        menu.removeAllItems()
        func action(_ title:String,_ sel:Selector,_ symbol:String){
            let item=menu.addItem(withTitle:title,action:sel,keyEquivalent:"");item.target=self
            item.image=NSImage(systemSymbolName:symbol,accessibilityDescription:nil)
        }
        let caption=menu.addItem(withTitle:library.currentTitle,action:nil,keyEquivalent:"")
        caption.isEnabled=false
        action("打开壁纸库",#selector(show),"rectangle.grid.2x2")
        action("导入壁纸…",#selector(pick),"tray.and.arrow.down")
        menu.addItem(.separator())
        if !library.usingSystem {action(library.paused ? "继续播放":"暂停播放",#selector(toggle),library.paused ? "play":"pause")}
        action("下一张",#selector(advance),"forward.end")
        if library.moonAvailable && library.currentID != Entry.moon.id{action("返回月球",#selector(home),"moon.stars")}
        menu.addItem(.separator())
        action("关于月栖",#selector(about),"info.circle")
        action("退出月栖",#selector(quit),"power")
    }
    @objc func show(){
        if window==nil{
            library.refresh()
            let w=NSWindow(contentRect:NSMakeRect(0,0,1030,755),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
            w.title="月栖";w.appearance=NSAppearance(named:.darkAqua);w.isReleasedWhenClosed=false
            w.backgroundColor=NSColor(white:0.09,alpha:1);w.titlebarSeparatorStyle = .none
            w.contentView=NSHostingView(rootView:LibraryView(model:library))
            w.setContentSize(NSSize(width:1030,height:755));w.contentMinSize=NSSize(width:940,height:640)
            w.center();w.setFrameAutosaveName("LunaNestLibrary")
            w.delegate=self;window=w
        }
        NSApp.activate(ignoringOtherApps:true);window?.makeKeyAndOrderFront(nil)
    }
    @objc func pick(){show();library.picker()}
    @objc func toggle(){library.paused.toggle()}
    @objc func advance(){library.next()}
    @objc func home(){library.apply(.moon)}
    @objc func quit(){NSApp.terminate(nil)}
    @objc func about(){
        NSApp.activate(ignoringOtherApps:true)
        let a=NSAlert();a.messageText="月栖   1.4";a.informativeText="为 Mac 制作的本地动态壁纸播放器。\n\n月球地形与颜色数据\nNASA’s Scientific Visualization Studio · Ernie Wright\nLRO / LROC / LOLA · CGI Moon Kit\nhttps://svs.gsfc.nasa.gov/4720/";a.runModal()
    }
    func windowWillClose(_ n:Notification){window=nil}
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool{show();return true}
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{false}
}
let application=NSApplication.shared
let delegate=App()
application.delegate=delegate
application.run()
