import CoreGraphics
import Foundation
import Testing
@testable import MUBDTCore

/// Top strip of a real client window (Retina) with the HP and Mana bars.
func fixture(_ name: String) throws -> CGImage {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "png", subdirectory: "Fixtures"))
    return try #require(loadCGImage(url: url))
}
