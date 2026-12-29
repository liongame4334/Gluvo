import ActivityKit
import SwiftUI
import WidgetKit

@main
struct GlucoseWidgetBundle: WidgetBundle {
  var body: some Widget {
    GlucoseLiveActivity()
  }
}

private func color(_ level: Int) -> Color {
  if level < 0 { return Color(red: 0.95, green: 0.45, blue: 0.45) }
  if level > 0 { return Color(red: 0.92, green: 0.72, blue: 0.30) }
  return Color(red: 0.66, green: 0.77, blue: 0.98)
}

struct Arrow: View {
  let angle: Double
  var body: some View {
    Image(systemName: "arrow.right").rotationEffect(.degrees(angle))
  }
}

struct Sparkline: View {
  let state: GlucoseAttributes.ContentState

  var body: some View {
    GeometryReader { geo in
      let top = max(220, (state.ys.max() ?? 0) + 20)
      let w = geo.size.width
      let h = geo.size.height
      let y: (Double) -> CGFloat = { h - CGFloat($0 / top) * h }
      ZStack(alignment: .topLeading) {
        Rectangle()
          .fill(Color.green.opacity(0.18))
          .frame(width: w, height: max(0, y(state.low) - y(state.high)))
          .offset(y: y(state.high))
        Path { path in
          let count = min(state.xs.count, state.ys.count)
          for i in 0..<count {
            let p = CGPoint(x: CGFloat(state.xs[i]) * w, y: y(state.ys[i]))
            // 10 dakikadan uzun boşlukta çizgiyi kes.
            if i == 0 || state.xs[i] - state.xs[i - 1] > 10.0 / 180.0 {
              path.move(to: p)
            } else {
              path.addLine(to: p)
            }
          }
        }
        .stroke(color(state.level), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
      }
    }
  }
}

struct LockScreenView: View {
  let state: GlucoseAttributes.ContentState

  var body: some View {
    HStack(spacing: 14) {
      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: 8) {
          Text(state.value)
            .font(.system(size: 44, weight: .medium, design: .rounded))
            .foregroundColor(color(state.level))
          VStack(spacing: 0) {
            Arrow(angle: state.angle).font(.system(size: 24, weight: .semibold))
            Text(state.delta).font(.caption)
          }
        }
        Text("\(state.unit) • \(state.time, style: .time)").font(.caption2)
        // Kendiliğinden ilerler; veri eskirse buradan anlaşılır.
        Text("\(state.time, style: .relative) \(agoWord)").font(.caption2).opacity(0.7)
      }
      .frame(width: 140, alignment: .leading)
      Sparkline(state: state).frame(height: 66)
    }
    .foregroundColor(.white)
    .padding(14)
  }
}

struct GlucoseLiveActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: GlucoseAttributes.self) { context in
      LockScreenView(state: context.state)
        .activityBackgroundTint(Color.black.opacity(0.75))
    } dynamicIsland: { context in
      DynamicIsland {
        DynamicIslandExpandedRegion(.bottom) {
          LockScreenView(state: context.state)
        }
      } compactLeading: {
        Text(context.state.value).foregroundColor(color(context.state.level))
      } compactTrailing: {
        Arrow(angle: context.state.angle)
      } minimal: {
        Text(context.state.value).foregroundColor(color(context.state.level))
      }
    }
  }
}

private var agoWord: String {
    switch String((Locale.preferredLanguages.first ?? "en").prefix(2)) {
    case "tr": return "önce"
    case "de": return "alt"
    case "es": return "atrás"
    default: return "ago"
    }
}
