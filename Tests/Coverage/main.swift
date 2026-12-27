import Foundation
var cfg=Controls()
cfg.density=58;cfg.drift=15;cfg.shine=47;cfg.grain=77;cfg.dust=100
let frames=600,runs=16
let w=3840.0,h=2160.0
var totals=Array(repeating:0,count:16),bright=totals,visible=totals,blank=totals
var power=Array(repeating:0.0,count:16)
for _ in 0..<runs {
    var field=DustField()
    for _ in 0..<frames {
        field.advance(0.2,cfg,width:w,height:h)
        var seen=Set<Int>()
        for dot in field.vertices {
            let u=(1+Double(dot.position.x))*0.5,v=(1-Double(dot.position.y))*0.5
            if u<0 || u>=0.5 || v<0 || v>=1{continue}
            let k=Int(v*4)*4+Int(u*8)
            let value=dot.position.w
            totals[k]+=1
            if value>=0.18{visible[k]+=1;seen.insert(k)}
            if value>=0.32{bright[k]+=1}
            power[k]+=Double(value)*Double(1/(dot.shape.x*dot.shape.y))*pow(Double(dot.position.z),2)
        }
        for k in 0..<16 where !seen.contains(k){blank[k]+=1}
    }
}
let n=Double(frames*runs)
for (label,values) in [("all",totals),("visible",visible),("brighter",bright),("blank%",blank)] {
    print(label)
    for y in 0..<4 {print((0..<4).map{String(format:"%5.2f",Double(values[y*4+$0])/n*(label=="blank%" ? 100:1))}.joined(separator:" "))}
}
print("light energy")
for y in 0..<4 {print((0..<4).map{String(format:"%5.2f",power[y*4+$0]/n)}.joined(separator:" "))}

// Equal areas of sky should have comparable populations across two or
// more lifetimes, with no persistently unlit borders.
let average=Double(visible.reduce(0,+))/16
let meanBright=Double(bright.reduce(0,+))/16
precondition(visible.allSatisfy{abs(Double($0)/average-1)<0.22})
precondition(bright.allSatisfy{abs(Double($0)/meanBright-1)<0.32})
precondition(blank.allSatisfy{Double($0)/n<0.01})
