import SwiftUI

@main struct HouseWeightApp: App {
  #if DEBUG && targetEnvironment(simulator)
    private let screenshot = ScreenshotLaunch()
  #endif

  var body: some Scene {
    WindowGroup {
      #if DEBUG && targetEnvironment(simulator)
        if let screenshot {
          SheetClub(screenshot: screenshot)
            .defaultAppStorage(screenshot.defaults)
            .transaction {
              $0.animation = nil
              $0.disablesAnimations = true
            }
        } else {
          regularClub
        }
      #else
        regularClub
      #endif
    }
  }

  @ViewBuilder private var regularClub: some View {
    #if DEBUG
      if let suite = ProcessInfo.processInfo.environment["QA_RECORD_SUITE"],
        suite.hasPrefix("ice.qa."), let defaults = UserDefaults(suiteName: suite)
      {
        SheetClub().defaultAppStorage(defaults)
      } else {
        SheetClub()
      }
    #else
      SheetClub()
    #endif
  }
}
private let ocean = Color(red: 0.045, green: 0.14, blue: 0.22)
private let ice = Color(red: 0.83, green: 0.95, blue: 0.97)
private let iceBookKey = "ice.book.v1"
struct IceBook: Codable {
  var scores: [Int: Int] = [:], days: Set<String> = []
  var skin = 0, night = false, sound = true, haptics = true
}

#if DEBUG && targetEnvironment(simulator)
  fileprivate struct ScreenshotLaunch {
    private enum Screen: String, CaseIterable {
      case aim = "aim-delivery"
      case sweep = "sweep-delivery"
      case scored = "scored-delivery"
      case clubBook = "club-book"
    }

    let defaults: UserDefaults
    let endIndex: Int
    let opensClubBook: Bool
    let delivery: ScreenshotDelivery?

    private static func requestedScreen(_ process: ProcessInfo) -> Screen? {
      let arguments = process.arguments
      func value(after flag: String) -> String? {
        guard let index = arguments.firstIndex(of: flag),
          arguments.indices.contains(index + 1)
        else { return nil }
        return arguments[index + 1]
      }

      if arguments.contains("-ReviewScreen") {
        return value(after: "-ReviewScreen").flatMap(Screen.init(rawValue:))
      }
      let environment = process.environment
      let enabled = environment["APPSTORE_SCREENSHOTS"]?.lowercased() ?? ""
      guard arguments.contains("-AppStoreScreenshots") || ["1", "true", "yes"].contains(enabled),
        let selection = value(after: "-AppStoreScreenshotScreen")
          ?? environment["APPSTORE_SCREENSHOT_SCREEN"],
        let index = Int(selection), Screen.allCases.indices.contains(index)
      else { return nil }
      return Screen.allCases[index]
    }

    init?() {
      guard let screen = Self.requestedScreen(.processInfo),
        let defaults = UserDefaults(suiteName: "ice.qa.screenshots." + UUID().uuidString)
      else { return nil }

      var book = IceBook()
      switch screen {
      case .aim:
        endIndex = 0
        delivery = nil
      case .sweep:
        endIndex = 1
        delivery = ScreenshotDelivery(index: 1, sweeping: true)
        book.scores[0] = ScreenshotDelivery(index: 0).stone.stars(End(0))
      case .scored, .clubBook:
        endIndex = 2
        let freeze = ScreenshotDelivery(index: 2)
        delivery = freeze
        book.scores = [
          0: ScreenshotDelivery(index: 0).stone.stars(End(0)),
          1: ScreenshotDelivery(index: 1).stone.stars(End(1)),
          2: freeze.stone.stars(End(2)),
        ]
      }

      guard let data = try? JSONEncoder().encode(book) else { return nil }
      defaults.set(data, forKey: iceBookKey)
      self.defaults = defaults
      opensClubBook = screen == .clubBook
    }
  }

  fileprivate struct ScreenshotDelivery {
    let angle: Double
    let weight: Double
    let stone: Delivery
    let track: [IcePoint]
    let sweeping: Bool

    init(index: Int, sweeping: Bool = false) {
      let controls: [(angle: Double, weight: Double)] = [(0, 0.53), (-4, 0.52), (3, 0.55)]
      let aim = controls[index]
      let end = End(index)
      var delivery = Delivery(angle: aim.angle, weight: aim.weight, spin: 0)
      var samples = [delivery.p]
      var frame = 0
      // Start sweeping on approach and hold the frame just before the stone crosses the port.
      while !delivery.stopped && (!sweeping || delivery.p.y < end.pins[0].y - 0.03) {
        let brush = sweeping && delivery.p.y >= 0.64
        for _ in 0..<2 { delivery.step(end: end, sweep: brush) }
        frame += 1
        if frame % 3 == 0 { samples.append(delivery.p) }
      }
      angle = aim.angle
      weight = aim.weight
      stone = delivery
      track = samples
      self.sweeping = sweeping
    }
  }
#endif

struct SheetClub: View {
  @AppStorage(iceBookKey) var store = Data()
  @State var panel = false
  @State var selected: Int?
  @State var chosenDate: String?
  @State var generation = UUID()
  #if DEBUG && targetEnvironment(simulator)
    @State private var screenshot: ScreenshotLaunch?
    @State private var screenshotEndsExpanded = false

    fileprivate init(screenshot: ScreenshotLaunch) {
      _screenshot = State(initialValue: screenshot)
      _selected = State(initialValue: screenshot.endIndex)
      _panel = State(initialValue: screenshot.opensClubBook)
      _screenshotEndsExpanded = State(initialValue: screenshot.opensClubBook)
    }

    init() {}
  #endif

  var book: IceBook { (try? JSONDecoder().decode(IceBook.self, from: store)) ?? IceBook() }
  var next: Int { (0..<120).first { book.scores[$0] == nil } ?? 119 }
  var day: String {
    let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: Date())
    return String(format: "%04d%02d%02d", c.year!, c.month!, c.day!)
  }
  func change(_ block: (inout IceBook) -> Void) {
    var b = book
    block(&b)
    if let data = try? JSONEncoder().encode(b) { store = data }
  }
  func open(_ index: Int, date: String? = nil) {
    #if DEBUG && targetEnvironment(simulator)
      screenshot = nil
    #endif
    selected = index
    chosenDate = date
    generation = UUID()
    panel = false
  }
  private var rink: RinkSession {
    let session = RinkSession(
      index: selected ?? next, date: chosenDate, book: book, openBook: { panel = true },
      advance: { open(next) },
      onScore: { stars in
        let level = selected ?? next
        if selected == nil { selected = level }
        change { b in
          if let date = chosenDate {
            b.days.insert(date)
          } else {
            b.scores[level] = max(stars, b.scores[level] ?? 0)
          }
        }
      }
    )
    #if DEBUG && targetEnvironment(simulator)
      if let delivery = screenshot?.delivery {
        return session.seeded(with: delivery)
      }
    #endif
    return session
  }
  private var endSelection: some View {
    DisclosureGroup("End selection") { unlockedEnds }
  }
  private var unlockedEnds: some View {
    ForEach(0...next, id: \.self) { i in
      Button(String(format: "End %03d · %@", i + 1, End(i).name)) { open(i) }
    }
  }
  var body: some View {
    rink.id(generation).sheet(isPresented: $panel) {
      NavigationStack {
        List {
          Section("Club book") {
            Text("\(book.scores.count) / 120 ends   ·   \(book.scores.values.reduce(0,+)) stars")
            ForEach(
              Array(["First stone", "On the button", "Daily curler", "Ten ends"].enumerated()),
              id: \.offset
            ) { i, title in
              Label(
                title,
                systemImage: [
                  !book.scores.isEmpty, book.scores.values.contains(3), !book.days.isEmpty,
                  book.scores.count >= 10,
                ][i] ? "medal.fill" : "lock")
            }
            Button("Daily sheet" + (book.days.contains(day) ? " ✓" : "")) {
              open((Int(day) ?? 1) % 120, date: day)
            }.accessibilityIdentifier("iceDaily")
            Button("Continue campaign") { open(next) }
            #if DEBUG && targetEnvironment(simulator)
              if screenshot?.opensClubBook == true {
                DisclosureGroup("End selection", isExpanded: $screenshotEndsExpanded) { unlockedEnds }
              } else {
                endSelection
              }
            #else
              endSelection
            #endif
          }
          Section("Stone case") {
            ForEach(0..<3) { i in
              let unlocked = i == 0 || (i == 1 ? !book.scores.isEmpty : !book.days.isEmpty)
              Button {
                change { $0.skin = i }
              } label: {
                HStack {
                  Text(["Vermilion", "Cobalt · win an end", "Saffron · win a daily"][i])
                  Spacer()
                  Image(systemName: book.skin == i ? "checkmark" : unlocked ? "circle" : "lock")
                }
              }.disabled(!unlocked)
            }
          }
          Section("Ice conditions") {
            Toggle(
              "Night sheet",
              isOn: Binding(get: { book.night }, set: { v in change { $0.night = v } }))
            Toggle(
              "Stone sounds",
              isOn: Binding(get: { book.sound }, set: { v in change { $0.sound = v } }))
            Toggle(
              "Haptics",
              isOn: Binding(get: { book.haptics }, set: { v in change { $0.haptics = v } }))
          }
        }.navigationTitle("Club book").toolbar { Button("Done") { panel = false } }
      }
    }.preferredColorScheme(.light)
  }
}
struct RinkSession: View {
  let index: Int, date: String?, book: IceBook, openBook: () -> Void, advance: () -> Void,
    onScore: (Int) -> Void
  @State private var angle = 0.0
  @State private var weight = 0.53
  @State private var spin = 0.0
  @State private var stone: Delivery?
  @State private var track: [IcePoint] = []
  @State private var lastTrack: [IcePoint] = []
  @State private var running = false
  @State private var brushing = false
  @State private var flight = 0
  #if DEBUG && targetEnvironment(simulator)
    @State private var holdsScreenshotSweep = false
    @State private var showsScreenshotResult = false

    fileprivate func seeded(with seed: ScreenshotDelivery) -> Self {
      var session = self
      session._angle = State(initialValue: seed.angle)
      session._weight = State(initialValue: seed.weight)
      session._stone = State(initialValue: seed.stone)
      session._track = State(initialValue: seed.track)
      session._running = State(initialValue: seed.sweeping)
      session._brushing = State(initialValue: seed.sweeping)
      session._holdsScreenshotSweep = State(initialValue: seed.sweeping)
      session._showsScreenshotResult = State(initialValue: seed.stone.stopped)
      return session
    }
  #endif
  @Environment(\.scenePhase) private var phase
  var end: End { End(index) }
  var handle: Color { [Color.red, .blue, .orange][book.skin] }
  func cue(_ c: Cue) { GameFeedback.shared.fire(c, sound: book.sound, haptics: book.haptics) }
  var body: some View {
    GeometryReader { geo in
      ScrollView {
        VStack(spacing: 10) {
          HStack {
            VStack(alignment: .leading, spacing: 1) {
              Text("BEHT CLEIC").font(.system(size: 30, weight: .black, design: .rounded))
              Text(date.map { "DAILY  " + $0 } ?? String(format: "END  %03d  /  120", index + 1))
                .font(.caption.monospaced().bold())
            }
            Spacer()
            Button(action: openBook) {
              Image(systemName: "book.closed.fill").frame(width: 44, height: 44)
            }.disabled(running).accessibilityLabel("Club book")
          }
          HStack {
            Image(systemName: "scope")
            Text(end.name).bold()
            Spacer()
            if let v = book.scores[index], date == nil { Text(String(repeating: "★", count: v)) }
          }
          IceSurface(
            end: end, p: stone?.p ?? IcePoint(x: 0, y: 0.14), track: track, lastTrack: lastTrack,
            angle: angle,
            aim: stone == nil, handle: handle, night: book.night, sweeping: brushing
          )
          .frame(height: max(270, min(geo.size.height * 0.45, 480))).clipShape(
            RoundedRectangle(cornerRadius: 12))
          if let stone, stone.stopped {
            let stars = stone.stars(end)
            HStack {
              Text(stars > 0 ? String(repeating: "★", count: stars) : "Wide").font(.title.bold())
              Spacer()
              Text(String(format: "%.0f cm from button", stone.p.distance(end.target) * 240)).font(
                .subheadline.monospacedDigit())
            }
            if stars < 3 && !stone.outside {
              let dx = stone.p.x - end.target.x
              let dy = stone.p.y - end.target.y
              Text(
                abs(dx) > abs(dy)
                  ? (dx < 0
                    ? "Left of centre · aim further right." : "Right of centre · aim further left.")
                  : (dy < 0
                    ? "Short of the button · add weight or sweep."
                    : "Beyond the button · take weight off.")
              ).font(.callout)
            }
            if stars == 0 {
              Text(
                stone.outside
                  ? "The stone left the sheet."
                  : end.format == 1 && !stone.through
                    ? "Missed the port."
                    : end.format == 2 && stone.contact ? "Touched the back pin." : end.instruction
              ).font(.callout)
            }
            HStack {
              Button("Throw again") {
                lastTrack = track + [stone.p]
                self.stone = nil
                track = []
              }.buttonStyle(.bordered)
              if stars > 0 {
                Button(action: advance) {
                  let title = Text(date != nil ? "Campaign" : "Next end")
                  #if DEBUG && targetEnvironment(simulator)
                    if showsScreenshotResult {
                      title.foregroundStyle(.white)
                    } else {
                      title
                    }
                  #else
                    title
                  #endif
                }.buttonStyle(.borderedProminent)
              }
            }
          } else if running {
            ProgressView(value: stone?.broom ?? 0, total: 0.85).tint(.cyan)
            Text("Hold to sweep").font(.title3.bold()).frame(maxWidth: .infinity, minHeight: 56)
              .background(ice, in: Capsule())
              .gesture(
                DragGesture(minimumDistance: 0).onChanged { _ in
                  if !brushing && (stone?.broom ?? 0) > 0 {
                    brushing = true
                    cue(.feed)
                  }
                }.onEnded { _ in brushing = false }
              )
              .accessibilityAddTraits(.isButton).accessibilityAction {
                if (stone?.broom ?? 0) > 0 {
                  brushing.toggle()
                  if brushing { cue(.feed) }
                }
              }
          } else {
            Text(
              end.instruction
                + (end.resistance < 0.70
                  ? " Fast ice." : end.resistance > 0.75 ? " Heavy ice." : "")
            ).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
            HStack {
              Text("Line").fixedSize(horizontal: true, vertical: false).frame(
                minWidth: 63, alignment: .leading)
              Slider(value: $angle, in: -18...18, step: 1).accessibilityLabel("Line")
              Text(String(format: "%+.0f°", angle)).frame(width: 42)
            }
            HStack {
              Text("Weight").fixedSize(horizontal: true, vertical: false).frame(
                minWidth: 63, alignment: .leading)
              Slider(value: $weight, in: 0...1, step: 0.01).accessibilityLabel("Weight")
              Text("\(Int((weight*100).rounded()))%").frame(width: 42)
            }
            Picker("Curl", selection: $spin) {
              Text("In-turn").tag(-1.0)
              Text("Straight").tag(0.0)
              Text("Out-turn").tag(1.0)
            }.pickerStyle(.segmented)
            Button {
              stone = Delivery(angle: angle, weight: weight, spin: spin)
              track = [stone!.p]
              running = true
              cue(.move)
              flight += 1
            } label: {
              Label("Deliver stone", systemImage: "arrow.up").font(.headline).frame(
                maxWidth: .infinity
              ).padding(13).foregroundStyle(.white).background(ocean, in: Capsule())
            }.accessibilityIdentifier("deliver")
          }
        }.monospacedDigit().padding(16).frame(maxWidth: 590).frame(maxWidth: .infinity)
      }
    }.background(Color(red: 0.94, green: 0.97, blue: 0.96).ignoresSafeArea()).foregroundStyle(ocean)
      .tint(ocean)
      .task(id: flight) {
        #if DEBUG && targetEnvironment(simulator)
          if holdsScreenshotSweep && flight == 0 { return }
        #endif
        guard running, var d = stone else { return }
        var frame = 0
        while !d.stopped && !Task.isCancelled {
          if phase == .active {
            let hit = d.contact
            for _ in 0..<2 { d.step(end: end, sweep: brushing) }
            if !hit && d.contact { cue(.crack) }
            if d.broom <= 0 { brushing = false }
            stone = d
            frame += 1
            if frame % 3 == 0 { track.append(d.p) }
          }
          do { try await Task.sleep(for: .milliseconds(16)) } catch { return }
        }
        guard !Task.isCancelled else { return }
        running = false
        brushing = false
        let stars = d.stars(end)
        cue(stars == 3 ? .win : stars > 0 ? .accent : .miss)
        if stars > 0 { onScore(stars) }
      }.onChange(of: phase) { _, p in
        #if DEBUG && targetEnvironment(simulator)
          if holdsScreenshotSweep && flight == 0 { return }
        #endif
        if p != .active { brushing = false }
      }
  }
}
struct IceSurface: View {
  let end: End, p: IcePoint, track: [IcePoint], lastTrack: [IcePoint], angle: Double, aim: Bool,
    handle: Color,
    night: Bool, sweeping: Bool
  var body: some View {
    Canvas { ctx, size in
      let w = size.width
      let h = size.height
      let unit = min(w * 0.86, h * 0.475)
      func point(_ v: IcePoint) -> CGPoint {
        CGPoint(x: w / 2 + v.x * unit, y: h / 2 + (1 - v.y) * unit)
      }
      func disk(_ v: IcePoint, _ r: Double, _ c: Color) {
        let q = point(v)
        let a = r * unit
        ctx.fill(
          Path(ellipseIn: CGRect(x: q.x - a, y: q.y - a, width: 2 * a, height: 2 * a)),
          with: .color(c))
      }
      func line(_ a: IcePoint, _ b: IcePoint, _ c: Color, _ width: CGFloat) {
        var line = Path()
        line.move(to: point(a))
        line.addLine(to: point(b))
        ctx.stroke(line, with: .color(c), lineWidth: width)
      }
      ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(night ? ocean : ice))
      let lane = CGRect(x: w / 2 - unit / 2, y: h / 2 - unit, width: unit, height: 2 * unit)
      ctx.fill(
        Path(lane),
        with: .linearGradient(
          Gradient(
            colors: night
              ? [Color(red: 0.10, green: 0.26, blue: 0.34), ocean]
              : [.white.opacity(0.75), ice, .white.opacity(0.64)]), startPoint: .zero,
          endPoint: CGPoint(x: w, y: h)))
      for i in 0..<106 {
        let x = Double(i * 59 % 113) / 113 - 0.5
        let y = Double(i * 79 % 127) / 127 * 1.95
        line(
          .init(x: x, y: y), .init(x: min(0.5, x + 0.018), y: min(2, y + 0.055)),
          night ? .white.opacity(0.08) : .teal.opacity(0.12), 0.7)
      }
      for tick in 0...20 {
        let y = Double(tick) / 10
        line(
          .init(x: -0.50, y: y), .init(x: tick.isMultiple(of: 5) ? -0.55 : -0.523, y: y), .teal, 1)
      }
      for (label, y) in [("TEE", end.target.y), ("HOG", 0.88), ("HACK", 0.14)] {
        ctx.draw(
          Text(label).font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundStyle(
            night ? .white : .teal),
          at: CGPoint(x: point(.init(x: 0.5, y: y)).x + 22, y: point(.init(x: 0, y: y)).y))
      }
      for side in [-0.50, 0.50] { line(.init(x: side, y: 0), .init(x: side, y: 2), .teal, 2) }
      for y in [0.20, 0.88, 1.90] {
        line(.init(x: -0.5, y: y), .init(x: 0.5, y: y), .red.opacity(0.55), 1)
      }
      disk(end.target, end.radius, .blue)
      disk(end.target, end.radius * 0.65, .white)
      disk(end.target, end.radius * 0.32, .red)
      line(.init(x: end.target.x, y: 0), .init(x: end.target.x, y: 2), .gray.opacity(0.43), 1)
      if end.format == 1 { line(end.pins[0], end.pins[1], .orange, 2) }
      for pin in end.pins {
        disk(pin, 0.043, .gray)
        disk(pin, 0.020, .yellow)
      }
      if aim {
        let a = angle * Double.pi / 180
        line(p, .init(x: p.x + sin(a) * 0.55, y: p.y + cos(a) * 0.55), .teal, 2)
      }
      if lastTrack.count > 1 {
        var old = Path()
        old.move(to: point(lastTrack[0]))
        for sample in lastTrack.dropFirst() { old.addLine(to: point(sample)) }
        ctx.stroke(
          old, with: .color(.gray.opacity(0.67)), style: StrokeStyle(lineWidth: 2, dash: [2, 4]))
      }
      for i in track.indices.dropFirst() { line(track[i - 1], track[i], .teal.opacity(0.7), 3) }
      disk(.init(x: p.x + 0.008, y: p.y - 0.013), 0.056, .black.opacity(0.20))
      disk(p, 0.054, Color(red: 0.20, green: 0.28, blue: 0.32))
      disk(p, 0.047, .gray)
      disk(p, 0.039, handle)
      let q = point(p)
      ctx.fill(
        Path(roundedRect: CGRect(x: q.x - 5, y: q.y - 2, width: 10, height: 4), cornerRadius: 2),
        with: .color(.white))
      if sweeping {
        for i in 0..<3 {
          let y = p.y + 0.08 + Double(i) * 0.03
          line(.init(x: p.x - 0.06, y: y), .init(x: p.x + 0.06, y: y + 0.024), .cyan, 2)
        }
      }
    }.accessibilityLabel(
      lastTrack.isEmpty ? "Curling sheet" : "Curling sheet, previous delivery shown")
  }
}
