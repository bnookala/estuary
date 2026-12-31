// swiftc -O TrialStationLayout.swift check_stations.swift -o /tmp/check_stations && /tmp/check_stations
import Foundation

@main
enum StationChecks {
    static func main() {
        var metro=0,regional=0,vaults=0,splits=0
        for biasStep in -10...10 {
            let bias=Double(biasStep)/10
            for demandStep in 0...100 {
                let demand=Double(demandStep)/100
                for terminus in [false,true] {
                    for freight in [false,true] {
                        let site=TrialStationLayout(demand:demand,bias:bias,regional:true,
                                                    terminus:terminus,transfer:false,freight:freight)
                        precondition(site.hallWidth/2+46<88.5)
                        precondition(site.roof.lowerBound < -site.hallWidth/2)
                        precondition(site.roof.upperBound > site.hallWidth/2)
                        precondition(-site.length/2<site.roof.lowerBound && site.roof.upperBound<site.length/2)
                        precondition(site.depth<13.15)
                        regional+=1
                    }
                    for tier in (terminus ? [0]:[0,1,2]) {
                        let site=TrialStationLayout(demand:demand,bias:bias,regional:false,
                                                    terminus:terminus,transfer:tier>0,lower:tier==1)
                        precondition(site.length>4*20.25+19.6 && site.length<2*82)
                        precondition(-site.length/2<site.roof.lowerBound && site.roof.upperBound<site.length/2)
                        precondition(site.vault ? tier != 1:site.depth<7.25)
                        if site.vault {vaults+=1}
                        let gap:ClosedRange<Double> = tier==1 ? -21.3...21.3 : (bias*22-4)...(bias*22+4)
                        let spans=site.spans(removing:gap)
                        if spans.count>1 {splits+=1}
                        for span in spans {
                            precondition(span.upperBound-span.lowerBound>12)
                            precondition(span.upperBound<=gap.lowerBound || span.lowerBound>=gap.upperBound)
                        }
                        var total=0.0
                        for j in -3..<3 {
                            guard let rail=site.parapet(start:30*Double(j),step:30) else {continue}
                            precondition(rail.upperBound <= -site.length/2 || rail.lowerBound >= site.length/2)
                            total+=rail.upperBound-rail.lowerBound
                        }
                        precondition(abs(total+site.length-180)<0.025)
                        metro+=1
                    }
                }
            }
        }
        precondition(vaults>0 && vaults<metro && splits>0)
        print("Metro",metro,"vaults",vaults,"split roofs",splits,"regional",regional)
    }
}
