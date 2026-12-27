import Charts
import StackKit
import SwiftUI

func rateText(_ bytesPerSecond: Double) -> String {
    Int64(bytesPerSecond).formatted(.byteCount(style: .memory)) + "/s"
}

struct GlancesView: View {
    var body: some View {
        AppPage(kinds: [.glances], app: "Glances", data: \.glances) { _, load in
            PageSection {
                metric("CPU", "\(Int(load.cpu.rounded()))%", load.history, \.cpu)
                metric("Memory", "\(Int(load.memory.rounded()))%", load.history, \.memory)
                metric("Download", rateText(load.received), load.history, \.received)
                metric("Upload", rateText(load.sent), load.history, \.sent)
            }
            if !load.disks.isEmpty {
                PageSection {
                    ForEach(load.disks) { disk in
                        VStack(alignment: .leading, spacing: 4) {
                            LabeledContent(disk.mount, value: "\(Int(disk.percent.rounded()))% used")
                            ProgressView(value: min(max(disk.percent, 0), 100), total: 100)
                                .accessibilityLabel("\(disk.mount) usage")
                        }
                    }
                }
            }
        }
    }

    private func metric(_ title: String, _ value: String, _ history: [GlancesData.Point], _ path: KeyPath<GlancesData.Point, Double>) -> some View {
        HStack {
            Text(title).frame(width: 90, alignment: .leading)
            Chart(history, id: \.date) {
                LineMark(x: .value("Time", $0.date), y: .value(title, $0[keyPath: path]))
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .frame(height: 34)
            .accessibilityLabel("\(title), last 24 hours")
            Text(value).monospacedDigit().foregroundStyle(.secondary).frame(width: 90, alignment: .trailing)
        }
    }
}
