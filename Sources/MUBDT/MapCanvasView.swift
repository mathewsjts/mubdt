import AppKit
import SwiftUI
import MUBDTCore

/// Camera of the world map (center in tile coordinates, zoom in screen points per tile).
@MainActor
final class MapController: ObservableObject {
    @Published var floor = 7
    @Published var hover: Position?
    @Published var follow = true
    @Published private(set) var zoom: CGFloat = 4

    var center = CGPoint(x: 32369.5, y: 32241.5)
    var store: MapStore?
    weak var view: MapCanvasView?

    static let zoomRange: ClosedRange<CGFloat> = 0.5...32

    func goTo(_ p: Position, zoom newZoom: CGFloat?) {
        center = CGPoint(x: Double(p.x) + 0.5, y: Double(p.y) + 0.5)
        if let newZoom { zoom = newZoom.clamped(to: Self.zoomRange) }
        if floor != p.z { floor = p.z }
        redraw()
    }

    /// Zooms keeping the world point under `anchor` (view coordinates) fixed.
    func zoom(by factor: CGFloat, anchor: CGPoint? = nil) {
        let newZoom = (zoom * factor).clamped(to: Self.zoomRange)
        if let anchor, let view {
            let before = view.world(at: anchor)
            zoom = newZoom
            let after = view.world(at: anchor)
            center.x += before.x - after.x
            center.y += before.y - after.y
        } else {
            zoom = newZoom
        }
        redraw()
    }

    func changeFloor(_ delta: Int) {
        floor = (floor + delta).clamped(to: 0...15)
        redraw()
    }

    func redraw() {
        view?.needsDisplay = true
    }
}

struct MapCanvas: NSViewRepresentable {
    @ObservedObject var state: AppState

    func makeNSView(context: Context) -> MapCanvasView {
        let view = MapCanvasView(state: state)
        state.map.view = view
        return view
    }

    func updateNSView(_ view: MapCanvasView, context: Context) {
        view.needsDisplay = true
    }
}

final class MapCanvasView: NSView {
    private weak var state: AppState?
    private var images: [Int: CGImage] = [:]
    private weak var imagesStore: MapStore?

    private var dragStart: CGPoint?
    private var dragCenter: CGPoint = .zero
    private var draggedWaypoint: UUID?
    private var pressedWaypoint: UUID?
    private var isDragging = false

    init(state: AppState) {
        self.state = state
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    private var map: MapController? { state?.map }

    // MARK: - Coordinates

    /// World coordinate (fractional tiles) under a view point.
    func world(at p: CGPoint) -> CGPoint {
        guard let map else { return .zero }
        return CGPoint(x: map.center.x + (p.x - bounds.midX) / map.zoom, y: map.center.y + (p.y - bounds.midY) / map.zoom)
    }

    func tile(at p: CGPoint) -> Position {
        let w = world(at: p)
        return Position(x: Int(floor(w.x)), y: Int(floor(w.y)), z: map?.floor ?? 7)
    }

    /// View point of a tile's top-left corner.
    func viewPoint(x: Double, y: Double) -> CGPoint {
        guard let map else { return .zero }
        return CGPoint(x: bounds.midX + (x - map.center.x) * map.zoom, y: bounds.midY + (y - map.center.y) * map.zoom)
    }

    func tileCenter(_ p: Position) -> CGPoint {
        viewPoint(x: Double(p.x) + 0.5, y: Double(p.y) + 0.5)
    }

    // MARK: - Drawing

    private func displayImage(for floorMap: FloorMap, store: MapStore) -> CGImage? {
        if imagesStore !== store {
            images.removeAll()
            imagesStore = store
        }
        if let cached = images[floorMap.z] { return cached }
        guard let indexed = floorMap.image,
              let ctx = CGContext(
                  data: nil, width: indexed.width, height: indexed.height, bitsPerComponent: 8, bytesPerRow: 0,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
              )
        else { return nil }
        ctx.draw(indexed, in: CGRect(x: 0, y: 0, width: indexed.width, height: indexed.height))
        let image = ctx.makeImage()
        if images.count > 4 { images.removeAll() }
        images[floorMap.z] = image
        return image
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let state, let map, let ctx = NSGraphicsContext.current?.cgContext else { return }
        NSColor(white: 0.08, alpha: 1).setFill()
        bounds.fill()

        if let store = map.store, let floorMap = store.cached(map.floor), let image = displayImage(for: floorMap, store: store) {
            drawMap(image, floorMap: floorMap, ctx: ctx)
        }
        if map.zoom >= 12 { drawGrid(ctx) }
        drawPath(state, map: map, ctx: ctx)
        drawWaypoints(state, map: map, ctx: ctx)
        drawPlayer(state, map: map, ctx: ctx)
        if let hover = map.hover, hover.z == map.floor, map.zoom >= 4 {
            let o = viewPoint(x: Double(hover.x), y: Double(hover.y))
            NSColor.white.withAlphaComponent(0.8).setStroke()
            let r = NSBezierPath(rect: CGRect(x: o.x, y: o.y, width: map.zoom, height: map.zoom))
            r.lineWidth = 1
            r.stroke()
        }
    }

    private func drawMap(_ image: CGImage, floorMap: FloorMap, ctx: CGContext) {
        // Only the visible part of the floor is drawn.
        let topLeft = world(at: CGPoint(x: bounds.minX, y: bounds.minY))
        let bottomRight = world(at: CGPoint(x: bounds.maxX, y: bounds.maxY))
        let x0 = max(0, Int(floor(topLeft.x)) - floorMap.originX)
        let y0 = max(0, Int(floor(topLeft.y)) - floorMap.originY)
        let x1 = min(floorMap.width, Int(ceil(bottomRight.x)) - floorMap.originX + 1)
        let y1 = min(floorMap.height, Int(ceil(bottomRight.y)) - floorMap.originY + 1)
        guard x1 > x0, y1 > y0, let part = image.cropping(to: CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)) else { return }

        let origin = viewPoint(x: Double(floorMap.originX + x0), y: Double(floorMap.originY + y0))
        let rect = CGRect(x: origin.x, y: origin.y, width: CGFloat(x1 - x0) * map!.zoom, height: CGFloat(y1 - y0) * map!.zoom)
        ctx.saveGState()
        ctx.interpolationQuality = map!.zoom >= 1 ? .none : .medium
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(part, in: CGRect(origin: .zero, size: rect.size))
        ctx.restoreGState()
    }

    private func drawGrid(_ ctx: CGContext) {
        let topLeft = world(at: .zero)
        let bottomRight = world(at: CGPoint(x: bounds.maxX, y: bounds.maxY))
        ctx.setStrokeColor(NSColor.black.withAlphaComponent(0.18).cgColor)
        ctx.setLineWidth(1)
        for x in Int(floor(topLeft.x))...Int(ceil(bottomRight.x)) {
            let p = viewPoint(x: Double(x), y: 0)
            ctx.move(to: CGPoint(x: p.x, y: 0))
            ctx.addLine(to: CGPoint(x: p.x, y: bounds.maxY))
        }
        for y in Int(floor(topLeft.y))...Int(ceil(bottomRight.y)) {
            let p = viewPoint(x: 0, y: Double(y))
            ctx.move(to: CGPoint(x: 0, y: p.y))
            ctx.addLine(to: CGPoint(x: bounds.maxX, y: p.y))
        }
        ctx.strokePath()
    }

    private func drawPath(_ state: AppState, map: MapController, ctx: CGContext) {
        let path = state.status.path.filter { $0.z == map.floor }
        guard path.count > 1 else { return }
        ctx.setStrokeColor(NSColor.systemTeal.withAlphaComponent(0.8).cgColor)
        ctx.setLineWidth(max(1.5, min(4, map.zoom * 0.25)))
        ctx.setLineDash(phase: 0, lengths: [4, 3])
        ctx.addLines(between: path.map(tileCenter))
        ctx.strokePath()
        ctx.setLineDash(phase: 0, lengths: [])

        if let target = state.status.clickTarget, target.z == map.floor {
            let c = tileCenter(target)
            let s = max(4, map.zoom * 0.4)
            ctx.setStrokeColor(NSColor.systemRed.cgColor)
            ctx.setLineWidth(2)
            ctx.move(to: CGPoint(x: c.x - s, y: c.y - s))
            ctx.addLine(to: CGPoint(x: c.x + s, y: c.y + s))
            ctx.move(to: CGPoint(x: c.x - s, y: c.y + s))
            ctx.addLine(to: CGPoint(x: c.x + s, y: c.y - s))
            ctx.strokePath()
        }
    }

    /// Waypoint circles are 20 pt across when zoomed in, smaller when zoomed out.
    private var waypointRadius: CGFloat {
        max(5, min((map?.zoom ?? 4) * 0.45, 10))
    }

    private func drawWaypoints(_ state: AppState, map: MapController, ctx: CGContext) {
        let waypoints = state.script.waypoints
        guard !waypoints.isEmpty else { return }

        // Route: white over a dark casing; dashed where it goes to another floor.
        let pairs = Array(zip(waypoints, waypoints.dropFirst())) + (state.script.loop && waypoints.count > 2 ? [(waypoints.last!, waypoints.first!)] : [])
        for (a, b) in pairs {
            let here = [a, b].filter { $0.position.z == map.floor }.count
            guard here == 2 || (here == 1 && abs(a.position.z - b.position.z) == 1) else { continue }
            let dash: [CGFloat] = here == 2 ? [] : [5, 5]
            for (color, width) in [(NSColor.black.withAlphaComponent(0.45), 5.0), (NSColor.white, 2.5)] {
                ctx.setStrokeColor(color.cgColor)
                ctx.setLineWidth(width)
                ctx.setLineDash(phase: 0, lengths: dash)
                ctx.move(to: tileCenter(a.position))
                ctx.addLine(to: tileCenter(b.position))
                ctx.strokePath()
            }
        }
        ctx.setLineDash(phase: 0, lengths: [])

        let r = waypointRadius
        let font = NSFont.systemFont(ofSize: max(8, r * 1.05), weight: .bold)
        let current = state.currentWaypointIndex
        for (i, wp) in waypoints.enumerated() {
            let dz = wp.position.z - map.floor
            guard abs(dz) <= 1 else { continue }
            let c = tileCenter(wp.position)
            guard bounds.insetBy(dx: -20, dy: -20).contains(c) else { continue }
            let circle = CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)
            ctx.saveGState()
            // Waypoints on the floor above or below, faded.
            if dz != 0 { ctx.setAlpha(0.5) }
            ctx.setShadow(offset: CGSize(width: 0, height: 1), blur: 2, color: NSColor.black.withAlphaComponent(0.4).cgColor)
            ctx.setFillColor(wp.kind.nsColor.cgColor)
            ctx.fillEllipse(in: circle)
            ctx.setShadow(offset: .zero, blur: 0, color: nil)
            ctx.setStrokeColor(NSColor.white.cgColor)
            ctx.setLineWidth(2)
            ctx.strokeEllipse(in: circle.insetBy(dx: 1, dy: 1))
            let ring: NSColor? = wp.id == state.selection ? .controlAccentColor : i == current ? .systemGreen : nil
            if let ring {
                ctx.setStrokeColor(ring.cgColor)
                ctx.setLineWidth(3)
                ctx.strokeEllipse(in: circle.insetBy(dx: -2.5, dy: -2.5))
            }
            if r >= 6 {
                let label = "\(i + 1)" as NSString
                let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: wp.kind.numberNSColor]
                let size = label.size(withAttributes: attrs)
                label.draw(at: CGPoint(x: c.x - size.width / 2, y: c.y - size.height / 2), withAttributes: attrs)
            }
            ctx.restoreGState()
        }
    }

    /// A white dot with a dark outline inside a soft white halo.
    private func drawPlayer(_ state: AppState, map: MapController, ctx: CGContext) {
        guard let p = state.status.position, p.z == map.floor else { return }
        let c = tileCenter(p)
        let halo = CGRect(x: c.x - 13, y: c.y - 13, width: 26, height: 26)
        let dot = CGRect(x: c.x - 6, y: c.y - 6, width: 12, height: 12)
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.35).cgColor)
        ctx.fillEllipse(in: halo)
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fillEllipse(in: dot)
        ctx.setStrokeColor(NSColor(white: 0.11, alpha: 1).cgColor)
        ctx.setLineWidth(2)
        ctx.strokeEllipse(in: dot.insetBy(dx: 1, dy: 1))
    }

    // MARK: - Mouse

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    private func waypoint(at p: CGPoint) -> UUID? {
        guard let state, let map else { return nil }
        let r = max(waypointRadius, 6)
        return state.script.waypoints.last { wp in
            wp.position.z == map.floor && hypot(tileCenter(wp.position).x - p.x, tileCenter(wp.position).y - p.y) <= r
        }?.id
    }

    override func mouseMoved(with event: NSEvent) {
        map?.hover = tile(at: convert(event.locationInWindow, from: nil))
        needsDisplay = true
    }

    override func mouseExited(with event: NSEvent) {
        map?.hover = nil
        needsDisplay = true
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        let p = convert(event.locationInWindow, from: nil)
        dragStart = p
        dragCenter = map?.center ?? .zero
        pressedWaypoint = waypoint(at: p)
        isDragging = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = dragStart, let map else { return }
        let p = convert(event.locationInWindow, from: nil)
        if !isDragging && hypot(p.x - start.x, p.y - start.y) < 3 { return }
        isDragging = true
        if let id = pressedWaypoint {
            draggedWaypoint = id
            state?.moveWaypoint(id, to: tile(at: p))
        } else {
            map.follow = false
            map.center = CGPoint(x: dragCenter.x - (p.x - start.x) / map.zoom, y: dragCenter.y - (p.y - start.y) / map.zoom)
        }
        map.hover = tile(at: p)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            dragStart = nil
            draggedWaypoint = nil
            pressedWaypoint = nil
            isDragging = false
        }
        guard !isDragging, let state else { return }
        let p = convert(event.locationInWindow, from: nil)
        if let id = pressedWaypoint {
            state.selection = id
        } else {
            state.addWaypoint(at: tile(at: p))
        }
        needsDisplay = true
    }

    override func scrollWheel(with event: NSEvent) {
        guard let map else { return }
        let p = convert(event.locationInWindow, from: nil)
        if event.hasPreciseScrollingDeltas && !event.modifierFlags.contains(.command) {
            // Trackpad: two-finger scroll pans, pinch zooms.
            map.follow = false
            map.center.x -= event.scrollingDeltaX / map.zoom
            map.center.y -= event.scrollingDeltaY / map.zoom
            needsDisplay = true
        } else {
            let delta = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY / 50 : event.scrollingDeltaY
            guard delta != 0 else { return }
            map.zoom(by: delta > 0 ? 1.25 : 0.8, anchor: p)
        }
    }

    override func magnify(with event: NSEvent) {
        map?.zoom(by: 1 + event.magnification, anchor: convert(event.locationInWindow, from: nil))
    }

    override func keyDown(with event: NSEvent) {
        guard let map else { return }
        switch event.charactersIgnoringModifiers {
        case "+", "=": map.zoom(by: 1.5)
        case "-": map.zoom(by: 1 / 1.5)
        case ",", "<": map.changeFloor(-1)
        case ".", ">": map.changeFloor(1)
        default:
            if event.keyCode == 51 || event.keyCode == 117, let id = state?.selection {
                state?.deleteWaypoint(id)
            } else if event.keyCode == 116 {
                map.changeFloor(-1)
            } else if event.keyCode == 121 {
                map.changeFloor(1)
            } else {
                super.keyDown(with: event)
            }
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        guard let state else { return nil }
        let p = convert(event.locationInWindow, from: nil)
        let tile = tile(at: p)
        let menu = NSMenu()
        if let id = waypoint(at: p) {
            state.selection = id
            let kinds = NSMenu()
            for kind in WaypointKind.allCases {
                let item = kinds.addAction(kind.label) { state.setKind(kind, for: id) }
                item.state = state.script.waypoints.first { $0.id == id }?.kind == kind ? .on : .off
            }
            menu.addItem(withTitle: "Mudar tipo", action: nil, keyEquivalent: "").submenu = kinds
        } else {
            for kind in WaypointKind.allCases {
                menu.addAction("Adicionar \(kind.label.lowercased()) aqui") {
                    let previous = state.newWaypointKind
                    state.newWaypointKind = kind
                    state.addWaypoint(at: tile)
                    state.newWaypointKind = previous
                }
            }
        }
        menu.addItem(.separator())
        menu.addAction("Estou aqui (definir posição do personagem)") { state.setPlayerPosition(tile) }
        menu.addAction("Copiar coordenadas \(tile)") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString("\(tile.x),\(tile.y),\(tile.z)", forType: .string)
        }
        menu.addAction("Abrir no tibiamaps.io") { NSWorkspace.shared.open(tile.tibiaMapsURL) }
        if let id = waypoint(at: p) {
            menu.addItem(.separator())
            let remove = menu.addAction("Remover") { state.deleteWaypoint(id) }
            remove.keyEquivalent = "\u{8}"
            remove.keyEquivalentModifierMask = []
        }
        return menu
    }
}

private final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: "")
        target = self
    }

    required init(coder: NSCoder) { fatalError() }

    @objc private func run() { handler() }
}

private extension NSMenu {
    @discardableResult
    func addAction(_ title: String, handler: @escaping () -> Void) -> NSMenuItem {
        let item = ClosureMenuItem(title: title, handler: handler)
        addItem(item)
        return item
    }
}

extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
