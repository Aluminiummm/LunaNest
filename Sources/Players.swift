import Cocoa
import MetalKit
import AVFoundation
import WebKit

enum Kind:String,Codable,CaseIterable {
    case moon="原生",video="视频",web="网页"
    var glyph:String {switch self {case .moon:return "moon.stars.fill";case .video:return "play.rectangle.fill";case .web:return "globe"}}
}
struct Entry:Identifiable,Equatable {
    var title:String,kind:Kind,file:URL?,cover:URL?,origin:String
    var id:String { file?.path ?? "lunanest.moon" }
    static let moon=Entry(title:"月球 · 星尘",kind:.moon,file:nil,cover:Bundle.main.url(forResource:"Luna",withExtension:"jpg"),origin:"月栖内置")
    static func read(_ url:URL,origin:String="本地") -> Entry? {
        let fm=FileManager.default
        let u=url.standardizedFileURL.resolvingSymlinksInPath()
        var folder:ObjCBool=false
        guard fm.fileExists(atPath:u.path,isDirectory:&folder) else{return nil}
        let dir=folder.boolValue ? u:u.deletingLastPathComponent()
        let manifest=dir.appendingPathComponent("project.json")
        var name=u.deletingPathExtension().lastPathComponent,file=u,preview:URL?
        if folder.boolValue || u.lastPathComponent=="project.json" {
            if let d=try? Data(contentsOf:manifest),let j=(try? JSONSerialization.jsonObject(with:d)) as? [String:Any] {
                guard ["web","video"].contains((j["type"] as? String ?? "").lowercased()),let path=j["file"] as? String else{return nil}
                name=j["title"] as? String ?? dir.lastPathComponent
                file=dir.appendingPathComponent(path).standardizedFileURL.resolvingSymlinksInPath()
                guard file.path.hasPrefix(dir.path+"/") else{return nil}
                if let cover=j["preview"] as? String {
                    let candidate=dir.appendingPathComponent(cover).standardizedFileURL.resolvingSymlinksInPath()
                    if candidate.path.hasPrefix(dir.path+"/"){preview=candidate}
                }
            } else {file=dir.appendingPathComponent("index.html")}
        }
        guard fm.isReadableFile(atPath:file.path) else{return nil}
        let ext=file.pathExtension.lowercased()
        let kind:Kind
        if ["mov","mp4","m4v"].contains(ext){kind = .video}
        else if ["html","htm"].contains(ext){kind = .web;if name=="index"{name=dir.lastPathComponent}}
        else{return nil}
        return Entry(title:name,kind:kind,file:file,cover:preview,origin:origin)
    }
    static func scan(_ imported:[String])->[Entry] {
        var list=[Entry.moon],seen=Set<String>()
        func add(_ entry:Entry?) { if let e=entry,seen.insert(e.id).inserted{list.append(e)} }
        for path in imported {add(read(URL(fileURLWithPath:path)))}
        let fm=FileManager.default,lib=fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Mirage")
        for path in ["Wallpapers","Workshop/content/431960"] {
            let dir=lib.appendingPathComponent(path)
            for u in ((try? fm.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil,options:.skipsHiddenFiles)) ?? []).sorted(by:{$0.path<$1.path}) {
                if u.lastPathComponent=="LunarStardust" {continue}
                add(read(u,origin:"Mirage"))
            }
        }
        return list
    }
}
final class Desktop:NSWindow {
    override var canBecomeKey:Bool{false}
    override var canBecomeMain:Bool{false}
    init(_ screen:NSScreen) {
        super.init(contentRect:screen.frame,styleMask:.borderless,backing:.buffered,defer:false)
        level=NSWindow.Level(rawValue:Int(CGWindowLevelForKey(.desktopWindow))+1)
        collectionBehavior=[.canJoinAllSpaces,.stationary,.ignoresCycle,.fullScreenNone]
        isReleasedWhenClosed=false;hasShadow=false;ignoresMouseEvents=true;isOpaque=true
        backgroundColor = .black;hidesOnDeactivate=false;animationBehavior = .none
        setFrame(screen.frame,display:false)
    }
}
final class LocalWeb: NSObject,WKNavigationDelegate,WKUIDelegate {
    let view:WKWebView
    let root:URL
    var onFailure:((String)->Void)?
    var running=true
    var values=Controls()
    init(_ file:URL,_ rect:CGRect){
        root=file.deletingLastPathComponent()
        let cfg=WKWebViewConfiguration()
        cfg.websiteDataStore = .nonPersistent()
        cfg.mediaTypesRequiringUserActionForPlayback=[]
        let bootstrap="""
        window.wallpaperRegisterAudioListener=()=>{};
        window.wallpaperRegisterMediaPropertiesListener=()=>{};
        (()=>{let frozen=false, speed=1, vol=0;
        const update=()=>{for(const e of document.querySelectorAll('video,audio')){
          e.muted=vol===0; e.volume=vol; e.playbackRate=speed;
          if(frozen){if(!e.paused){e.dataset.lunaPlaying='yes';e.pause()}}
          else if(e.dataset.lunaPlaying){delete e.dataset.lunaPlaying;e.play().catch(()=>{})}
        }};
        window.lunaSet=(f,s,v)=>{frozen=f;speed=s;vol=v;update();
          document.getAnimations().forEach(a=>{a.playbackRate=f?0:s});
          window.wallpaperPropertyListener?.setPaused?.(f)};
        document.addEventListener('play',update,true);
        document.addEventListener('loadedmetadata',update,true);
        })();
        """
        cfg.userContentController.addUserScript(WKUserScript(source:bootstrap,injectionTime:.atDocumentStart,forMainFrameOnly:true))
        view=WKWebView(frame:rect,configuration:cfg)
        super.init()
        view.navigationDelegate=self;view.uiDelegate=self
        let rules=#"[{"trigger":{"url-filter":".*"},"action":{"type":"block"}},{"trigger":{"url-filter":"^file:"},"action":{"type":"ignore-previous-rules"}},{"trigger":{"url-filter":"^data:"},"action":{"type":"ignore-previous-rules"}},{"trigger":{"url-filter":"^blob:"},"action":{"type":"ignore-previous-rules"}},{"trigger":{"url-filter":"^about:"},"action":{"type":"ignore-previous-rules"}}]"#
        WKContentRuleListStore.default().compileContentRuleList(forIdentifier:"LunaNest-local-v1",encodedContentRuleList:rules){[weak self] rule,err in
            guard let self else{return}
            guard let rule else {self.onFailure?(err?.localizedDescription ?? "无法启用离线模式");return}
            self.view.configuration.userContentController.add(rule)
            self.view.loadFileURL(file,allowingReadAccessTo:self.root)
        }
    }
    func webView(_ webView:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping (WKNavigationActionPolicy)->Void){
        guard let url=action.request.url else{decisionHandler(.cancel);return}
        let ok=url.isFileURL && url.resolvingSymlinksInPath().path.hasPrefix(root.path+"/")
        decisionHandler(ok ? .allow:.cancel)
    }
    func webView(_ webView:WKWebView,requestMediaCapturePermissionFor origin:WKSecurityOrigin,initiatedByFrame frame:WKFrameInfo,type:WKMediaCaptureType,decisionHandler:@escaping (WKPermissionDecision)->Void){decisionHandler(.deny)}
    func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){
        if let d=try? Data(contentsOf:root.appendingPathComponent("project.json")),
           let j=(try? JSONSerialization.jsonObject(with:d)) as? [String:Any],
           let general=j["general"] as? [String:Any],let props=general["properties"] as? [String:Any],
           let obj=try? JSONSerialization.data(withJSONObject:props),let json=String(data:obj,encoding:.utf8){
            view.evaluateJavaScript("window.wallpaperPropertyListener?.applyUserProperties?.(\(json))")
        }
        update()
    }
    func webView(_ webView:WKWebView,didFailProvisionalNavigation navigation:WKNavigation!,withError error:Error){onFailure?(error.localizedDescription)}
    func update(){
        let js="window.lunaSet?.(\(!running),\(values.rate/100),\(values.volume/100))"
        view.evaluateJavaScript(js)
        view.setAllMediaPlaybackSuspended(!running)
    }
}
final class Player {
    let entry:Entry,stage:NSView
    var sky:Sky?,metal:MTKView?,web:LocalWeb?,player:AVQueuePlayer?,loop:AVPlayerLooper?,layer:AVPlayerLayer?
    var observer:NSKeyValueObservation?
    private var cfg:Controls
    var failure:((String)->Void)?
    var running=true
    init(_ entry:Entry,_ bounds:CGRect,_ cfg:Controls)throws{
        self.entry=entry;self.cfg=cfg
        stage=NSView(frame:bounds);stage.wantsLayer=true
        stage.layer?.backgroundColor=NSColor.black.cgColor;stage.layer?.masksToBounds=true
        switch entry.kind {
        case .moon:
            let engine=try Sky(cfg),view=MTKView(frame:bounds,device:engine.gpu)
            view.colorPixelFormat = .bgra8Unorm;view.colorspace=CGColorSpace(name:CGColorSpace.sRGB)
            view.framebufferOnly=true;view.delegate=engine;view.autoresizingMask=[.width,.height]
            (view.layer as? CAMetalLayer)?.maximumDrawableCount=2
            stage.addSubview(view);sky=engine;metal=view
        case .video:
            let asset=AVURLAsset(url:entry.file!)
            guard asset.isPlayable,!asset.tracks(withMediaType:.video).isEmpty else{throw Failure.issue("系统无法播放这个视频，请检查文件或编码。")}
            let item=AVPlayerItem(asset:asset),q=AVQueuePlayer()
            q.isMuted=true;q.preventsDisplaySleepDuringVideoPlayback=false
            player=q;loop=AVPlayerLooper(player:q,templateItem:item)
            let display=AVPlayerLayer(player:q)
            stage.layer?.addSublayer(display);layer=display
            observer=loop?.observe(\.status,options:[.new]){[weak self] l,_ in
                if l.status == .failed {DispatchQueue.main.async{self?.failure?(l.error?.localizedDescription ?? "播放失败")}}
            }
        case .web:
            let w=LocalWeb(entry.file!,bounds)
            w.onFailure={[weak self] message in self?.failure?(message)}
            stage.addSubview(w.view);web=w
        }
        configure(cfg)
    }
    func configure(_ values:Controls){
        cfg=values;sky?.settings=cfg
        if let v=metal {v.preferredFramesPerSecond=cfg.fps;if !running{sky?.setRunning(true);v.draw();sky?.setRunning(false)}}
        let b=stage.bounds,scale=cfg.zoom/100
        let rect=CGRect(x:b.width*(0.5-scale/2+cfg.dx/100),y:b.height*(0.5-scale/2-cfg.dy/100),width:b.width*scale,height:b.height*scale)
        CATransaction.begin();CATransaction.setDisableActions(true)
        layer?.frame=rect;layer?.videoGravity=cfg.fit ? .resizeAspect:.resizeAspectFill
        CATransaction.commit()
        if let q=player {
            q.isMuted=cfg.volume==0;q.volume=Float(cfg.volume/100)
            q.defaultRate=Float(cfg.rate/100)
            if running {q.rate=q.defaultRate}
        }
        if let w=web {w.view.frame=rect;w.values=cfg;w.update()}
    }
    func play(_ run:Bool){
        guard running != run else{return};running=run
        sky?.setRunning(run);metal?.isPaused = !run
        if let q=player {if run {q.rate=q.defaultRate}else{q.pause()}}
        if let w=web { w.running=run;w.update() }
    }
    deinit{
        metal?.isPaused=true;metal?.delegate=nil;player?.pause();loop?.disableLooping()
        web?.view.stopLoading();web?.view.setAllMediaPlaybackSuspended(true)
    }
}
