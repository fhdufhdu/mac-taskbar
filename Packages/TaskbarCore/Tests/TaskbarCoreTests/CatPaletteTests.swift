import Testing
@testable import TaskbarCore

struct CatPaletteTests {
    private static let source: [UInt32] = [
        0x41332E, 0x554139, 0x60493F, 0x6D5144, 0x795A48, 0x87634D, 0x947059,
        0xA07E66, 0xAE8B72, 0xB7967C, 0xC0A084, 0xCBAC8F,
    ]

    private func bytes(_ colors: [UInt32], alpha: UInt8 = 255) -> [UInt8] {
        colors.flatMap { [UInt8($0 >> 16 & 0xFF), UInt8($0 >> 8 & 0xFF), UInt8($0 & 0xFF), alpha] }
    }

    private func brightness(_ b: [UInt8], _ i: Int) -> Double {
        0.299 * Double(b[i * 4]) + 0.587 * Double(b[i * 4 + 1]) + 0.114 * Double(b[i * 4 + 2])
    }

    @Test func brownIsUnchanged() {
        let input: [UInt8] = [1, 2, 3, 4, 200, 100, 50, 255, 0, 0, 0, 0, 15, 15, 15, 255]
        #expect(CatPalette.recolor(input, to: .brown) == input)
    }

    @Test(arguments: CatCoat.allCases)
    func transparentPixelsStayTransparent(coat: CatCoat) {
        let input: [UInt8] = [10, 20, 30, 0, 255, 255, 255, 0, 0, 0, 0, 0]
        #expect(CatPalette.recolor(input, to: coat) == input)
    }

    @Test(arguments: CatCoat.allCases)
    func darkPixelsKeepColor(coat: CatCoat) {
        let input = bytes([0x0F0F0F, 0x41332E, 0xCBAC8F])
        let out = CatPalette.recolor(input, to: coat)
        let expected: [UInt8] = coat == .black ? [0xF2, 0xC9, 0x4C, 255] : [0x0F, 0x0F, 0x0F, 255]
        #expect(Array(out[0..<4]) == expected)
    }

    @Test func brightnessOrderPreserved() {
        let out = CatPalette.recolor(bytes(Self.source), to: .ginger)
        for i in 1..<Self.source.count {
            #expect(brightness(out, i) > brightness(out, i - 1))
        }
    }

    @Test func extremesHitRampEnds() {
        let out = CatPalette.recolor(bytes(Self.source), to: .ginger)
        #expect(Array(out[0..<4]) == [0x5A, 0x24, 0x10, 255])
        let last = (Self.source.count - 1) * 4
        #expect(Array(out[last..<last + 4]) == [0xFF, 0xD3, 0x8A, 255])
    }
}
