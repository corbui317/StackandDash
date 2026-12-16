import StackKit
import SwiftUI

struct TautulliView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let instances = model.snapshot.instances.filter { $0.kind == .tautulli }
        List {
            if instances.isEmpty {
                Text("Add a Tautulli service in Settings.").foregroundStyle(.secondary)
            }
            ForEach(instances) { instance in
                InstanceSection(instance: instance) { data in
                    if let stats = data.tautulli {
                        LabeledContent("Total plays", value: stats.totalPlays.formatted())
                        if !stats.totalDuration.isEmpty {
                            LabeledContent("Total watch time", value: stats.totalDuration)
                        }
                        top("Top users", stats.topUsers)
                        top("Top movies", stats.topMovies)
                        top("Top shows", stats.topShows)
                        Text("History").font(.headline).padding(.top, 6)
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
        }
    }

    @ViewBuilder private func top(_ title: String, _ rows: [TautulliData.Top]) -> some View {
        if !rows.isEmpty {
            Text(title).font(.headline).padding(.top, 6)
            ForEach(rows) { row in
                LabeledContent(row.name, value: row.plays == 1 ? "1 play" : "\(row.plays) plays")
            }
        }
    }
}
