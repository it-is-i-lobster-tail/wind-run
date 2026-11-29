//
//  AgeGateView.swift
//  Wind Run
//

import SwiftUI
#if os(iOS)
import DeclaredAgeRange
#endif

extension View {
    /// Shows Wind Run's age page in place of this view until the device knows the person is 18 or older, and
    /// keeps the app closed for someone under 18.
    func gatedByAge() -> some View {
        modifier(AgeGate())
    }
}

private struct AgeGate: ViewModifier {
    /// Read so the gate follows a new answer, including one the watch gets from the iPhone.
    @AppStorage(AgeCheck.storageKey) private var stored: String?

    func body(content: Content) -> some View {
        let status = AgeCheck.status()
        #if os(iOS)
        let gate = AgeCheck.gate(for: status, setupPending: FirstOpenSetup.isPending())
        #else
        // The watch can't ask Apple, so it waits for the iPhone's answer.
        let gate: AgeCheck.Gate = switch status {
        case .adult: .open
        case .minor: .locked
        case nil: .ask
        }
        #endif
        switch gate {
        case .open:
            content
        case .ask, .locked:
            AgeCheckView(isLocked: gate == .locked)
                .traceScreen(gate == .locked ? "Age: under 18" : "Age: ask")
        }
    }
}

/// The page shown instead of the app: asking Apple for the first time, or under 18.
struct AgeCheckView: View {
    let isLocked: Bool

    #if os(iOS)
    @Environment(\.requestAgeRange) private var requestAgeRange
    @State private var isChecking = false
    @State private var problem: AgeCheck.Answer?
    #endif

    var body: some View {
        ScrollView {
            VStack(spacing: Self.spacing) {
                Image(systemName: isLocked ? "lock.fill" : "person.crop.circle.badge.checkmark")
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
                if let problem, let text = AgeCheckView.problemText(problem) {
                    Text(text)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                }

                PromptAcceptButton(title: isLocked ? "Check Again" : "Continue", isAccepting: isChecking) {
                    Trace.tap("Age", isLocked ? "Check Again" : "Continue")
                    Task { await check() }
                }
                .disabled(isChecking)
                .padding(.top, Self.spacing)
                #endif
            }
            .padding(Self.padding)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        // In the middle of the screen when it fits, from the top when the text is large.
        .defaultScrollAnchor(.center, for: .alignment)
    }

    private var message: LocalizedStringKey {
        #if os(iOS)
        isLocked
            ? "Apple shared that you're under 18, so Wind Run can't be used on this iPhone. If that's wrong, update it in Settings → your name → Personal Information → Age Range for Apps, then check again."
            : AgeCheckView.askMessage
        #else
        isLocked
            ? "Wind Run is only for people 18 and older."
            : "Open Wind Run on your iPhone to confirm you're 18 or older."
        #endif
    }

    #if os(iOS)
    /// Also the age line on the first-open setup page.
    static let askMessage: LocalizedStringKey = "Wind Run is only for people 18 and older. Apple asks whether to share your age range. Wind Run only learns whether you're 18 or older, and keeps that on this iPhone."

    private func check() async {
        isChecking = true
        problem = nil
        let answer = await AgeCheck.run(requestAgeRange)
        isChecking = false
        // A yes or a no changes the gate. Anything else stays on this page and says why.
        if answer != .adult && answer != .minor { problem = answer }
    }

    /// What to say when Apple's answer was neither a yes nor a no.
    static func problemText(_ answer: AgeCheck.Answer) -> LocalizedStringKey? {
        switch answer {
        case .adult, .minor: nil
        // Placeholder until the owner picks what declining does (2026-11-29 decision card).
        case .declined: "Wind Run needs to know you're 18 or older before you can use it."
        case .unavailable: "Apple can't share your age range on this iPhone. Check that you're signed in to your Apple Account in Settings."
        case .failed: "Couldn't reach Apple. Check your connection and try again."
        }
    }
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

#Preview("Ask") {
    AgeCheckView(isLocked: false)
}

#Preview("Under 18") {
    AgeCheckView(isLocked: true)
}
