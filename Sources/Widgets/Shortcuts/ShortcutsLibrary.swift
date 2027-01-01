import Foundation

/// The user's shortcuts, through macOS's own command line tool.
final class ShortcutsLibrary: ObservableObject {
    static let shared = ShortcutsLibrary()

    /// nil until they were read once.
    @Published private(set) var names: [String]?
    @Published private(set) var running: Set<String> = []
    @Published private(set) var failed: Set<String> = []
    /// macOS did not hand out the list.
    @Published private(set) var isUnreadable = false

    private static let tool = URL(fileURLWithPath: "/usr/bin/shortcuts")

    func load() {
        failed = []
        #if DEBUG
        if let sample = TestSamples.shortcuts { names = sample; return }
        #endif
        Self.call(["list"]) { [weak self] status, output in
            self?.isUnreadable = status != 0
            if status == 0 { self?.names = Self.names(in: output) }
        }
    }

    /// Two shortcuts may share a name. The tool can only run the first of them.
    static func names(in output: String) -> [String] {
        var seen = Set<String>()
        return output.split(separator: "\n").map(String.init).filter { seen.insert($0).inserted }
    }

    func run(_ name: String) {
        guard !running.contains(name) else { return }
        failed.remove(name)
        running.insert(name)
        Self.call(["run", "--", name]) { [weak self] status, _ in
            self?.running.remove(name)
            if status != 0 { self?.failed.insert(name) }
        }
    }

    private static func call(_ arguments: [String], then done: @escaping (Int32, String) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let process = Process(), pipe = Pipe()
            process.executableURL = tool
            process.arguments = arguments
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            process.standardInput = FileHandle.nullDevice
            var status: Int32 = -1, output = Data()
            if (try? process.run()) != nil {
                output = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                status = process.terminationStatus
            }
            DispatchQueue.main.async { done(status, String(decoding: output, as: UTF8.self)) }
        }
    }
}
