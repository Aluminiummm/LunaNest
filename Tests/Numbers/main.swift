import Foundation
func read(_ s:String,_ places:Int=2)->Double? {
    NumericSetting.parse(s,range:-50...160,places:places)
}
precondition(read("－２５．７５％") == -25.75)
precondition(read("−4,5°") == -4.5)
precondition(read(" 22 分钟 ") == 22)
precondition(read("223") == 160 && read("-60") == -50)
precondition(read("20.5",0) == 21 && read("0.137") == 0.14)
for s in ["", " ", ".", "5..1","nan","-inf","--7","100x","2e3"] {precondition(read(s) == nil)}
for (v,s) in [(83.9,"83.9"),(-40.12,"-40.12"),(100.0,"100"),(0.01,"0.01"),(40000.0,"40000")] {
    let formatted=NumericSetting.format(v,places:2)
    precondition(formatted==s,"Expected \(s), got \(formatted)")
}
precondition(NumericSetting.format(30,places:0)=="30")
print("Numeric controls OK")
