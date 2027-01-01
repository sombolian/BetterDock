import CoreGraphics
import Foundation

/// Tells whether an app is still moving a window to its new size.
///
/// Fill and the tiles are animated by the app itself, which sets the frame anew
/// for every picture until it is done, 0.25 s longer than there is anything to
/// see. Whatever anyone else sets meanwhile is gone with the next step. AppKit
/// marks the window in the window server for exactly that time.
/// Private, so every step may fail. Then no window counts as moving.
enum LiveResize {
    private typealias Query = @convention(c) (Int32, CFArray, Int32) -> Unmanaged<CFTypeRef>?
    private typealias Copy = @convention(c) (CFTypeRef) -> Unmanaged<CFTypeRef>?
    private typealias Advance = @convention(c) (CFTypeRef) -> Bool
    private typealias Tags = @convention(c) (CFTypeRef) -> UInt64
    private static let mark: UInt64 = 1 << 55

    private static let calls: (query: Query, copy: Copy, advance: Advance, tags: Tags)? = {
        guard let library = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
              let query = dlsym(library, "SLSWindowQueryWindows"), let copy = dlsym(library, "SLSWindowQueryResultCopyWindows"),
              let advance = dlsym(library, "SLSWindowIteratorAdvance"), let tags = dlsym(library, "SLSWindowIteratorGetTags") else { return nil }
        return (unsafeBitCast(query, to: Query.self), unsafeBitCast(copy, to: Copy.self),
                unsafeBitCast(advance, to: Advance.self), unsafeBitCast(tags, to: Tags.self))
    }()

    static func isOn(_ window: CGWindowID) -> Bool {
        guard let calls, SystemCalls.connection != 0,
              let result = calls.query(SystemCalls.connection, [NSNumber(value: window)] as CFArray, 1)?.takeRetainedValue(),
              let windows = calls.copy(result)?.takeRetainedValue(), calls.advance(windows) else { return false }
        return calls.tags(windows) & mark != 0
    }
}
