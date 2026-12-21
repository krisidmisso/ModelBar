import AppKit
import Testing
@testable import ModelBar

@Suite("ModelBarIcon")
struct ModelBarIconTests {
    @Test("Template icon asset loads from the app bundle")
    @MainActor
    func templateIconAssetLoads() {
        let image = NSImage(named: "ModelBarIcon")
        #expect(image != nil)
        #expect(image?.isTemplate == true)
    }

    @Test("Menu bar icon asset loads at the status item point size")
    @MainActor
    func menuBarIconAssetLoadsAtExpectedSize() {
        let image = NSImage(named: "ModelBarMenuBarIcon")
        #expect(image != nil)
        #expect(image?.isTemplate == true)
        #expect(image?.size == NSSize(width: 17, height: 17))
    }
}
