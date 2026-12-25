import SwiftUI

// Material style look: tonal colors, cards, filled buttons and outlined fields

extension Color {
    private init(light: UInt32, dark: UInt32) {
        func ui(_ hex: UInt32) -> UIColor {
            UIColor(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
        }
        self.init(uiColor: UIColor { ui($0.userInterfaceStyle == .dark ? dark : light) })
    }

    static let brand = Color(light: 0x24613A, dark: 0x9CD6A5)
    static let onBrand = Color(light: 0xFFFFFF, dark: 0x00391A)
    static let brandSoft = Color(light: 0xCDEFD2, dark: 0x1C5129)
    static let onBrandSoft = Color(light: 0x00210B, dark: 0xCDEFD2)
    static let page = Color(light: 0xF3F7F1, dark: 0x10140F)
    static let card = Color(light: 0xFFFFFF, dark: 0x1E241D)
    static let ink = Color(light: 0x181D17, dark: 0xE8EDE4)
    static let inkSoft = Color(light: 0x424940, dark: 0xC2C9BD)
    static let line = Color(light: 0x727970, dark: 0x8C9389)
    static let problem = Color(light: 0xA31515, dark: 0xFFB4AB)
}

struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                // The shadow goes on the shape only, so text stays crisp
                RoundedRectangle(cornerRadius: 16).fill(Color.card)
                    .shadow(color: .black.opacity(0.08), radius: 3, y: 1)
            }
    }
}

// Every screen body goes in this
struct Page<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) { content }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.page.ignoresSafeArea())
        .foregroundStyle(Color.ink)
    }
}

struct Title: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.title2.bold()).fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

struct Note: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.subheadline).foregroundStyle(Color.inkSoft)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct FilledButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).multilineTextAlignment(.center)
            .foregroundStyle(Color.onBrand)
            .padding(.horizontal, 24).padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Color.brand, in: .rect(cornerRadius: 26))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct TonalButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).multilineTextAlignment(.center)
            .foregroundStyle(Color.onBrandSoft)
            .padding(.horizontal, 24).padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Color.brandSoft, in: .rect(cornerRadius: 26))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct Field: View {
    let label: String
    var unit = ""
    @Binding var text: String
    var keyboard = UIKeyboardType.decimalPad
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.subheadline.weight(.medium)).foregroundStyle(Color.inkSoft)
                .accessibilityHidden(true)
            HStack {
                TextField("", text: $text)
                    .keyboardType(keyboard)
                    .focused($focused)
                    .accessibilityLabel(unit.isEmpty ? label : "\(label), \(unit)")
                    .frame(minHeight: 52)
                if !unit.isEmpty {
                    Text(unit).foregroundStyle(Color.inkSoft).accessibilityHidden(true)
                }
            }
            .padding(.horizontal, 14)
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(focused ? Color.brand : Color.line, lineWidth: focused ? 2 : 1)
            }
            .contentShape(.rect)
            .onTapGesture { focused = true }
        }
    }
}

// One row of a radio or checkbox list
struct ChoiceRow: View {
    let title: String
    var detail = ""
    let selected: Bool
    var multiple = false
    let action: () -> Void

    private var icon: String {
        if multiple { return selected ? "checkmark.square.fill" : "square" }
        return selected ? "largecircle.fill.circle" : "circle"
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.title3)
                    .foregroundStyle(selected ? Color.brand : Color.line)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(Color.ink)
                    if !detail.isEmpty { Note(detail) }
                }
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.leading)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

struct YesNo: View {
    let id: String
    let question: String
    @Binding var answer: Bool?

    var body: some View {
        HStack(spacing: 12) {
            pill("Yes", true)
            pill("No", false)
        }
    }

    private func pill(_ title: String, _ value: Bool) -> some View {
        let on = answer == value
        return Button { answer = value } label: {
            Text(title).font(.body.weight(.medium))
                .foregroundStyle(on ? Color.onBrand : Color.ink)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(on ? Color.brand : .clear, in: .capsule)
                .overlay { Capsule().strokeBorder(on ? Color.brand : Color.line) }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(title). \(question)")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("\(id)-\(title.lowercased())")
    }
}
