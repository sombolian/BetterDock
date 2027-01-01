#if DEBUG
import AppKit

/// Invented contents for tests and pictures. Set by the program that draws them,
/// never by the app: nothing of the user's gets into a picture.
enum TaskbarSamples {
    static var now: Date?
    static var status: TrayStatus?
    static var person: StartPerson?
    static var recentFiles: [RecentFile]?
    static var apps: [FolderItem]?
    static var trayApps: [TrayApp]?
}
#endif
