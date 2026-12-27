import Foundation

enum NumericSetting {
    static func format(_ value:Double,places:Int)->String {
        let n=String(format:"%.*f",locale:Locale(identifier:"en_US_POSIX"),places,value)
        if places==0 {return n}
        var text=n
        while text.last=="0" {text.removeLast()}
        if text.last=="." {text.removeLast()}
        return text=="-0" ? "0":text
    }
    static func parse(_ input:String,range:ClosedRange<Double>,places:Int)->Double? {
        var s=input.precomposedStringWithCompatibilityMapping.trimmingCharacters(in:.whitespacesAndNewlines)
        for symbol in ["%","°","分钟","分","帧"] where s.hasSuffix(symbol) {s.removeLast(symbol.count)}
        s=s.trimmingCharacters(in:.whitespaces).replacingOccurrences(of:"−",with:"-").replacingOccurrences(of:",",with:".")
        guard s.allSatisfy({$0.isNumber || "+-.".contains($0)}),let d=Double(s),d.isFinite else{return nil}
        let factor=pow(10.0,Double(places))
        return (max(range.lowerBound,min(d,range.upperBound))*factor).rounded()/factor
    }
}
