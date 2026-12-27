import SwiftUI
import AppKit
import AVFoundation
import UniformTypeIdentifiers

private typealias LocalState<Value> = SwiftUI.State<Value>
private let mint=Color(red:0.60,green:0.86,blue:0.81)
private let dim=Color(white:0.66)
private let panel=Color(red:0.108,green:0.119,blue:0.134)
private let base=Color(red:0.067,green:0.073,blue:0.087)
private let line=Color.white.opacity(0.09)

struct Thumbnail: View {
    let entry:Entry
    @LocalState private var image:NSImage?
    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color(white:0.16)
                Image(systemName:entry.kind.glyph).font(.largeTitle).foregroundStyle(.tertiary)
                if let image {Image(nsImage:image).resizable().scaledToFill().frame(width:proxy.size.width,height:proxy.size.height).clipped()}
            }.frame(width:proxy.size.width,height:proxy.size.height)
        }.aspectRatio(16/9,contentMode:.fit).task(id:entry.id) {
            image=nil
            if let url=entry.cover,let source=CGImageSourceCreateWithURL(url as CFURL,nil),
               let cg=CGImageSourceCreateThumbnailAtIndex(source,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:800,kCGImageSourceCreateThumbnailWithTransform:true] as CFDictionary){
                image=NSImage(cgImage:cg,size:.zero)
            }else if entry.kind == .video,let url=entry.file {
                let gen=AVAssetImageGenerator(asset:AVURLAsset(url:url))
                gen.appliesPreferredTrackTransform=true;gen.maximumSize=CGSize(width:640,height:400)
                if let shot=try? await gen.image(at:.zero),!Task.isCancelled{image=NSImage(cgImage:shot.image,size:.zero)}
            }
        }
    }
}
struct Tile:View {
    @ObservedObject var model:Library
    let item:Entry
    @LocalState private var hover=false
    var active:Bool{model.currentID==item.id}
    var body:some View {
        VStack(spacing:9) {
            Button{model.apply(item)}label:{
                Thumbnail(entry:item)
                    .overlay(alignment:.topLeading){
                        if active{Label(model.paused ? "已暂停":"使用中",systemImage:model.paused ? "pause.fill":"waveform").font(.system(size:10,weight:.semibold)).foregroundStyle(.black).padding(.horizontal,9).padding(.vertical,5).background(mint,in:Capsule()).padding(10)}
                    }
                    .overlay(alignment:.bottomTrailing){
                        Label(item.kind.rawValue,systemImage:item.kind.glyph).font(.system(size:10,weight:.medium)).padding(.horizontal,8).padding(.vertical,4).background(.black.opacity(0.63),in:Capsule()).padding(9)
                    }
                    .clipShape(RoundedRectangle(cornerRadius:12))
                    .overlay(RoundedRectangle(cornerRadius:12).strokeBorder(active ? mint:(hover ? .white.opacity(0.45):line),lineWidth:active ? 2:1))
            }.buttonStyle(.plain).onHover{hover=$0}.help("应用到桌面")
            HStack(spacing:6){
                Text(item.title).lineLimit(1).font(.system(size:13,weight:.medium))
                Spacer(minLength:4)
                Button{model.requestDeletion(item)}label:{
                    Image(systemName:"trash").foregroundStyle(dim).frame(width:22,height:22).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("删除「"+item.title+"」").help("从壁纸库删除…")
                Button{model.star(item)}label:{Image(systemName:model.favorites.contains(item.id) ? "heart.fill":"heart").foregroundStyle(model.favorites.contains(item.id) ? mint:dim)}.buttonStyle(.plain).help("收藏或取消收藏")
            }.padding(.horizontal,3)
        }.contextMenu{
            Button("设为壁纸"){model.apply(item)}
            Button(model.favorites.contains(item.id) ? "取消收藏":"收藏"){model.star(item)}
            if let url=item.file { Button("在访达中显示"){NSWorkspace.shared.activateFileViewerSelecting([url])} }
            Divider()
            Button(role:.destructive){model.requestDeletion(item)}label:{Label("从壁纸库删除…",systemImage:"trash")}
        }
    }
}
struct NumberBox:View {
    var label:String
    @Binding var value:Double
    let limits:ClosedRange<Double>
    var unit:String
    var decimals:Int=2
    @LocalState private var draft=""
    @FocusState private var editing:Bool
    private var display:String {NumericSetting.format(value,places:decimals)}
    private var valid:Bool {NumericSetting.parse(draft,range:limits,places:decimals) != nil}
    private func commit(){
        guard draft != display else{return}
        if let result=NumericSetting.parse(draft,range:limits,places:decimals) {
            value=result
        }else {NSSound.beep()}
        draft=display
    }
    private var border:Color {editing ? (valid ? mint:Color.orange):line}
    private var hint:String {
        let low=NumericSetting.format(limits.lowerBound,places:decimals)
        let high=NumericSetting.format(limits.upperBound,places:decimals)
        return "\(label)  \(low) – \(high)\(unit)，回车确认"
    }
    private var field:some View {
        TextField(label,text:$draft)
            .accessibilityLabel(Text(label+"数值"))
            .textFieldStyle(.plain).multilineTextAlignment(.trailing)
            .font(.system(size:12).monospacedDigit())
            .focused($editing)
            .onAppear{draft=display}
            .onChange(of:value){_,_ in draft=display}
            .onChange(of:editing){_,on in if !on {commit()}}
            .onSubmit{commit();editing=false}
            .onExitCommand{draft=display;editing=false}
    }
    var body:some View {
        HStack(spacing:4){
            field.padding(.horizontal,6).frame(width:66,height:24)
                .background(Color.white.opacity(editing ? 0.115:0.062),in:RoundedRectangle(cornerRadius:6))
                .overlay(RoundedRectangle(cornerRadius:6).strokeBorder(border))
                .help(hint)
            Text(unit).foregroundStyle(dim).font(.system(size:11)).frame(minWidth:14,alignment:.leading)
        }
    }
}
struct ValueRow:View {
    var label:String
    @Binding var value:Double
    var limits:ClosedRange<Double>
    var unit="%"
    init(_ label:String,_ value:Binding<Double>,_ limits:ClosedRange<Double> = 0...100,_ unit:String="%"){
        self.label=label;self._value=value;self.limits=limits;self.unit=unit
    }
    var body:some View{
        HStack(spacing:9){
            Text(label).frame(width:64,alignment:.leading)
            Slider(value:$value,in:limits,step:1).labelsHidden().controlSize(.small).accessibilityLabel(label)
            NumberBox(label:label,value:$value,limits:limits,unit:unit)
        }.font(.system(size:12)).frame(height:25)
    }
}
struct PresetRow:View {
    var label:String
    @Binding var value:Int
    var limits:ClosedRange<Double>
    var unit:String
    let choices:[Int]
    var body:some View {
        HStack(spacing:9){
            Text(label).frame(width:64,alignment:.leading)
            Menu {
                ForEach(choices,id:\.self){n in
                    Button(n==0 ? "关闭":"\(n) "+unit){value=n}
                }
            }label:{ Text(value==0 ? "关闭":"常用值") }.controlSize(.small)
            NumberBox(label:label,value:Binding(get:{Double(value)},set:{value=Int($0)}),limits:limits,unit:unit,decimals:0)
        }.font(.system(size:12))
    }
}
struct Inspector:View {
    @ObservedObject var m:Library
    func heading(_ title:String)->some View{
        HStack{Text(title).font(.system(size:12,weight:.semibold)).foregroundStyle(mint);Rectangle().fill(line).frame(height:1)}.padding(.top,8)
    }
    var body:some View{
        ScrollView {
            VStack(alignment:.leading,spacing:10){
                if m.usingSystem {
                    Label("系统桌面",systemImage:"desktopcomputer").font(.headline)
                    Text("选择一张壁纸即可继续播放。").foregroundStyle(dim)
                }else{
                    HStack{
                        Text(m.active.origin+"  /  "+m.active.kind.rawValue).font(.caption).foregroundStyle(dim)
                        Spacer()
                        Button("恢复默认"){m.controls=Controls()}.font(.caption).buttonStyle(.plain).foregroundStyle(dim)
                    }
                    HStack{
                        Text(m.active.title).font(.system(size:20,weight:.semibold)).lineLimit(1)
                        Spacer()
                        Button{m.paused.toggle()}label:{Image(systemName:m.paused ? "play.fill":"pause.fill").frame(width:30,height:30).background(.white.opacity(0.09),in:Circle())}.buttonStyle(.plain).help(m.paused ? "继续":"暂停")
                    }
                    if m.active.kind == .moon {
                        heading("月面")
                        ValueRow("月面亮度",$m.controls.light,15...120)
                        ValueRow("自转速度",$m.controls.speed,0...200)
                        HStack {
                            Text("每圈时长")
                            Spacer()
                            if m.controls.speed==0 { Text("自转已停止").font(.caption).foregroundStyle(dim) }
                            NumberBox(label:"每圈时长",value:Binding(get:{m.controls.speed>0 ? 400/m.controls.speed : 0},set:{m.controls.speed=$0==0 ? 0 : 400/max(2,$0)}),limits:0...40000,unit:"分钟")
                        }.help("输入每圈分钟数，自动换算自转速度。最短 2 分钟，输入 0 停止自转。")
                        PresetRow(label:"目标帧率",value:$m.controls.fps,limits:1...120,unit:"帧",choices:[15,24,30,60,120])
                            .help("实际帧率受显示器刷新率限制")
                        ValueRow("光照方向",$m.controls.azimuth,0...360,"°")
                        ValueRow("受光范围",$m.controls.phase,-50...160)
                        heading("构图")
                        ValueRow("月球大小",$m.controls.radius,12...105)
                        ValueRow("水平位置",$m.controls.x)
                        ValueRow("垂直位置",$m.controls.y)
                        heading("星空")
                        ValueRow("星点密度",$m.controls.density,0...300)
                        ValueRow("飘散速度",$m.controls.drift)
                        ValueRow("星点亮度",$m.controls.shine,0...180)
                        ValueRow("浮尘感",$m.controls.dust).help("增加细小的浮尘、柔焦和光照层次，调到 0 可恢复原来的星点")
                        ValueRow("尘粒大小",$m.controls.grain,15...150).help("调整浮尘的细小程度。数值越小，颗粒越细，经典星点不受影响。")
                        ValueRow("闪烁强度",$m.controls.twinkle).help("调节尘粒转动时的明暗起伏与反光，调到 0 关闭闪烁")
                        ValueRow("光晕强度",$m.controls.glow,0...250)
                    }else{
                        heading("播放")
                        ValueRow("播放速度",$m.controls.rate,25...200)
                        ValueRow("音量",$m.controls.volume)
                        heading("画面")
                        if m.active.kind == .video{Toggle("完整显示画面",isOn:$m.controls.fit)}
                        ValueRow("画面缩放",$m.controls.zoom,50...250)
                        ValueRow("水平偏移",$m.controls.dx,-100...100)
                        ValueRow("垂直偏移",$m.controls.dy,-100...100)
                        if m.active.kind == .web {Text("速度与音量用于网页内的媒体。网页脚本可自行控制动画节奏。").font(.caption).foregroundStyle(dim).fixedSize(horizontal:false,vertical:true)}
                    }
                }
                heading("自动轮换")
                PresetRow(label:"轮换间隔",value:$m.interval,limits:0...1440,unit:"分钟",choices:[0,1,5,15,30,60,120])
                    .help("输入 0 关闭自动轮换")
                if m.interval>0 {
                    Toggle("随机顺序",isOn:$m.shuffle)
                    Text("优先轮换收藏，跳过未授权的网页。").font(.caption).foregroundStyle(dim)
                }
                heading("通用")
                Toggle("桌面被完全遮挡时暂停",isOn:$m.autoPause)
                Toggle("登录时启动",isOn:Binding(get:{m.login},set:{m.setLogin($0)}))
            }.controlSize(.small).toggleStyle(.switch).padding(22)
        }.frame(width:336).background(panel)
    }
}
struct LibraryView:View {
    @ObservedObject var model:Library
    @LocalState private var filter="全部"
    @LocalState private var query=""
    @LocalState private var dragging=false
    var filtered:[Entry] {
        model.entries.filter{item in
            (filter=="全部" || filter==item.kind.rawValue || (filter=="收藏" && model.favorites.contains(item.id))) &&
            (query.isEmpty || item.title.localizedCaseInsensitiveContains(query))
        }
    }
    var body:some View {
        VStack(spacing:0){
            HStack(spacing:15){
                Image(systemName:"moon.stars.fill").font(.system(size:21)).foregroundStyle(mint)
                Text("月栖").font(.system(size:20,weight:.semibold))
                Rectangle().fill(line).frame(width:1,height:20)
                Text("壁纸库").font(.system(size:14,weight:.medium))
                Spacer()
                HStack {
                    Image(systemName:"magnifyingglass").foregroundStyle(dim)
                    TextField("搜索壁纸",text:$query).textFieldStyle(.plain).frame(width:138)
                    if !query.isEmpty{Button{query=""}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain)}
                }.padding(.horizontal,11).frame(height:31).background(.white.opacity(0.07),in:RoundedRectangle(cornerRadius:9))
                Button{model.refresh()}label:{Image(systemName:"arrow.clockwise")}.buttonStyle(.plain).help("刷新本地与 Mirage 壁纸")
                Button{filter="全部";query="";model.picker()}label:{
                    Label("导入壁纸",systemImage:"plus").font(.system(size:13,weight:.semibold)).padding(.horizontal,13).frame(height:32).foregroundStyle(.black).background(mint,in:RoundedRectangle(cornerRadius:9))
                }.buttonStyle(.plain)
            }.padding(.horizontal,23).frame(height:68)
            Rectangle().fill(line).frame(height:1)
            HStack(spacing:0) {
                VStack(alignment:.leading,spacing:0) {
                    HStack(spacing:5) {
                        ForEach(["全部","收藏","原生","视频","网页"],id:\.self){f in
                            Button{filter=f}label:{Text(f).font(.system(size:13,weight:.medium)).padding(.horizontal,13).padding(.vertical,6).foregroundStyle(f==filter ? .white:dim).background(f==filter ? Color.white.opacity(0.12):Color.clear,in:Capsule())}.buttonStyle(.plain)
                        }
                        Spacer()
                        Text("\(filtered.count) 张").font(.caption).foregroundStyle(dim)
                    }.padding(.horizontal,19).frame(height:59)
                    if filtered.isEmpty {
                        VStack(spacing:12){
                            Spacer();Image(systemName:"rectangle.stack").font(.largeTitle)
                            Text("这里还没有壁纸").font(.headline)
                            Text("试试其他分类，或拖入视频和网页文件夹。").font(.callout)
                            Spacer()
                        }.foregroundStyle(dim).frame(maxWidth:.infinity)
                    }else{
                        ScrollView{
                            LazyVGrid(columns:[GridItem(.adaptive(minimum:252),spacing:19)],spacing:21){
                                ForEach(filtered){entry in Tile(model:model,item:entry)}
                            }.padding(.horizontal,23).padding(.bottom,22)
                        }
                    }
                    HStack {
                        Image(systemName:"tray.and.arrow.down")
                        Text("拖入视频、HTML 或项目文件夹")
                        Spacer()
                        if model.removed.isEmpty {
                            Text("兼容的 Mirage 作品会自动显示")
                        }else{
                            Menu {
                                ForEach(model.removed){item in
                                    Button("恢复「"+item.title+"」"){
                                        model.restore(item)
                                        filter="全部";query=""
                                    }
                                }
                            }label:{
                                Label("已删除（\(model.removed.count)）",systemImage:"trash")
                            }.fixedSize().foregroundStyle(mint).help("恢复已删除的壁纸")
                        }
                    }.font(.caption).foregroundStyle(dim).padding(.horizontal,22).frame(height:37)
                }
                Rectangle().fill(line).frame(width:1)
                Inspector(m:model).id(model.currentID)
            }
        }
        .frame(minWidth:940,minHeight:640)
        .background(base).preferredColorScheme(.dark).tint(mint)
        .overlay{if dragging{RoundedRectangle(cornerRadius:12).strokeBorder(mint,style:StrokeStyle(lineWidth:2,dash:[6])).padding(5).allowsHitTesting(false)}}
        .onDrop(of:[UTType.fileURL],isTargeted:$dragging){providers in
            filter="全部";query=""
            for p in providers{
                _=p.loadObject(ofClass:URL.self){url,_ in
                    if let url,url.isFileURL {DispatchQueue.main.async{model.add([url])}}
                }
            }
            return true
        }
    }
}
