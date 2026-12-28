import ActivityKit
import Foundation

// Bu dosya hem uygulamaya hem widget eklentisine derlenir.
@available(iOS 16.1, *)
struct GlucoseAttributes: ActivityAttributes {
  struct ContentState: Codable, Hashable {
    var value: String
    var unit: String
    var angle: Double
    var delta: String
    var time: Date
    var level: Int
    var low: Double
    var high: Double
    var xs: [Double]
    var ys: [Double]
  }

  var started: Date
}
