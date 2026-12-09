import Foundation
import Testing
@testable import TaskbarCore

private func loadTokens() throws -> [String: Any] {
    var url = URL(fileURLWithPath: #filePath)
    for _ in 0..<5 { url.deleteLastPathComponent() }
    url.append(path: "design/project/tokens.json")
    let data = try Data(contentsOf: url)
    return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
}

private func tokenList(_ json: [String: Any], _ group: String) throws -> [[String: Any]] {
    let g = try #require(json[group] as? [String: Any])
    return try #require(g["tokens"] as? [[String: Any]])
}

private func camel(_ kebab: String) -> String {
    let parts = kebab.split(separator: "-").map(String.init)
    return parts[0] + parts.dropFirst().map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
}

private func parseColor(_ s: String) throws -> RGBA {
    if s.hasPrefix("#") {
        let v = try #require(UInt32(s.dropFirst(), radix: 16))
        return RGBA(r: Double((v >> 16) & 0xff) / 255, g: Double((v >> 8) & 0xff) / 255,
                    b: Double(v & 0xff) / 255, a: 1)
    }
    let inner = s.drop { $0 != "(" }.dropFirst().dropLast()
    let n = inner.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
    try #require(n.count == 4)
    return RGBA(r: n[0] / 255, g: n[1] / 255, b: n[2] / 255, a: n[3])
}

private func close(_ a: RGBA, _ b: RGBA) -> Bool {
    abs(a.r - b.r) < 0.001 && abs(a.g - b.g) < 0.001 && abs(a.b - b.b) < 0.001 && abs(a.a - b.a) < 0.001
}

@Test func matchesTokensJSON() throws {
    let tokens = try tokenList(loadTokens(), "color")
    var checked = 0
    for t in tokens {
        let name = try #require(t["name"] as? String)
        if name == "desktop" || name.hasPrefix("sample-") { continue }
        let value = try #require(t["value"] as? [String: String])
        let actual = try #require(DesignTokens.allColors[camel(name)], "missing \(name)")
        #expect(close(actual.light, try parseColor(try #require(value["light"]))), "\(name) light")
        #expect(close(actual.dark, try parseColor(try #require(value["dark"]))), "\(name) dark")
        checked += 1
    }
    #expect(checked == DesignTokens.allColors.count)
}

@Test func matchesSizes() throws {
    let json = try loadTokens()
    var checked = 0
    for group in ["spacing", "radius", "size"] {
        for t in try tokenList(json, group) {
            let name = try #require(t["name"] as? String)
            let raw = try #require(t["value"] as? String)
            let px = try #require(Double(raw.replacingOccurrences(of: "px", with: "")))
            let actual = try #require(DesignTokens.allSizes[camel(name)], "missing \(name)")
            #expect(Double(actual) == px, "\(name)")
            checked += 1
        }
    }
    #expect(checked == DesignTokens.allSizes.count)
}

@Test func motionValues() {
    #expect(DesignTokens.Motion.fast == 0.083)
    #expect(DesignTokens.Motion.normal == 0.167)
    #expect(DesignTokens.Motion.reorder == 0.25)
    #expect(DesignTokens.Motion.hoverDelay == 0.5)
    #expect(DesignTokens.Motion.closeDelay == 0.3)
}
