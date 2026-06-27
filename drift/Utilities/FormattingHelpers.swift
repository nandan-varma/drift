import Foundation

func formatDuration(_ seconds: Int) -> String {
    let h = seconds / 3600, m = (seconds % 3600) / 60, s = seconds % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
}

func formatCount(_ n: Int) -> String {
    if n < 1_000 { return "\(n)" }
    if n < 1_000_000 { return String(format: "%.1fK", Double(n) / 1_000) }
    return String(format: "%.1fM", Double(n) / 1_000_000)
}

func speedLabel(_ s: Float) -> String {
    switch s {
    case 0.25: return "0.25×"
    case 0.5:  return "0.5×"
    case 0.75: return "0.75×"
    case 1.0:  return "1× (Normal)"
    case 1.25: return "1.25×"
    case 1.5:  return "1.5×"
    case 1.75: return "1.75×"
    case 2.0:  return "2×"
    default:   return "\(s)×"
    }
}
