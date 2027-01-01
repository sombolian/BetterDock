import SwiftUI

/// A field that finds a city by name. Asks the weather service only once the
/// user has stopped typing.
struct CitySearch: View {
    var pick: (WeatherPlace) -> Void
    @State private var text = ""
    @State private var results: [WeatherPlace] = []
    @State private var message: String?
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("City", text: $text, prompt: Text("Search for a city"))
                .textFieldStyle(.roundedBorder).controlSize(.large).focused($isFocused)
                .onSubmit { results.first.map(pick) }
            if let message { Text(message).font(.system(size: 12)).foregroundStyle(.secondary).padding(.leading, 6) }
            VStack(spacing: 0) {
                ForEach(results) { place in CityRow(place: place) { pick(place) } }
            }
        }
        .task(id: text) { await search() }
        .onAppear { isFocused = true }
    }

    private func search() async {
        let name = text.trimmingCharacters(in: .whitespaces)
        guard name.count > 1 else { results = []; message = nil; return }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        let found = await WeatherCenter.shared.search(name)
        guard !Task.isCancelled else { return }
        results = found ?? []
        message = found == nil ? "No answer from Open-Meteo.com. Check the internet connection." : results.isEmpty ? "No city found." : nil
    }
}

private struct CityRow: View {
    var place: WeatherPlace
    var pick: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: pick) {
            HStack(spacing: 6) {
                Text(place.name).font(.system(size: 13))
                Text(place.region).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8).frame(height: 28).contentShape(Rectangle())
            .background { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(hovering ? 0.1 : 0)) }
        }
        .buttonStyle(.plain).onHover { hovering = $0 }
    }
}
