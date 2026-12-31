import Foundation

/// Longitudinal ranges in metres, increasing along the railway.
/// Platform lengths cover the whole train at the existing stopping mark.
/// Bias the weather protection towards the busier end of the walk shed.
struct TrialStationLayout {
    let demand, length, hallWidth, depth:Double
    let roof:ClosedRange<Double>
    let vault:Bool

    init(demand raw:Double, bias:Double, regional:Bool, terminus:Bool, transfer:Bool,
         freight:Bool = false, lower:Bool = false) {
        let demand=min(1,max(0,raw))
        self.demand=demand
        length=regional ? 188:min(154,109+25*demand+(transfer ? 20:0)+(terminus ? 7:0))
        hallWidth=regional ? min(76,32+29*demand+(terminus ? 13:0)+(freight ? 6:0)):0
        let share=min(0.96,0.41+0.47*demand+(terminus ? 0.11:0)+(transfer ? 0.09:0))
        let half=length*share/2
        let reserve=regional ? hallWidth/2+1:17
        let free=min(length/2-half-1,half-reserve)
        let center=max(-1,min(1,bias*2.5))*max(0,free)
        roof=(center-half)...(center+half)
        vault = !regional && !lower && (transfer || terminus || demand>0.73)
        depth=regional ? min(12.65,6.8+5.1*demand+(terminus ? 2.2:0)):vault ? 22.6:5.1+1.78*demand
    }

    /// Trim a viaduct railing at the actual end of the passenger platform.
    /// The train stops at local distance zero. Only a segment with a
    /// positive exposed length needs a parapet.
    func parapet(start x:Double,step:Double) -> ClosedRange<Double>? {
        let a=x<0 ? x:max(x,length/2)
        let b=x<0 ? min(x+step,-length/2):x+step
        return b-a>0.01 ? a...b:nil
    }

    /// Split the canopy where a mezzanine or passenger bridge already
    /// provides shelter. Do not build a short orphaned strip at either end.
    func spans(removing gap:ClosedRange<Double>?) -> [ClosedRange<Double>] {
        guard let gap, gap.overlaps(roof) else {return [roof]}
        var result=[ClosedRange<Double>]()
        if gap.lowerBound-roof.lowerBound>12 {result.append(roof.lowerBound...gap.lowerBound)}
        if roof.upperBound-gap.upperBound>12 {result.append(gap.upperBound...roof.upperBound)}
        return result
    }
}
