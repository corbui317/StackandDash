import StackKit
import SwiftUI

struct TautulliView: View {
    var body: some View {
        AppPage(kinds: [.tautulli], app: "Tautulli", data: \.tautulli) { _, stats in
            PageSection {
                LabeledContent("Total plays", value: stats.totalPlays.formatted())
                if !stats.totalDuration.isEmpty {
                    LabeledContent("Total watch time", value: stats.totalDuration)
                }
            }
            top("Top users", stats.topUsers)
            top("Top movies", stats.topMovies)
            top("Top shows", stats.topShows)
            PageSection("History") {
                ForEach(stats.history) { play in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(play.title).lineLimit(1)
                            Text(play.user).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(play.date.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    @ViewBuilder private func top(_ title: String, _ rows: [TautulliData.Top]) -> some View {
        if !rows.isEmpty {
            PageSection(title) {
                ForEach(rows) { row in
                    LabeledContent(row.name, value: row.plays == 1 ? "1 play" : "\(row.plays) plays")
                }
            }
        }
    }
}
