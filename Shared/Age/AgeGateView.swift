//
//  AgeGateView.swift
//  Wind Run
//

import Observation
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
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        let status = AgeCheck.status()
        #if os(iOS)
        let gate = AgeCheck.gate(for: status, setupPending: FirstOpenSetup.isPending())
        #else
        // The watch can't ask Apple, so it waits for the iPhone's answer.
        let gate: AgeCheck.Gate = switch status {
        case .adult, .selfConfirmed: .open
        case .minor: .locked
        case nil: .ask
        }
        #endif
        Group {
            switch gate {
            case .open:
                content
            case .ask, .locked:
                AgeCheckView(isLocked: gate == .locked)
                    .traceScreen(gate == .locked ? "Age: under 18" : "Age: ask")
            }
        }
        #if os(iOS)
        // Someone who confirmed their age themselves is asked Apple once a law applies where they are.
        .task(id: scenePhase == .active) {
            guard scenePhase == .active else { return }
            await AgeCheck.recheckSelfConfirmed()
        }
        #endif
    }
}

#if os(iOS)
/// One ask of Apple, from the age page or the setup page, and what to say when it isn't a yes or a no.
@MainActor
@Observable
final class AgeAsk {
    private(set) var isChecking = false
    /// Apple's answer when it was neither a yes nor a no.
    private(set) var problem: AgeCheck.Answer?
    /// Whether "I'm 18 or Older" shows, because no law where the person is asks Apple to share.
    private(set) var offersSelfConfirm = false

    /// Asks Apple, unless this iPhone already knows. True when the person can go on.
    func confirm(_ request: DeclaredAgeRangeAction) async -> Bool {
        if AgeCheck.status()?.isAdult == true { return true }
        guard !isChecking else { return false }
        isChecking = true
        problem = nil
        offersSelfConfirm = false
        let answer = await AgeCheck.run(request)
        if answer != .adult && answer != .minor {
            problem = answer
            if answer == .declined || answer == .unavailable {
                offersSelfConfirm = AgeCheck.offersSelfConfirm(after: answer, lawApplies: await AgeCheck.lawApplies())
            }
        }
        isChecking = false
        return answer == .adult
    }

    func confirmBySelf() {
        AgeCheck.confirmBySelf()
        problem = nil
        offersSelfConfirm = false
    }

    /// What to say under the age text, if anything.
    var problemText: LocalizedStringKey? {
        switch problem {
        case nil, .adult, .minor: nil
        case .declined:
            offersSelfConfirm
                ? "You chose not to share your age range. You can confirm you're 18 or older yourself instead."
                : "Where you are, Apple has to share your age range before you can use Wind Run. Try again and choose to share."
        case .unavailable:
            offersSelfConfirm
                ? "Apple can't share your age range on this iPhone. You can confirm you're 18 or older yourself instead."
                : "Apple can't share your age range on this iPhone. Check that you're signed in to your Apple Account in Settings, then try again."
        case .failed: "Couldn't reach Apple. Check your connection and try again."
        }
    }
}

/// The age text, problem and "I'm 18 or Older" button, shared by the age page and the setup page.
struct AgeAskFooter: View {
    let ask: AgeAsk
    /// What tapping "I'm 18 or Older" goes on to do, such as the setup page's Continue.
    var then: () -> Void = {}

    var body: some View {
        if let text = ask.problemText {
            VStack(spacing: 10) {
                Text(text)
                    .font(.footnote)
                    .foregroundStyle(.red)
                if ask.offersSelfConfirm {
                    Button {
                        Trace.tap("Age", "I'm 18 or Older")
                        ask.confirmBySelf()
                        then()
                    } label: {
                        Text("I'm 18 or Older")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
            }
        }
    }
}
#endif

/// The page shown instead of the app: asking Apple for the first time, or under 18.
struct AgeCheckView: View {
    let isLocked: Bool

    #if os(iOS)
    @Environment(\.requestAgeRange) private var requestAgeRange
    @State private var ask = AgeAsk()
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
                PromptAcceptButton(title: isLocked ? "Check Again" : "Continue", isAccepting: ask.isChecking) {
                    Trace.tap("Age", isLocked ? "Check Again" : "Continue")
                    // A yes or a no changes the gate. Anything else stays on this page and says why.
                    Task { _ = await ask.confirm(requestAgeRange) }
                }
                .disabled(ask.isChecking)
                .padding(.top, Self.spacing)

                AgeAskFooter(ask: ask)
                    .multilineTextAlignment(.center)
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
