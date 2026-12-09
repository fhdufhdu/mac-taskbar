import Testing
@testable import TaskbarCore

struct HoverKeysTests {
    private func decide(
        _ target: HoverKeyTarget?, _ character: Character?, modifiers: Bool = false, repeated: Bool = false,
        inside: Bool = true
    ) -> HoverKeyDecision {
        HoverKeys.decide(target: target, pointerInside: inside, character: character, hasModifiers: modifiers, isRepeat: repeated)
    }

    @Test func pointerOutsideTargetExpiresAndPassesKeyThrough() {
        #expect(decide(.previewWindow, "q", inside: false) == .expire)
        #expect(decide(.appButton, "w", inside: false) == .expire)
        #expect(decide(.appButton, nil, modifiers: true, inside: false) == .expire)
        #expect(decide(nil, "q", inside: false) == .passThrough)
    }

    @Test func qQuitsFromButtonAndPreview() {
        #expect(decide(.appButton, "q") == .perform(.quitApp))
        #expect(decide(.previewWindow, "q") == .perform(.quitApp))
    }

    @Test func wClosesOnlyOnPreview() {
        #expect(decide(.previewWindow, "w") == .perform(.closeWindow))
        #expect(decide(.appButton, "w") == .passThrough)
    }

    @Test func noTargetPassesEverythingThrough() {
        #expect(decide(nil, "q") == .passThrough)
        #expect(decide(nil, "w") == .passThrough)
    }

    @Test func modifiedKeysPassThrough() {
        #expect(decide(.previewWindow, "q", modifiers: true) == .passThrough)
        #expect(decide(.previewWindow, "w", modifiers: true) == .passThrough)
    }

    @Test func uppercaseLettersMatch() {
        #expect(decide(.previewWindow, "Q") == .perform(.quitApp))
        #expect(decide(.previewWindow, "W") == .perform(.closeWindow))
    }

    @Test func untranslatableKeyPassesThrough() {
        #expect(decide(.previewWindow, nil) == .passThrough)
    }

    @Test func otherKeysPassThrough() {
        #expect(decide(.previewWindow, "a") == .passThrough)
    }

    @Test func repeatsAreConsumedWithoutAction() {
        #expect(decide(.previewWindow, "q", repeated: true) == .ignore)
        #expect(decide(.previewWindow, "w", repeated: true) == .ignore)
        #expect(decide(.appButton, "w", repeated: true) == .passThrough)
    }
}
