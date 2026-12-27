import SwiftUI

/// Who made the app and where to find more.
enum Author {
    static let name = "Łukasz Zychal"
    static let website = URL(string: "https://lukaszzychal.dev/pl/")!
    static let linkedIn = URL(string: "https://www.linkedin.com/in/lukaszzychal/")!
    static let repository = URL(string: "https://github.com/lukaszzychal/system-vitals")!
    static let license = URL(string: "https://github.com/lukaszzychal/system-vitals/blob/main/LICENSE")!
}

/// One row: the panel already fills the height of a laptop screen.
struct AboutSection: View {
    var body: some View {
        HStack(spacing: 6) {
            Text("Autor: \(Author.name)").font(.callout.weight(.semibold)).fixedSize()
            Spacer(minLength: 4)
            LinkButton(title: "Strona", hint: "Strona autora", url: Author.website)
            LinkButton(title: "LinkedIn", hint: "LinkedIn autora", url: Author.linkedIn)
            LinkButton(title: "Kod", hint: "Kod źródłowy", url: Author.repository)
        }
    }
}

struct VersionLink: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        Button("\(version) · GPL-3.0") { openURL(Author.license) }
            .buttonStyle(.plain)
            .font(.caption)
            .help("Wersja i licencja: \(Author.license.absoluteString)")
            .accessibilityLabel("Wersja \(version), licencja GPL-3.0")
            .accessibilityAddTraits(.isLink)
    }
}

/// A button, not a blue link: link blue on the grey panel is hard to read.
private struct LinkButton: View {
    let title: String
    let hint: String
    let url: URL
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button {
            openURL(url)
        } label: {
            Text(title).foregroundStyle(.primary).fixedSize()
        }
        .help("\(hint): \(url.absoluteString)")
        .accessibilityLabel(hint)
        .accessibilityAddTraits(.isLink)
    }
}
