//
//  FAQView.swift
//  Wind Run
//

import SwiftUI

// Questions grouped by topic. Tapping a question opens its answer below it.
// A ScrollView rather than a List: a List cell jumps to its new height and re-centers
// the question, so the question can't stay put while the answer opens.
struct FAQView: View {
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: LayoutMetrics.sectionSpacing) {
                    ForEach(FAQ.topics, id: \.self) { topic in
                        FAQSection(topic: topic)
                    }
                }
                .padding()
            }
            #if DEBUG
            // Screenshots can't scroll, so start at the first answer -faqOpen opens.
            .onAppear {
                if let entry = FAQDemo.firstOpened {
                    proxy.scrollTo(entry.question, anchor: .top)
                }
            }
            #endif
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("FAQ")
        .navigationBarTitleDisplayMode(.inline)
        .traceScreen("FAQ")
    }
}

private struct FAQSection: View {
    let topic: FAQ.Topic

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutMetrics.compactSpacing) {
            Text(topic.title)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.horizontal)
                .accessibilityAddTraits(.isHeader)

            VStack(spacing: 0) {
                ForEach(topic.entries, id: \.self) { entry in
                    if entry != topic.entries.first {
                        Divider().padding(.leading)
                    }
                    FAQRow(entry: entry)
                        .id(entry.question)
                }
            }
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: LayoutMetrics.curvedCornerRadius))
        }
    }
}

private struct FAQRow: View {
    let entry: FAQ.Entry

    @State private var isExpanded: Bool

    init(entry: FAQ.Entry) {
        self.entry = entry
        #if DEBUG
        _isExpanded = State(initialValue: FAQDemo.opens(entry))
        #else
        _isExpanded = State(initialValue: false)
        #endif
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                Trace.tap("FAQ", isExpanded ? "Close answer" : "Open answer")
                withAnimation(.timingCurve(0.65, 0, 0.35, 1, duration: 0.45)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack {
                    Text(entry.question)
                        .font(.headline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                }
                .padding()
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(isExpanded ? "Hides the answer" : "Shows the answer")

            // Always laid out and pinned to the top, so the open animates its height
            // down from the question instead of popping in.
            FAQAnswer(entry: entry)
                .padding([.horizontal, .bottom])
                .frame(height: isExpanded ? nil : 0, alignment: .top)
                .clipped()
                .opacity(isExpanded ? 1 : 0)
                .accessibilityHidden(!isExpanded)
        }
    }
}

private struct FAQAnswer: View {
    let entry: FAQ.Entry

    var body: some View {
        VStack(alignment: .leading, spacing: LayoutMetrics.compactSpacing) {
            ForEach(entry.answer, id: \.self) { part in
                switch part {
                case .text(let paragraph):
                    Text(paragraph)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                case .figure(let figure):
                    FAQFigure(figure: figure)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, LayoutMetrics.compactSpacing)
                }
            }

            if !entry.sources.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Sources")
                        .font(.footnote.weight(.semibold))
                    ForEach(entry.sources, id: \.self) { source in
                        Link(destination: source.url) {
                            Text(source.title)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .font(.footnote)
                    }
                }
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

#Preview("FAQ") {
    NavigationStack {
        FAQView()
    }
}
