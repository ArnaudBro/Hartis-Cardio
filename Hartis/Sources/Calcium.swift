// SPDX-License-Identifier: LGPL-3.0-only
import Foundation

enum Region: String, CaseIterable, Codable {
    case lm = "Tronc commun", lad = "IVA", cx = "Circonflexe", rca = "Coronaire droite"
    case valve = "Valve aortique", left = "Cuspide gauche", right = "Cuspide droite", non = "Non coronaire"
    var aortic: Bool { ![.lm,.lad,.cx,.rca].contains(self) }
}
struct CalciumError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}
struct Plane: Codable, Sendable {
    let width, height: Int
    let dx, dy, thickness: Double
    let origin, axes: [Double]
    let hu: [Float]
}
struct Focus: Sendable {
    let indices: [Int]
    let peak: Float
    let area: Double
    var factor: Int { peak >= 400 ? 4 : peak >= 300 ? 3 : peak >= 200 ? 2 : 1 }
    var score: Double { area * Double(factor) }
}
struct Entry: Sendable {
    let region: Region
    let focus: Focus
}
struct Review: Sendable {
    var entries: [Entry] = []
    var checked = false
}
struct Amount {
    var score = 0.0, volume = 0.0
    var count = 0
}
enum Scope: String, CaseIterable, Sendable {
    case both = "Coronaires et valve aortique", cac = "Coronaires seules", avc = "Valve aortique seule"
    func includes(_ aortic: Bool) -> Bool { self == .both || self == (aortic ? .avc : .cac) }
}
struct Exam: Sendable {
    let scope: Scope
    let planes: [Plane]
    var reviews: [Review]
    var complete: Bool { reviews.allSatisfy(\.checked) }
    init(_ planes: [Plane], scope: Scope = .both) throws {
        self.scope = scope
        guard let p = planes.first, planes.count >= 2, planes.count <= 512,
              (1...2048).contains(p.width), (1...2048).contains(p.height),
              p.width*p.height*planes.count <= 100_000_000,
              (0.05...2).contains(p.dx), (0.05...2).contains(p.dy),
              p.axes.count == 6, p.origin.count == 3 else { throw CalciumError("Dimensions ou espacement non pris en charge.") }
        let a = p.axes
        let n = [a[1]*a[5]-a[2]*a[4], a[2]*a[3]-a[0]*a[5], a[0]*a[4]-a[1]*a[3]]
        func norm(_ x: [Double]) -> Double { sqrt(x.reduce(0){$0+$1*$1}) }
        guard abs(norm(n)-1)<0.0001, abs(norm(Array(a.prefix(3)))-1)<0.0001,
              abs(norm(Array(a.suffix(3)))-1)<0.0001, abs(n[2]) > 0.99 else {
            throw CalciumError("Série axiale requise. Vérifier les orientations DICOM.")
        }
        var sign = 0.0
        for (i,s) in planes.enumerated() {
            guard s.width == p.width, s.height == p.height, s.hu.count == p.width*p.height,
                  s.hu.allSatisfy(\.isFinite), abs(s.dx-p.dx)<0.00001, abs(s.dy-p.dy)<0.00001,
                  abs(s.thickness-3)<0.01, s.origin.count == 3, s.origin.allSatisfy(\.isFinite),
                  s.axes.count == 6, zip(a,s.axes).allSatisfy({abs($0-$1)<0.00001}) else {
                throw CalciumError("Coupe \(i+1) incompatible. Utiliser uniquement des coupes CT homogènes de 3 mm.")
            }
            if i > 0 {
                let delta = zip(s.origin,planes[i-1].origin).map(-)
                if i == 1 { sign = zip(delta,n).map(*).reduce(0,+) > 0 ? 1 : -1 }
                guard norm(zip(delta,n).map{$0 - sign*3*$1}) < 0.05 else {
                    throw CalciumError("Coupe \(i+1) : intervalle irrégulier, décalage, recouvrement ou inversion.")
                }
            }
        }
        self.planes = planes
        reviews = Array(repeating: Review(), count: planes.count)
    }
    func amount(_ include: (Region)->Bool) -> Amount {
        var result = Amount()
        for (i,review) in reviews.enumerated() {
            for e in review.entries where include(e.region) {
                result.score += e.focus.score
                result.volume += e.focus.area * planes[i].thickness
                result.count += 1
            }
        }
        return result
    }
}
extension Plane {
    // Composantes connexes 2D à huit voisins. Les bords de ligne ne se rejoignent jamais.
    func detect(mask: Set<Int>? = nil, excluding: Set<Int> = []) -> [Focus] {
        var eligible = hu.map { $0 >= 130 }
        if let mask { for j in eligible.indices where !mask.contains(j) { eligible[j] = false } }
        for j in excluding { eligible[j] = false }
        var found: [Focus] = []
        for seed in eligible.indices where eligible[seed] {
            var queue = [seed], head = 0, peak = hu[seed]
            eligible[seed] = false
            while head < queue.count {
                let j = queue[head], x = j%width, y = j/width
                head += 1
                peak = max(peak, hu[j])
                for r in max(0,y-1)...min(height-1,y+1) {
                    for c in max(0,x-1)...min(width-1,x+1) {
                        let k = r*width+c
                        if eligible[k] { eligible[k] = false; queue.append(k) }
                    }
                }
            }
            let area = Double(queue.count)*dx*dy
            if area >= 1-1e-9 { found.append(Focus(indices: queue, peak: peak, area: area)) }
        }
        return found
    }
}

extension Exam {
    // Réévaluer le pic, l’aire minimale et les composantes après chaque correction.
    mutating func edit(slice i: Int, pixels: Set<Int>, region: Region?) {
        if let region, !scope.includes(region.aortic) { return }
        let p = planes[i]
        let previous = reviews[i].entries
        var output: [Entry] = []
        for r in Region.allCases {
            var mask = Set(previous.filter{$0.region == r}.flatMap{$0.focus.indices})
            mask.subtract(pixels)
            if r == region { mask.formUnion(pixels) }
            if !mask.isEmpty {
                output += p.detect(mask:mask).map { Entry(region:r,focus:$0) }
            }
        }
        reviews[i] = Review(entries:output,checked:false)
    }
}
