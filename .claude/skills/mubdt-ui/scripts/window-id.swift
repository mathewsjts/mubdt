// Prints the window number of each on-screen MUBDT window, for `screencapture -l`.
import CoreGraphics

let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
for w in windows where w[kCGWindowOwnerName as String] as? String == "MUBDT" && w[kCGWindowLayer as String] as? Int == 0 {
    print(w[kCGWindowNumber as String]!)
}
