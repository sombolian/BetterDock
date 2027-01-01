import Foundation

/// Tells which apps want attention: a message came in, a long job is done.
///
/// macOS announces it to Apple's Dock, and to anyone else who asks. An app that
/// only wants to be noticed is announced for one second, one that insists until
/// it is brought forward. The calls are private. Without them nothing bounces.
final class AttentionWatch {
    /// On the main thread.
    var onChange: (pid_t, Bool) -> Void = { _, _ in }

    private typealias Heard = @convention(block) (UInt32, Double, CFTypeRef?, CFTypeRef?, Int32, UnsafeRawPointer?) -> Void
    private typealias Schedule = @convention(c) (Int32, UnsafeRawPointer?, DispatchQueue, @escaping Heard) -> UnsafeMutableRawPointer?
    private typealias Modify = @convention(c) (UnsafeMutableRawPointer, UInt32, UnsafePointer<UInt32>?, UInt32, UnsafePointer<UInt32>?,
                                               UnsafeRawPointer?, UnsafeRawPointer?) -> Int32
    private typealias CopyItem = @convention(c) (Int32, CFTypeRef, CFString) -> Unmanaged<CFTypeRef>?

    private static let library = dlopen("/System/Library/Frameworks/CoreServices.framework/CoreServices", RTLD_LAZY)
    private static func load<T>(_ name: String, as type: T.Type) -> T? { dlsym(library, name).map { unsafeBitCast($0, to: type) } }
    private static let thisSession: Int32 = -2
    private static let wantsAttentionChanged: UInt32 = 0x233

    private var listening: UnsafeMutableRawPointer?

    func start() {
        guard listening == nil, let schedule = Self.load("_LSScheduleNotificationOnQueueWithBlock", as: Schedule.self),
              let modify = Self.load("_LSModifyNotification", as: Modify.self),
              let copy = Self.load("_LSCopyApplicationInformationItem", as: CopyItem.self),
              let key = Self.load("_kLSPIDKey", as: UnsafePointer<CFString>.self)?.pointee else { return }
        listening = schedule(Self.thisSession, nil, .main) { [weak self] _, _, info, app, _, _ in
            guard let self, let app, let wants = (info as? [String: Any])?["LSWantsAttention"] as? Bool,
                  let pid = copy(Self.thisSession, app, key)?.takeRetainedValue() as? NSNumber else { return }
            self.onChange(pid.int32Value, wants)
        }
        var code = Self.wantsAttentionChanged
        if let listening { _ = modify(listening, 1, &code, 0, nil, nil, nil) }
    }
}
