import Foundation
import simd

// Coordinates are in a 2160-high space. Each mote is persistent for its
// lifetime, so no frame-to-frame random numbers enter the motion or light.
struct DustVertex {
    var position: SIMD4<Float>
    var optics: SIMD4<Float>
    var shape: SIMD4<Float>
}
private struct Mote {
    let x, y, radius, tilt, roll, spin, offset, depth:Double
    let tile:Int, u,v, lightPhase:Double
    var age:Double
    init(_ age:Double, fine:Bool, aspect:Double, tile:Int){
        self.tile=tile
        // One jittered sample in each of 32 regions per shuffled batch.
        // The region seeds the position only, never confines the motion.
        u=(Double(tile%8)+Double.random(in:0..<1))/8-0.5
        v=(Double(tile/8)+Double.random(in:0..<1))/4-0.5
        lightPhase=Double.random(in:0 ..< 2 * .pi)
        let a=Double.random(in:0 ..< 2 * .pi)
        let r=sqrt(Double.random(in:0...1))*1024
        let w=1080*aspect
        self.age=age
        x=fine ? Double.random(in:-w...w) : r*cos(a)
        y=fine ? Double.random(in:-1080...1080) : r*sin(a)
        radius=fine ? Double.random(in:1.5...3.3) : Double.random(in:3...5)
        tilt=Double.random(in:0...2 * .pi)
        roll=Double.random(in:0...2 * .pi)
        spin=Double.random(in:0.39...0.94)
        offset=Double.random(in:0...2 * .pi)
        depth=Double.random(in:0...1)
    }
}

struct DustField {
    private var grains=[Mote](),specks=[Mote]()
    private var time=0.0
    private(set) var vertices=[DustVertex]()

    mutating func advance(_ dt:Double, _ cfg:Controls, width w:Double, height h:Double){
        time+=dt
        vertices.removeAll(keepingCapacity:true)
        let amount=cfg.dust/100, glints=cfg.twinkle/100
        let dustMix=1-pow(1-amount,3)
        let sc=h/2160,aspect=w/h, cx=w*cfg.x/100,cy=h*cfg.y/100,rad=h*cfg.radius/100
        // The disk shader rotates the image by 0.16 radians before lighting.
        let az=cfg.azimuth * .pi/180-0.16
        let sun=simd_normalize(SIMD3(cos(az),-sin(az),cfg.phase/100))
        let lamp=sqrt(cfg.light/78)
        let clock=time
        func layer(_ motes: inout [Mote], fine:Bool, count:Int, output:inout [DustVertex]){
            if motes.count<count {
                let start=motes.count-motes.count%32
                let used=Set(motes[start...].map(\.tile))
                var bag=(0..<32).filter{!used.contains($0)}.shuffled()
                while motes.count<count {
                    if bag.isEmpty {bag=Array(0..<32).shuffled()}
                    motes.append(Mote(Double.random(in:0..<5),fine:fine,aspect:aspect,tile:bag.removeLast()))
                }
            }
            if motes.count>count {motes.removeLast(motes.count-count)}
            for i in motes.indices {
                motes[i].age+=dt*cfg.drift/100*(fine ? 0.64 : 1)
                if motes[i].age>=5 {motes[i]=Mote(motes[i].age-5,fine:fine,aspect:aspect,tile:motes[i].tile)}
                let g=motes[i], t=g.age
                let z=2607.35/(2607.35-1250*(t-5*(1-exp(-t/5))))
                // A short depth range keeps the near layer from rushing into the lens.
                let inAir=0.98+0.13*tanh((z-1)*1.3)+0.034*t+0.04*g.depth
                let zoom=fine ? 0.96+0.05*t+0.04*g.depth : z+(inAir-z)*dustMix
                let sway=amount*(0.55+0.75*g.depth)
                let dx=sway*(19*sin(1.65*t+g.roll)+7*cos(3.9*t+g.tilt))
                let dy=sway*(13*cos(1.31*t+g.tilt)+6*sin(3.3*t+g.roll)-9*t)
                // A weak shared current plus local eddies, with no per-frame jitter.
                let flow=t*(fine ? 1.55 : 1.0)
                let fieldWidth=2160*aspect+64.0
                let fieldHeight=2224.0
                let ax=g.u*fieldWidth, ay=g.v*fieldHeight
                let wave=flow*1.9+ax/690+ay/470
                let bend=flow*3.7+g.offset
                // Continuous, periodic drift: near the edges the field moves
                // outwards on both sides without depleting any corner.
                let travel=(t-2.5)*(fine ? 0.64 : 1.0)
                let fx=ax+travel*(27*sin(g.u*2 * .pi)+14*cos(g.roll))
                    + dx+sway*(21*sin(wave)+6*cos(bend))
                let fy=ay+travel*(24*sin(g.v*2 * .pi)+12*sin(g.tilt))
                    + dy+sway*(18*cos(wave*0.81)+5*sin(bend))
                let blend=fine ? 1 : dustMix
                let rawX=(1-blend)*g.x*z+blend*fx
                let rawY=(1-blend)*g.y*z+blend*fy
                // Wrap beyond the screen, never through the visible interior.
                let px=amount==0 ? rawX : rawX-fieldWidth*floor(rawX/fieldWidth+0.5)
                let py=amount==0 ? rawY : rawY-fieldHeight*floor(rawY/fieldHeight+0.5)
                let sx=w/2+px*sc,sy=h/2+py*sc
                guard sx > -60,sy > -60,sx<w+60,sy<h+60 else{continue}
                let edge=(hypot(sx-cx,sy-cy)-rad-2*sc)/(25*sc)
                guard edge>0 else{continue}
                let fade=min(1,t*2,(5-t)*2,edge)
                let legacySize=g.radius*3.55*(1+2.1*tanh((zoom-1)/2.1))*sc

                // A sheet of illumination is shared by nearby grains. The
                // camera-facing half vector selects brief reflections as
                // each irregular grain tumbles at its own angular velocity.
                let view=simd_normalize(SIMD3(-px,-py,2607.35))
                let halfway=simd_normalize(sun+view)
                let a=clock*g.spin+g.roll+0.29*sin(0.71*clock+g.tilt)
                let b=g.tilt+0.55*sin(clock*g.spin*0.47+g.offset)
                let normal=SIMD3(sin(a)*cos(b),sin(a)*sin(b),cos(a))
                let incidence=abs(simd_dot(normal,sun))
                let align=abs(simd_dot(normal,halfway))
                let glint=exp(-54*(1-align))
                // Independent depth phases prevent a fixed dark band across
                // an entire corner while retaining directional reflection.
                let coord=(px*sun.y-py*sun.x)/410
                let beam=0.24*sin(coord+g.lightPhase)+0.10*sin(2.33*coord+g.offset)
                let light=lamp*(0.96+beam)*(0.92+0.13*sun.z)
                let ripple=0.5+0.5*sin(1.71*a+0.55*cos(g.offset+clock*0.91))
                let shimmer=glints*(0.70*(incidence-0.5)+0.27*(ripple-0.5)+1.82*glint)
                let scatter=light*max(0.05,0.76+shimmer)
                let flare=glint*glints*amount
                // Only a small fraction of nearby flecks drift out of focus.
                let blur=pow(g.depth,11)*amount
                let scale=cfg.grain/45 * sc
                let length=(fine ? 0.40 : 0.53)*g.radius*scale*(1+0.18*tanh(zoom-1))
                let aspectRatio=0.29+0.51*abs(cos(g.tilt+g.offset))
                let width=length*aspectRatio
                // Model the finite pixel footprint before rasterization. Unresolved
                // grains lose energy smoothly instead of blinking at pixel edges.
                let softness=0.69+blur*1.45*sc
                let major=hypot(length,softness),minor=hypot(width,softness)
                let energy=min(1,(length*width)/(major*minor))
                // Compensate the smaller footprint mostly in the midtones.
                let reflected=scatter*(fine ? 0.91 : 1.05)*sqrt(energy)
                let sparkle=reflected*(1+0.36/(1+reflected*reflected))
                let power=cfg.shine*0.01*fade*(fine ? amount*sparkle : 1+dustMix*(sparkle-1))
                let diameter=legacySize+(max(5,major*4.2)-legacySize)*dustMix
                let angle=b+0.31*sin(a)*glints+g.roll
                let pos=SIMD4<Float>(Float(sx*2/w-1),Float(1-sy*2/h),Float(diameter),Float(power))
                let optics=SIMD4<Float>(Float(blur),Float(flare),Float(dustMix),Float(angle))
                let shape=SIMD4<Float>(Float(diameter/major),Float(diameter/minor),Float(sin(g.offset)),Float(cos(g.tilt)))
                output.append(DustVertex(position:pos,optics:optics,shape:shape))
            }
        }
        layer(&grains,fine:false,count:Int((1.25*cfg.density).rounded()),output:&vertices)
        layer(&specks,fine:true,count:amount>0 ? Int((4.6*cfg.density).rounded()):0,output:&vertices)
    }
}
