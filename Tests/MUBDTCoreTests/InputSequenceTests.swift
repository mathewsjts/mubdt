import CoreGraphics
import Foundation
import Testing
@testable import MUBDTCore

/// Records steps instead of posting events; pauses really sleep so other threads get a chance to cut in.
private final class RecordingPerformer: @unchecked Sendable {
    private let lock = NSLock()
    private var _steps: [InputStep] = []
    var steps: [InputStep] { lock.withLock { _steps } }

    func perform(_ step: InputStep) {
        lock.withLock { _steps.append(step) }
        if case .pause(let us) = step { usleep(us) }
    }
}

@Test func inputSequencesDoNotInterleave() async {
    let recorder = RecordingPerformer()
    let sequencer = InputSequencer(perform: recorder.perform)
    let click = Input.clickSteps(at: CGPoint(x: 10, y: 20), button: .left, restoreCursor: true)
    let key = Input.keySteps(code: 96, flags: [])

    await withTaskGroup(of: Void.self) { group in
        for i in 0..<6 {
            group.addTask { sequencer.run(i.isMultiple(of: 2) ? click : key) }
        }
    }

    // Every sequence must appear whole: cut the record into consecutive click/key blocks.
    var rest = recorder.steps[...]
    var blocks = 0
    while !rest.isEmpty {
        let block = rest.starts(with: click) ? click : key
        #expect(rest.starts(with: block), "sequência intercalada em \(rest.prefix(4))")
        guard rest.starts(with: block) else { break }
        rest = rest.dropFirst(block.count)
        blocks += 1
    }
    #expect(blocks == 6)
}

@Test func clickMovesPressesReleasesAndRestoresTheCursor() {
    let p = CGPoint(x: 10, y: 20)
    #expect(Input.clickSteps(at: p, button: .right, restoreCursor: true) == [
        .saveCursor,
        .mouse(.move, .right, p), .pause(25_000),
        .mouse(.down, .right, p), .pause(40_000),
        .mouse(.up, .right, p), .pause(25_000),
        .restoreCursor,
    ])
    #expect(Input.clickSteps(at: p, button: .left, restoreCursor: false) == [
        .mouse(.move, .left, p), .pause(25_000),
        .mouse(.down, .left, p), .pause(40_000),
        .mouse(.up, .left, p),
    ])
}

@Test func keyPressesAndReleasesWithModifiers() {
    #expect(Input.keySteps(code: 15, flags: .maskControl) == [
        .key(15, .maskControl, down: true), .pause(40_000), .key(15, .maskControl, down: false),
    ])
}
