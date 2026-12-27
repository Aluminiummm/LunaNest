import Cocoa
import SwiftUI
import UniformTypeIdentifiers
import ServiceManagement

final class Library: NSObject,ObservableObject {
    private let defaults:UserDefaults
    private static let systemID="lunanest.system"
    private var removedIDs:Set<String> {
        get {Set(defaults.stringArray(forKey:"removedWallpapers") ?? [])}
        set {defaults.set(Array(newValue),forKey:"removedWallpapers")}
    }
    @Published private(set) var removed:[Entry]=[]
    @Published private(set) var usingSystem=false
    var currentID:String {usingSystem ? Self.systemID : active.id}
    var currentTitle:String {usingSystem ? "系统桌面" : active.title}
    var moonAvailable:Bool {entries.contains{$0.kind == .moon}}
    @Published var entries:[Entry]=[]
    @Published var active=Entry.moon
    @Published var controls=Controls(){didSet{
        if !changing && !usingSystem {player?.configure(controls);persist()}
    }}
    @Published var favorites=Set<String>(){didSet{defaults.set(Array(favorites),forKey:"stars")}}
    @Published var paused=false{didSet{updateState()}}
    @Published var interval=0{didSet{schedule()}}
    @Published var shuffle=false{didSet{defaults.set(shuffle,forKey:"shuffle")}}
    @Published var autoPause=true{didSet{defaults.set(autoPause,forKey:"efficiency");updateState()}}
    @Published var login=false
    var imported:[String]{get{defaults.stringArray(forKey:"paths") ?? []}set{defaults.set(newValue,forKey:"paths")}}
    private var saved:[String:Controls]=[:]
    private var changing=false,sleeping=false,locked=false
    private var timer:Timer?
    private(set) var desktop:Desktop?
    private(set) var player:Player?
    private var display:NSScreen?{NSScreen.screens.first}
    var changed:(()->Void)?
    var approved:Set<String> {
        get {Set(defaults.stringArray(forKey:"webAllowed") ?? [])}
        set {defaults.set(Array(newValue),forKey:"webAllowed")}
    }
    init(defaults:UserDefaults = .standard){
        self.defaults=defaults
        super.init()
        favorites=Set(defaults.stringArray(forKey:"stars") ?? [])
        if let data=defaults.data(forKey:"adjustments"),let values=try? JSONDecoder().decode([String:Controls].self,from:data){saved=values}
        refresh()
        login=SMAppService.mainApp.status == .enabled
        autoPause=defaults.object(forKey:"efficiency") as? Bool ?? true
        shuffle=defaults.bool(forKey:"shuffle")
        interval=defaults.integer(forKey:"interval")
    }
    func refresh(){
        let all=Entry.scan(imported),hidden=removedIDs
        entries=all.filter{!hidden.contains($0.id)}
        removed=all.filter{hidden.contains($0.id)}
    }
    func start()throws{
        guard let s=display else{throw Failure.issue("没有找到主显示器")}
        let win=Desktop(s);desktop=win
        let id=defaults.string(forKey:"selected")
        if id != Self.systemID,let last=entries.first(where:{$0.id==id && ($0.kind != .web || approved.contains($0.id))}) {
            do {try install(last)}
            catch {if last.kind == .moon {throw error};try fallback()}
        }else if id == Self.systemID {useSystemDesktop()}
        else {try fallback()}
        let nc=NotificationCenter.default
        nc.addObserver(self,selector:#selector(visibility),name:NSWindow.didChangeOcclusionStateNotification,object:win)
        nc.addObserver(self,selector:#selector(resize),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        let ws=NSWorkspace.shared.notificationCenter
        for n in [NSWorkspace.screensDidSleepNotification,NSWorkspace.screensDidWakeNotification,NSWorkspace.sessionDidResignActiveNotification,NSWorkspace.sessionDidBecomeActiveNotification,NSWorkspace.activeSpaceDidChangeNotification] {
            ws.addObserver(self,selector:#selector(state(_:)),name:n,object:nil)
        }
        for n in ["com.apple.screenIsLocked","com.apple.screenIsUnlocked"] {
            DistributedNotificationCenter.default().addObserver(self,selector:#selector(state(_:)),name:Notification.Name(n),object:nil)
        }
        schedule();visibility()
    }
    func showError(_ reason:String){
        NSApp.activate(ignoringOtherApps:true)
        let a=NSAlert();a.messageText="月栖";a.informativeText=reason;a.runModal()
    }
    func setLogin(_ on:Bool){
        do{
            if on {try SMAppService.mainApp.register()} else {try SMAppService.mainApp.unregister()}
            if SMAppService.mainApp.status == .requiresApproval {SMAppService.openSystemSettingsLoginItems()}
        }catch{showError(error.localizedDescription)}
        login=SMAppService.mainApp.status == .enabled
    }
    private func persist(){
        saved[active.id]=controls
        defaults.set(try? JSONEncoder().encode(saved),forKey:"adjustments")
    }
    @objc private func state(_ note:Notification){
        switch note.name {
        case NSWorkspace.screensDidSleepNotification,NSWorkspace.sessionDidResignActiveNotification:sleeping=true
        case NSWorkspace.screensDidWakeNotification,NSWorkspace.sessionDidBecomeActiveNotification:sleeping=false
        case Notification.Name("com.apple.screenIsLocked"):locked=true
        case Notification.Name("com.apple.screenIsUnlocked"):locked=false
        default:break
        }
        updateState()
    }
    @objc private func visibility(){
        NSObject.cancelPreviousPerformRequests(withTarget:self,selector:#selector(updateState),object:nil)
        perform(#selector(updateState),with:nil,afterDelay:0.25)
    }
    @objc private func updateState(){
        let hidden=autoPause && desktop?.occlusionState.contains(.visible)==false
        player?.play(!(paused || hidden || sleeping || locked))
        changed?()
    }
    @objc private func resize(){
        guard let d=desktop,let screen=display else{return}
        d.setFrame(screen.frame,display:true)
        player?.stage.frame=CGRect(origin:.zero,size:screen.frame.size);player?.configure(controls)
        visibility()
    }
    private func useSystemDesktop(){
        player?.play(false)
        desktop?.orderOut(nil)
        desktop?.contentView=nil
        player=nil
        usingSystem=true
        defaults.set(Self.systemID,forKey:"selected")
        changed?()
    }
    private func fallback()throws{
        if moonAvailable {try install(.moon)}
        else {useSystemDesktop()}
    }
    private func install(_ e:Entry)throws{
        guard let desktop else{throw Failure.issue("桌面尚未准备好。")}
        if let file=e.file,!FileManager.default.isReadableFile(atPath:file.path){throw Failure.issue("原文件已移动或不可用，请重新导入。")}
        let cfg=saved[e.id] ?? Controls()
        let fresh=try Player(e,CGRect(origin:.zero,size:desktop.frame.size),cfg)
        fresh.failure={[weak self] msg in
            guard let self,self.currentID==e.id else{return}
            do {try self.fallback()} catch {self.useSystemDesktop()}
            self.showError(msg)
        }
        player?.play(false)
        desktop.contentView=fresh.stage
        player=fresh
        changing=true;active=e;controls=cfg;usingSystem=false;changing=false
        defaults.set(e.id,forKey:"selected")
        if !desktop.isVisible {desktop.orderFrontRegardless()}
        paused=false;visibility()
        changed?()
    }
    func apply(_ e:Entry){
        guard !removedIDs.contains(e.id) else{return}
        if e.kind == .web && !approved.contains(e.id) {
            NSApp.activate(ignoringOtherApps:true)
            let a=NSAlert();a.messageText="播放网页壁纸「"+e.title+"」？"
            a.informativeText="网页将运行本地脚本，并可读取该壁纸目录内的文件。仅允许你信任的作品。月栖会限制外部网页请求。"
            a.addButton(withTitle:"允许并播放");a.addButton(withTitle:"取消")
            guard a.runModal() == .alertFirstButtonReturn else{return}
            approved.insert(e.id)
        }
        do{try install(e)}catch{showError(error.localizedDescription)}
    }
    func add(_ urls:[URL]){
        var paths=imported,skipped=0,hidden=removedIDs
        for u in urls {
            if let entry=Entry.read(u) {
                hidden.remove(entry.id)
                if !paths.contains(u.path){paths.append(u.path)}
            }else{skipped+=1}
        }
        removedIDs=hidden;imported=paths;refresh()
        if skipped>0{showError("有 \(skipped) 个项目无法导入。请选择 MP4、MOV、M4V、本地 HTML 或含有入口文件的项目目录。暂不支持 scene.pkg。")}
    }
    func picker(){
        let p=NSOpenPanel();p.allowsMultipleSelection=true;p.canChooseDirectories=true;p.canChooseFiles=true
        p.allowedContentTypes=[.movie,.html,.json,.folder];p.prompt="添加";p.message="导入视频、HTML 或壁纸文件夹，原文件保留在当前位置。"
        if p.runModal() == .OK {add(p.urls)}
    }
    func requestDeletion(_ entry:Entry){
        let alert=NSAlert()
        alert.messageText="从壁纸库删除「\(entry.title)」？"
        var details="仅从月栖的壁纸库、收藏和轮换中移除。保留原文件和调整参数，可在「已删除」中恢复。"
        if entry.id==currentID {
            details += entry.kind != .moon && moonAvailable
                ? "\n\n删除后将切换到「月球 · 星尘」。"
                : "\n\n删除后将显示 macOS 系统桌面。"
        }
        if let file=entry.file {details += "\n\n"+entry.origin+" · "+(file.path as NSString).abbreviatingWithTildeInPath}
        alert.informativeText=details
        alert.addButton(withTitle:"取消").keyEquivalent="\r"
        let confirm=alert.addButton(withTitle:"删除")
        confirm.hasDestructiveAction=true
        confirm.keyEquivalent=""
        guard alert.runModal() == .alertSecondButtonReturn else{return}
        do {try removeFromLibrary(entry)}catch{showError(error.localizedDescription)}
    }
    func removeFromLibrary(_ entry:Entry)throws{
        guard entries.contains(where:{$0.id==entry.id}) else{return}
        if currentID==entry.id {
            if entry.kind == .moon {useSystemDesktop()}
            else {try fallback()}
        }
        removedIDs.insert(entry.id)
        favorites.remove(entry.id)
        approved.remove(entry.id)
        refresh()
    }
    func restore(_ entry:Entry){
        removedIDs.remove(entry.id)
        refresh()
    }
    func star(_ e:Entry){if favorites.contains(e.id){favorites.remove(e.id)}else{favorites.insert(e.id)}}
    func next(){
        var list=entries.filter{$0.kind != .web || approved.contains($0.id)}
        if !favorites.isEmpty {list=list.filter{favorites.contains($0.id)}}
        guard !list.isEmpty else{return}
        let index=list.firstIndex{$0.id==currentID} ?? -1
        let choice=shuffle ? list.filter{$0.id != currentID}.randomElement() ?? list[0] : list[(index+1)%list.count]
        if choice.id != currentID{apply(choice)}
    }
    private func schedule(){
        timer?.invalidate();defaults.set(interval,forKey:"interval")
        if interval>0 {
            timer=Timer.scheduledTimer(withTimeInterval:Double(interval)*60,repeats:true){[weak self] _ in
                guard let self,self.player?.running==true else{return};self.next()
            }
            timer?.tolerance=2
        }
    }
}
