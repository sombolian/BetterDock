import AppKit

/// Talks to Music and Spotify in the vocabulary of their scripting dictionaries.
/// Blocks until the player answers: never call it on the main thread.
struct PlayerLink {
    enum Command: String { case toggle = "PlPs", play = "Play", pause = "Paus", next = "Next", previous = "Prev" }
    enum Permission { case granted, denied, unasked, gone }
    enum Failure: Error { case noAnswer }

    var player: Player
    var target: NSAppleEventDescriptor

    /// Tests put a player of their own there, so that none of them ever touches the user's music.
    static var address: (Player) -> NSAppleEventDescriptor? = { $0.pid.map(NSAppleEventDescriptor.init(processIdentifier:)) }

    init?(_ player: Player) {
        guard let target = Self.address(player) else { return nil }
        self.init(player: player, target: target)
    }

    init(player: Player, target: NSAppleEventDescriptor) {
        self.player = player
        self.target = target
    }

    /// - asking: lets macOS show its question. Only when the user pressed something.
    func permission(asking: Bool) -> Permission {
        guard let address = target.aeDesc else { return .gone }
        return switch AEDeterminePermissionToAutomateTarget(address, typeWildCard, typeWildCard, asking) {
        case noErr: .granted
        case OSStatus(errAEEventNotPermitted): .denied
        case OSStatus(errAEEventWouldRequireUserConsent): .unasked
        default: .gone
        }
    }

    func send(_ command: Command) throws {
        // Music goes back to the start of a track first, like its own button.
        let code = player == .music && command == .previous ? "Back" : command.rawValue
        _ = try ask(event: player == .music ? "hook" : "spfy", code, nil)
    }

    /// Goes to another place in the song, in seconds.
    func seek(to position: TimeInterval) throws {
        let message = NSAppleEventDescriptor(eventClass: Self.code("core"), eventID: Self.code("setd"), targetDescriptor: target,
                                             returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        message.setParam(Self.property("pPos"), forKeyword: keyDirectObject)
        message.setParam(NSAppleEventDescriptor(double: position), forKeyword: AEKeyword(keyAEData))
        _ = try message.sendEvent(options: [.waitForReply, .neverInteract], timeout: 3)
    }

    func playback() throws -> Playback? {
        let state = try get("pPlS").enumCodeValue
        guard state == Self.code("kPSP") || state == Self.code("kPSp") else { return nil }
        let track = Self.property("pTrk")
        let length = try? get("pDur", of: track).doubleValue
        return Playback(player: player, track: Track(
            title: try get("pnam", of: track).stringValue ?? "", artist: (try? get("pArt", of: track).stringValue) ?? "",
            album: (try? get("pAlb", of: track).stringValue) ?? "",
            // Spotify says milliseconds here, whatever its dictionary claims.
            length: length.flatMap { $0 > 0 ? (player == .spotify ? $0 / 1000 : $0) : nil }),
            isPlaying: state == Self.code("kPSP"), position: (try? get("pPos"))?.doubleValue, asOf: Date())
    }

    /// Music hands over the picture itself.
    func artwork() -> Data? {
        let first = Self.specifier(want: "cArt", form: "indx", select: NSAppleEventDescriptor(int32: 1), from: Self.property("pTrk"))
        guard let picture = try? get("pRaw", of: first), picture.descriptorType != Self.code("msng") else { return nil }
        return picture.data
    }

    /// Spotify only says where its picture is.
    func artworkAddress() -> URL? {
        (try? get("aUrl", of: Self.property("pTrk")).stringValue).flatMap(URL.init(string:))
    }

    // MARK: Events

    private func get(_ property: String, of owner: NSAppleEventDescriptor? = nil) throws -> NSAppleEventDescriptor {
        try ask(event: "core", "getd", Self.property(property, of: owner))
    }

    private func ask(event: String, _ code: String, _ object: NSAppleEventDescriptor?) throws -> NSAppleEventDescriptor {
        let message = NSAppleEventDescriptor(eventClass: Self.code(event), eventID: Self.code(code), targetDescriptor: target,
                                             returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        if let object { message.setParam(object, forKeyword: keyDirectObject) }
        let reply = try message.sendEvent(options: [.waitForReply, .neverInteract], timeout: 3)
        if let error = reply.paramDescriptor(forKeyword: keyErrorNumber), error.int32Value != 0 { throw Failure.noAnswer }
        guard object != nil else { return reply }
        guard let answer = reply.paramDescriptor(forKeyword: keyDirectObject) else { throw Failure.noAnswer }
        return answer
    }

    static func property(_ name: String, of owner: NSAppleEventDescriptor? = nil) -> NSAppleEventDescriptor {
        specifier(want: "prop", form: "prop", select: NSAppleEventDescriptor(typeCode: code(name)), from: owner)
    }

    private static func specifier(want: String, form: String, select: NSAppleEventDescriptor, from owner: NSAppleEventDescriptor?) -> NSAppleEventDescriptor {
        let record = NSAppleEventDescriptor.record()
        record.setDescriptor(NSAppleEventDescriptor(typeCode: code(want)), forKeyword: AEKeyword(keyAEDesiredClass))
        record.setDescriptor(NSAppleEventDescriptor(enumCode: code(form)), forKeyword: AEKeyword(keyAEKeyForm))
        record.setDescriptor(select, forKeyword: AEKeyword(keyAEKeyData))
        record.setDescriptor(owner ?? .null(), forKeyword: AEKeyword(keyAEContainer))
        return record.coerce(toDescriptorType: DescType(typeObjectSpecifier)) ?? record
    }

    static func code(_ text: String) -> FourCharCode { text.utf8.reduce(0) { $0 << 8 | FourCharCode($1) } }
}
