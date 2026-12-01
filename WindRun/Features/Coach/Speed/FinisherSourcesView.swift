//
//  FinisherSourcesView.swift
//  Wind Run
//
//  Where the "how good is that time" comparison gets its numbers, opened from the small info button beside
//  the comparison. The same sources are credited in Settings › FAQ and in the Terms and Conditions.
//

import SwiftUI

/// The sheet listing each published source behind `FinisherPercentiles`, with a link to it.
struct FinisherSourcesView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(FinisherDataSources.summary)
                } footer: {
                    Text("Your birthday and sex are only used for this comparison. They never leave this iPhone.")
                }

                ForEach(FinisherDataSources.all) { source in
                    Section {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(source.name)
                                .font(.headline)
                            Text(source.detail)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                        Link(destination: source.url) {
                            Label("Open Source", systemImage: "arrow.up.right.square")
                        }
                    }
                }

                Section {
                } footer: {
                    Text("Wind Run keeps only the summary tables, never anyone's race result. The comparison is a rough estimate, not a ranking.")
                }
            }
            .navigationTitle("About These Numbers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        Trace.tap("Finisher sources", "Done")
                        dismiss()
                    }
                }
            }
        }
        .traceScreen("Finisher sources")
    }
}

/// The small info symbol shown beside the comparison, which opens `FinisherSourcesView`.
struct FinisherSourcesButton: View {
    var screen = "Speed coach"
    @State private var isShowingSources = false

    var body: some View {
        Button {
            Trace.tap(screen, "About these numbers")
            isShowingSources = true
        } label: {
            Image(systemName: "info.circle")
                .imageScale(.medium)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("About these numbers")
        .accessibilityHint("Shows where the race comparison data comes from.")
        .sheet(isPresented: $isShowingSources) {
            FinisherSourcesView()
                .presentationDetents([.medium, .large])
        }
    }
}

#Preview {
    FinisherSourcesView()
}
