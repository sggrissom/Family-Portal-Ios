import SwiftUI

struct EventHighlightsPlayer: View {
    let set: EventHighlightSetDTO
    let title: String
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                if set.clips.indices.contains(index) {
                    let clip = set.clips[index]
                    VStack(spacing: 16) {
                        HighlightClipPlayer(clip: clip) {
                            // An end event from a clip the viewer just skipped must not skip the next one.
                            if index + 1 < set.clips.count, set.clips[index].id == clip.id {
                                index += 1
                            }
                        }
                        .id(clip.id)

                        HStack {
                            Button {
                                index -= 1
                            } label: {
                                Image(systemName: "backward.end.fill")
                            }
                            .disabled(index == 0)
                            .accessibilityLabel(Copy.highlights.previous)

                            Text(clip.label)
                                .frame(maxWidth: .infinity)
                                .multilineTextAlignment(.center)
                                .accessibilityAddTraits(.isHeader)

                            Button {
                                index += 1
                            } label: {
                                Image(systemName: "forward.end.fill")
                            }
                            .disabled(index + 1 == set.clips.count)
                            .accessibilityLabel(Copy.highlights.next)
                        }
                        .buttonStyle(.bordered)

                        Text("\(index + 1) of \(set.clips.count)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}

