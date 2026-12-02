import SwiftUI

enum Formatters {
    static func usd(_ val: Double, decimals: Int = 0) -> String {
        let sign = val < 0 ? "-" : ""
        let absVal = abs(val)
        return String(format: "%@$%.*f", sign, decimals, absVal)
            .replacingOccurrences(of: "(?<=\\d)(?=(\\d{3})+(?!\\d))", with: ",", options: .regularExpression)
    }

    static func int(_ val: Int) -> String {
        NumberFormatter.localizedString(from: NSNumber(value: val), number: .decimal)
    }
}

/// Copilot Money inspired Light Mode color & surface palette:
/// Crisp cool off-white canvas (#F4F6F9), pure white grouped cards (#FFFFFF) with subtle shadow,
/// deep slate-ink typography, SF Pro Rounded tabular numbers, and daylight-legible semantic accents.
enum CopilotTheme {
    static let canvas = Color(red: 0.957, green: 0.965, blue: 0.976)        // #F4F6F9
    static let groupBg = Color.white                                        // #FFFFFF
    static let elevatedBg = Color(red: 0.929, green: 0.945, blue: 0.965)    // #EDF1F6
    static let trackBg = Color.black.opacity(0.065)
    static let divider = Color(red: 0.059, green: 0.090, blue: 0.165).opacity(0.07)
    static let primaryText = Color(red: 0.059, green: 0.090, blue: 0.165)   // #0F172A
    static let secondaryText = Color(red: 0.392, green: 0.455, blue: 0.545) // #64748B
    static let tertiaryText = Color(red: 0.580, green: 0.639, blue: 0.722)  // #94A3B8

    static let mint = Color(red: 0.059, green: 0.620, blue: 0.365)          // #0F9E5D (crisp on white)
    static let amber = Color(red: 0.851, green: 0.467, blue: 0.024)         // #D97706
    static let sky = Color(red: 0.090, green: 0.451, blue: 0.949)           // #1773F2
    static let coral = Color(red: 0.882, green: 0.220, blue: 0.298)         // #E1384C
    static let lavender = Color(red: 0.486, green: 0.227, blue: 0.929)      // #7C3AED
}

/// Copilot-style light grouped container with 18pt continuous corners and soft elevation.
struct CopilotGroup<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            content
        }
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(CopilotTheme.groupBg)
                .shadow(color: Color.black.opacity(0.035), radius: 8, x: 0, y: 2)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.black.opacity(0.04), lineWidth: 0.8)
        )
    }
}

/// Copilot-style uppercase section header with right-aligned summary figure.
struct CopilotSectionHeader: View {
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title.uppercased())
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .tracking(0.7)
                .foregroundStyle(CopilotTheme.secondaryText)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(CopilotTheme.secondaryText)
            }
        }
        .padding(.horizontal, 4)
    }
}

/// Copilot-style soft tinted category capsule pill.
struct CategoryPill: View {
    let label: String
    let icon: String
    let tint: Color

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
            Text(label)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(tint.opacity(0.11), in: Capsule())
    }
}

/// Subtle mini card chip (clean issuer dot + short name).
struct MiniCardTag: View {
    let card: UserCard

    private var dotColor: Color {
        switch card.theme {
        case .amexGold: return Color(red: 0.82, green: 0.56, blue: 0.10)
        case .ventureX: return CopilotTheme.sky
        case .sapphire, .sapphireDark: return Color(red: 0.16, green: 0.40, blue: 0.88)
        case .citiStrata: return CopilotTheme.mint
        case .primeVisa: return Color(red: 0.14, green: 0.54, blue: 0.82)
        case .discover: return CopilotTheme.amber
        case .wfRed: return CopilotTheme.coral
        default: return CopilotTheme.secondaryText
        }
    }

    static func shortLabel(for name: String) -> String {
        name
            .replacingOccurrences(of: "American Express® ", with: "Amex ")
            .replacingOccurrences(of: "Capital One ", with: "")
            .replacingOccurrences(of: "Chase ", with: "")
            .replacingOccurrences(of: " Card", with: "")
            .replacingOccurrences(of: "®", with: "")
    }

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(dotColor)
                .frame(width: 6, height: 6)
            Text(Self.shortLabel(for: card.nickname))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(CopilotTheme.secondaryText)
            if !card.last4.isEmpty && card.last4 != "APPL" {
                Text("••\(card.last4)")
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundStyle(CopilotTheme.tertiaryText)
            }
        }
    }
}

/// Micro horizontal progress bar used on the right side of Copilot rows.
struct MicroProgressBar: View {
    let progress: Double
    let tint: Color
    var width: CGFloat = 54

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(CopilotTheme.trackBg)
                Capsule()
                    .fill(tint)
                    .frame(width: max(0, min(geo.size.width, geo.size.width * progress)))
            }
        }
        .frame(width: width, height: 5)
    }
}

/// Interactive circular check ring for 1-tap perk completion.
struct CheckRingButton: View {
    let isChecked: Bool
    let progress: Double
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .stroke(isChecked ? tint : Color.black.opacity(0.16), lineWidth: 1.8)
                    .frame(width: 24, height: 24)

                if isChecked {
                    Circle()
                        .fill(tint)
                        .frame(width: 24, height: 24)
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.white)
                } else if progress > 0 {
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 24, height: 24)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
