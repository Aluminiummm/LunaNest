import AppKit
let t="build/AppIcon.iconset/"
try FileManager.default.createDirectory(atPath:t,withIntermediateDirectories:true)
for p in [16,32,128,256,512] {
    for mult in [1,2] {
        let n=p*mult
        let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:rep)
        let ctx=NSGraphicsContext.current!.cgContext
        ctx.scaleBy(x:CGFloat(n)/1024,y:CGFloat(n)/1024)
        let path=NSBezierPath(roundedRect:NSMakeRect(95,95,834,834),xRadius:187,yRadius:187)
        path.addClip()
        NSGradient(colors:[NSColor(srgbRed:0.03,green:0.05,blue:0.12,alpha:1),NSColor(srgbRed:0.19,green:0.31,blue:0.42,alpha:1)])!.draw(in:path,angle:70)
        ctx.setShadow(offset:.zero,blur:63,color:NSColor.cyan.withAlphaComponent(0.32).cgColor)
        let moon=NSBezierPath();moon.move(to:NSPoint(x:512,y:793))
        moon.curve(to:NSPoint(x:772,y:363),controlPoint1:NSPoint(x:381,y:530),controlPoint2:NSPoint(x:550,y:287))
        moon.curve(to:NSPoint(x:245,y:602),controlPoint1:NSPoint(x:569,y:54),controlPoint2:NSPoint(x:137,y:279))
        moon.curve(to:NSPoint(x:512,y:793),controlPoint1:NSPoint(x:285,y:716),controlPoint2:NSPoint(x:389,y:784))
        NSGradient(colors:[NSColor(srgbRed:0.39,green:0.78,blue:0.78,alpha:1),.white])!.draw(in:moon,angle:90)
        NSColor.white.setFill()
        for (x,y,r) in [(672.0,624.0,113.0),(788,763,34),(557,499,21)] {
            let q=NSBezierPath();q.move(to:NSPoint(x:x+r,y:y))
            for i in 0..<4 {
                let a=Double(i)*Double.pi/2,b=a+Double.pi/2
                q.curve(to:NSPoint(x:x+r*cos(b),y:y+r*sin(b)),controlPoint1:NSPoint(x:x+0.2*r*cos(a),y:y+0.2*r*sin(a)),controlPoint2:NSPoint(x:x+0.2*r*cos(b),y:y+0.2*r*sin(b)))
            };q.fill()
        }
        let suffix=mult==2 ? "@2x":""
        try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:t+"icon_\(p)x\(p)\(suffix).png"))
    }
}
