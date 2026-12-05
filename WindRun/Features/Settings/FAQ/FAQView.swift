//
//  FAQView.swift
//  Wind Run
//

import SwiftUI

// Questions grouped by topic. Tapping a question opens its answer below it.
// A ScrollView rather than a List: a List cell jumps to its new height and re-centers
// the question, so the question can't stay put while the answer opens.
struct FAQView: View {
    @State private var query = ""
    @State private var searchResult: (query: String, questions: Set<String>)?
    /// The question a Settings search result opened, shown open and scrolled to.
    private let opening: String?

    init(opening question: String? = nil) {
        opening = question
    }

    private var searchText: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var topics: [FAQ.Topic] {
        guard !searchText.isEmpty else { return FAQ.topics }
        guard let searchResult, searchResult.query == searchText else { return [] }
        return FAQ.topics.compactMap { topic in
            let entries = topic.entries.filter { searchResult.questions.contains($0.question) }
            return entries.isEmpty ? nil : FAQ.Topic(title: topic.title, entries: entries)
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: LayoutMetrics.sectionSpacing) {
                    if !searchText.isEmpty && topics.isEmpty {
                        if searchResult?.query == searchText {
                            ContentUnavailableView.search(text: searchText)
                        } else {
                            ProgressView("Searching FAQ…").frame(maxWidth: .infinity)
                        }
                    }
                    ForEach(topics, id: \.title) { topic in
                        FAQSection(topic: topic, opening: opening)
                    }
                }
                .id(query)
                .padding()
            }
            .onAppear {
                if let opening {
                    proxy.scrollTo(opening, anchor: .top)
                }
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
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search FAQ")
        .task(id: searchText) {
            let text = searchText
            guard !text.isEmpty else { searchResult = nil; return }
            do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
            let matches = await FAQSearch.shared.questions(for: text)
            guard !Task.isCancelled else { return }
            searchResult = (text, Set(matches))
        }
        .traceScreen("FAQ")
    }
}

private struct FAQSection: View {
    let topic: FAQ.Topic
    let opening: String?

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
                    FAQRow(entry: entry, opens: entry.question == opening)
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

    init(entry: FAQ.Entry, opens: Bool = false) {
        self.entry = entry
        #if DEBUG
        _isExpanded = State(initialValue: opens || FAQDemo.opens(entry))
        #else
        _isExpanded = State(initialValue: opens)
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

            if isExpanded {
                FAQAnswer(entry: entry)
                    .padding([.horizontal, .bottom])
            }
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
                    case .image(let screenshot):
                    FAQScreenshotView(screenshot: screenshot)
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

/// A screenshot from the app with the control circled, and what's circled under it. A missing image shows
/// nothing, so a renamed asset can't leave a blank box (FAQTests checks every one is there).
private struct FAQScreenshotView: View {
    let screenshot: FAQ.Screenshot

    var body: some View {
        if let image = UIImage(named: screenshot.assetName) {
            VStack(spacing: 6) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 340, maxHeight: 380)
                    .clipShape(.rect(cornerRadius: LayoutMetrics.curvedCornerRadius))
                    .overlay {
                        RoundedRectangle(cornerRadius: LayoutMetrics.curvedCornerRadius)
                            .strokeBorder(.separator)
                    }
                    .accessibilityLabel(Text("Screenshot: \(screenshot.caption)"))
                    .accessibilityAddTraits(.isImage)
                Text(screenshot.caption)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

#Preview("FAQ") {
    NavigationStack {
        FAQView()
    }
}
