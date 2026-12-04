import Foundation

struct IcePoint: Equatable {
  var x: Double, y: Double
  func distance(_ p: Self) -> Double { hypot(x - p.x, y - p.y) }
}
struct End {
  let resistance: Double
  let target: IcePoint, pins: [IcePoint], radius: Double, format: Int
  init(_ level: Int) {
    resistance = [0.72, 0.64, 0.81, 0.69][(level / 3) % 4]
    format = level % 3
    let offset = level == 0 ? 0 : Double((level * 7) % 23 - 11) * 0.024
    let depth = 1.60 + Double((level * 13) % 11 - 5) * (level == 0 ? 0.018 : 0.037)
    target = IcePoint(x: offset, y: depth)
    radius = max(0.13, 0.235 - Double(min(119, level)) / 1700)
    switch format {
    case 1:
      pins = [
        IcePoint(x: offset * 0.62 - 0.19, y: 0.98), IcePoint(x: offset * 0.62 + 0.19, y: 0.98),
      ]
    case 2: pins = [IcePoint(x: offset + 0.10, y: depth + 0.105)]
    default: pins = []
    }
  }
  var name: String { ["Draw to the button", "Thread the port", "Freeze draw"][format] }
  var instruction: String {
    [
      "Stop inside the rings. Sweep to carry further.",
      "Pass between both pins and finish in the rings.",
      "Stop beside the back pin without touching it.",
    ][format]
  }
}
struct Delivery {
  var p = IcePoint(x: 0, y: 0.14), vx: Double, vy: Double
  var broom = 0.85, stopped = false, contact = false, through = false, outside = false
  let spin: Double
  init(angle: Double, weight: Double, spin: Double) {
    self.spin = spin
    let speed = 0.82 + weight * 1.12
    vx = sin(angle * .pi / 180) * speed
    vy = cos(angle * .pi / 180) * speed
  }
  mutating func step(end: End, sweep: Bool, dt: Double = 1 / 120) {
    guard !stopped else { return }
    let prev = p
    let speed = hypot(vx, vy)
    let brushing = sweep && broom > 0
    if brushing { broom = max(0, broom - dt) }
    let drag = end.resistance * (brushing ? 0.64 : 1.0)
    let curl = spin * (brushing ? 0.027 : 0.085) * min(1, speed)
    let ratio = max(0, 1 - drag * dt / max(speed, 0.001))
    vx = (vx + curl * dt) * ratio
    vy *= ratio
    p.x += vx * dt
    p.y += vy * dt
    if end.format == 1 && prev.y < 0.98 && p.y >= 0.98 {
      through = p.x > end.pins[0].x + 0.06 && p.x < end.pins[1].x - 0.06
    }
    for pin in end.pins {
      let d = p.distance(pin)
      if d < 0.076 {
        let nx = (p.x - pin.x) / max(d, 0.0001)
        let ny = (p.y - pin.y) / max(d, 0.0001)
        let inward = vx * nx + vy * ny
        p.x = pin.x + nx * 0.076
        p.y = pin.y + ny * 0.076
        if inward < 0 {
          vx -= 1.42 * inward * nx
          vy -= 1.42 * inward * ny
          contact = true
        }
      }
    }
    outside = abs(p.x) > 0.50 || p.y > 1.99 || p.y < 0
    stopped = outside || hypot(vx, vy) < 0.014
  }
  func stars(_ end: End) -> Int {
    guard
      stopped && !outside && (end.format != 1 || through)
        && (end.format != 2 || (!contact && p.distance(end.pins[0]) < 0.25))
    else { return 0 }
    let d = p.distance(end.target) / end.radius
    return d <= 0.32 ? 3 : d <= 0.65 ? 2 : d <= 1 ? 1 : 0
  }
}
