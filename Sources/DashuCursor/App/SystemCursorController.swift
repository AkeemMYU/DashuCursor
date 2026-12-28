import Foundation
import CoreGraphics
import AppKit

/// Safely manages optional experimental system cursor hiding with guaranteed restoration on pause/exit.
@MainActor
public final class SystemCursorController {
    private var isHidden = false

    private typealias CGSMainConnectionIDFunc = @convention(c) () -> UInt32
    private typealias CGSSetConnectionPropertyFunc = @convention(c) (UInt32, UInt32, CFString, CFTypeRef) -> Int32

    public init() {}

    public func setSystemCursorHidden(_ hidden: Bool) {
        if hidden == isHidden { return }

        if hidden {
            enableBackgroundCursorControl()
            let err = CGDisplayHideCursor(CGMainDisplayID())
            if err == .success {
                isHidden = true
            }
        } else {
            restore()
        }
    }

    public func restore() {
        guard isHidden else { return }
        CGDisplayShowCursor(CGMainDisplayID())
        isHidden = false
    }

    private func enableBackgroundCursorControl() {
        guard let handle = dlopen("/System/Library/Frameworks/ApplicationServices.framework/ApplicationServices", RTLD_LAZY) else {
            return
        }
        defer { dlclose(handle) }

        guard let mainConnSym = dlsym(handle, "CGSMainConnectionID"),
              let setPropSym = dlsym(handle, "CGSSetConnectionProperty") else {
            return
        }

        let mainConn = unsafeBitCast(mainConnSym, to: CGSMainConnectionIDFunc.self)
        let setProp = unsafeBitCast(setPropSym, to: CGSSetConnectionPropertyFunc.self)
        let cid = mainConn()
        _ = setProp(cid, cid, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
    }
}
