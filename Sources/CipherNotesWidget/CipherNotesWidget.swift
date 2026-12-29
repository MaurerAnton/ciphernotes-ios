// SPDX-License-Identifier: AGPL-3.0-only

import WidgetKit
import SwiftUI
import CipherNotesCore

struct WidgetSnapshotEntry: TimelineEntry {
    let date: Date
    let notes: [WidgetNoteSnapshot]
}

struct CipherNotesWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> WidgetSnapshotEntry {
        WidgetSnapshotEntry(
            date: Date(),
            notes: [
                WidgetNoteSnapshot(id: "preview-1", title: "Private Notes", displayText: "••• Hidden •••", encrypted: false)
            ]
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (WidgetSnapshotEntry) -> Void) {
        completion(loadEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WidgetSnapshotEntry>) -> Void) {
        let entry = loadEntry()
        let nextRefresh = Calendar.current.date(byAdding: .minute, value: 15, to: Date()) ?? Date().addingTimeInterval(900)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }

    private func loadEntry() -> WidgetSnapshotEntry {
        let defaults = UserDefaults.standard
        let selectedIds = Set(defaults.stringArray(forKey: "cipher_selected_note_ids") ?? [])
        let contentVisible = defaults.bool(forKey: "cipher_widget_content_visible")

        let notes: [Note]
        if let db = try? SQLiteNoteDatabase() {
            notes = (try? loadNotesBlocking(from: db)) ?? []
        } else {
            notes = []
        }

        let snapshots = WidgetContentBuilder.buildSnapshots(
            allNotes: notes,
            selectedNoteIds: selectedIds,
            isContentVisible: contentVisible
        )
        return WidgetSnapshotEntry(date: Date(), notes: snapshots)
    }

    private func loadNotesBlocking(from db: SQLiteNoteDatabase) throws -> [Note] {
        let semaphore = DispatchSemaphore(value: 0)
        var loaded: [Note] = []
        Task {
            loaded = (try? await db.getAllNotes()) ?? []
            semaphore.signal()
        }
        semaphore.wait()
        return loaded
    }
}

struct CipherNotesWidgetEntryView: View {
    var entry: WidgetSnapshotEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Pinned Notes")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(CipherColors.accent)
                Spacer()
            }

            if entry.notes.isEmpty {
                Spacer()
                HStack {
                    Spacer()
                    Text("No notes pinned\nSelect in settings")
                        .font(.system(size: 12))
                        .foregroundColor(.gray)
                        .multilineTextAlignment(.center)
                    Spacer()
                }
                Spacer()
            } else {
                ForEach(entry.notes, id: \.id) { note in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(note.title)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Text(note.displayText)
                            .font(.system(size: 11))
                            .foregroundColor(Color(hex: 0xA0AAB0))
                            .lineLimit(4)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(Color(hex: 0x121820))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                Spacer(minLength: 0)
            }
        }
        .padding(12)
        .modifier(WidgetBackgroundModifier())
    }
}

struct WidgetBackgroundModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content.containerBackground(CipherColors.voidBg, for: .widget)
        } else {
            content.background(CipherColors.voidBg)
        }
    }
}

@main
struct CipherNotesWidgetBundle: WidgetBundle {
    var body: some Widget {
        CipherNotesHomeWidget()
    }
}

struct CipherNotesHomeWidget: Widget {
    let kind: String = "CipherNotesWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: CipherNotesWidgetProvider()) { entry in
            CipherNotesWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("CipherNotes Pinned Notes")
        .description("Display up to 4 pinned notes from your encrypted vault.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
