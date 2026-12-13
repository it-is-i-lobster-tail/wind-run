//
//  AgeGateView.swift
//  Wind Run
//

import SwiftUI
#if os(iOS)
import DeclaredAgeRange
#endif

extension View {
    /// Shows the app once the age check lets the person in, following `AgeCheck`'s steps, and a closed page
    /// in its place when it doesn't.
    func gatedByAge() -> some View {
        modifier(AgeGate())
    }
}

#if os(iOS)
private struct AgeGate: ViewModifier {
    @State private var gate = AgeGate.initialGate

    /// A pass opens at once. "Not needed" last launch opens at once too, while this launch checks again; with
    /// nothing kept, the app waits for the law check, at most its timeout.
    private static var initialGate: AgeCheck.Gate {
        #if DEBUG
        if let demo = AgeCheck.Demo.gate { return demo }
        #endif
        return AgeCheck.status() == nil ? .checking : .open
    }

    func body(content: Content) -> some View {
        Group {
            switch gate {
            case .open:
                content
            case .checking:
                // Apple's law check is quick; a blank page for a moment rather than the app that might close.
                Color(.systemBackground)
                    .ignoresSafeArea()
                    .overlay { ProgressView() }
            case .asking, .minor, .notShared:
                AgeCheckView(gate: $gate)
            }
        }
        // Once per launch: the next launch checks again unless the person passed.
        .task {
            #if DEBUG
            if AgeCheck.Demo.gate != nil { return }
            #endif
            guard AgeCheck.status() != .adult else { return }
            if AgeCheck.mustAsk(lawApplies: await AgeCheck.lawApplies()) {
                AgeCheck.clearNotRequired()
                gate = .asking
            } else {
                AgeCheck.markNotRequired()
                gate = .open
            }
        }
        .onChange(of: gate) { _, gate in
            Trace.log(.screen, "Age gate", ["gate": String(describing: gate)])
        }
    }
}
#else
private struct AgeGate: ViewModifier {
    /// Read so the gate follows the iPhone's answer as it arrives.
    @AppStorage(AgeCheck.storageKey) private var stored: String?

    func body(content: Content) -> some View {
        // The watch can't ask Apple, so it follows the iPhone: a pass or "not needed" opens it.
        if AgeCheck.status() != nil {
            content
        } else {
            AgeCheckView()
                .traceScreen("Age: waiting for iPhone")
                .task {
                    // Keeps asking the iPhone while this shows, such as on a newly paired watch the iPhone
                    // hasn't sent anything to yet. The iPhone needn't be open: asking wakes it.
                    while !Task.isCancelled, AgeCheck.status() == nil {
                        SettingsSync.shared.askForSettingsIfWaiting()
                        try? await Task.sleep(for: .seconds(10))
                    }
                }
        }
    }
}
#endif

/// The page in place of the app: Apple's sheet on its way, under 18, or not shared.
struct AgeCheckView: View {
    #if os(iOS)
    @Binding var gate: AgeCheck.Gate
    @Environment(\.requestAgeRange) private var requestAgeRange
    #endif

    var body: some View {
        ScrollView {
            VStack(spacing: Self.spacing) {
                Image(systemName: iconName)
                    .font(Self.iconFont)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)

                Text("Wind Run Is for Adults")
                    .font(Self.titleFont)
                    .multilineTextAlignment(.center)

                Text(message)
                    .font(Self.messageFont)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)

                #if os(iOS)
                switch gate {
                case .notShared:
                    Text(Self.privacyLine)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    PromptAcceptButton(title: "Try Again", isAccepting: false) {
                        Trace.tap("Age", "Try Again")
                        gate = .asking
                    }
                    .padding(.top, Self.spacing)
                case .asking:
                    ProgressView()
                        .padding(.top, Self.spacing)
                default:
                    // Under 18: no button.
                    EmptyView()
                }
                #endif
            }
            .padding(Self.padding)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        // In the middle of the screen when it fits, from the top when the text is large.
        .defaultScrollAnchor(.center, for: .alignment)
        #if os(iOS)
        // Apple's sheet comes up by itself, and again after Try Again.
        .task(id: gate) {
            guard gate == .asking else { return }
            #if DEBUG
            if AgeCheck.Demo.gate != nil { return }
            #endif
            gate = AgeCheck.gate(after: await AgeCheck.run(requestAgeRange))
        }
        .traceScreen("Age")
        #endif
    }

    private var message: LocalizedStringKey {
        #if os(iOS)
        switch gate {
        case .minor: "You must be 18 or older to use Wind Run."
        case .notShared: "Where you live, the law asks Apple to confirm that you're 18 or older before you can use Wind Run. Share your age range with Apple to continue."
        default: "Apple asks whether to share your age range with Wind Run."
        }
        #else
        "Open Wind Run on your iPhone to confirm you're 18 or older."
        #endif
    }

    /// Under 18 or not shared: a lock rather than a tick.
    private var iconName: String {
        #if os(iOS)
        if gate == .minor || gate == .notShared { return "lock.fill" }
        #endif
        return "person.crop.circle.badge.checkmark"
    }

    #if os(iOS)
    private static let privacyLine: LocalizedStringKey = "Wind Run only learns whether you're 18 or older, never your age or where you are, and keeps that on this iPhone. It's never sent to the developer or anyone else. See Wind Run's Terms and Privacy Policy."
    #endif

    #if os(watchOS)
    private static let spacing: CGFloat = 6
    private static let padding: CGFloat = 4
    private static let iconFont = Font.title2
    private static let titleFont = Font.headline
    private static let messageFont = Font.footnote
    #else
    private static let spacing: CGFloat = 12
    private static let padding: CGFloat = 24
    private static let iconFont = Font.system(size: 44)
    private static let titleFont = Font.title2.weight(.semibold)
    private static let messageFont = Font.body
    #endif
}

#if os(iOS)
#Preview("Under 18") {
    AgeCheckView(gate: .constant(.minor))
}

#Preview("Not shared") {
    AgeCheckView(gate: .constant(.notShared))
}
#else
#Preview("Waiting for iPhone") {
    AgeCheckView()
}
#endif
