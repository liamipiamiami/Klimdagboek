import SwiftUI
import WidgetKit
import ActivityKit

@main
struct KlimLiveBundle: WidgetBundle {
    var body: some Widget {
        SessieLiveWidget()
    }
}

struct SessieLiveWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: SessieAttributen.self) { context in
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Sessie")
                        .font(.headline)
                    Spacer()
                    Text(timerInterval: context.attributes.gestart...Date.distantFuture, countsDown: false)
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .multilineTextAlignment(.trailing)
                }
                if context.state.regels.isEmpty {
                    Text("Nog niets verdeeld")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(context.state.regels) { regel in
                        HStack {
                            Text(regel.naam)
                            Spacer()
                            Text("\(regel.minuten) min")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                        .font(.subheadline)
                    }
                }
            }
            .padding(16)
            .activityBackgroundTint(Color.black.opacity(0.55))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Text("Sessie").font(.headline)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: context.attributes.gestart...Date.distantFuture, countsDown: false)
                        .monospacedDigit()
                        .font(.title3.bold())
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.state.regels.isEmpty
                         ? "Nog niets verdeeld"
                         : context.state.regels.map { "\($0.naam) \($0.minuten) min" }.joined(separator: " · "))
                        .font(.caption)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            } compactLeading: {
                Image(systemName: "figure.climbing")
            } compactTrailing: {
                Text(timerInterval: context.attributes.gestart...Date.distantFuture, countsDown: false)
                    .monospacedDigit()
                    .frame(minWidth: 52)
            } minimal: {
                Image(systemName: "timer")
            }
        }
    }
}
