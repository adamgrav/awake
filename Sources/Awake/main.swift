// Awake keeps a Mac from idle sleep, from a cup in the menu bar.
//
// Left-click the cup to keep the Mac awake or let it sleep again; right-click,
// or Option- or Control-click, for the menu. Only idle sleep is held off:
// locking, the screensaver and closing the lid work as usual.
import AppKit
import ServiceManagement

/// Durations offered in the menu, in seconds; 0 means until turned off.
let durations: [(seconds: Int, title: String)] = [
  (0, "Indefinitely"),
  (5 * 60, "5 Minutes"),
  (15 * 60, "15 Minutes"),
  (30 * 60, "30 Minutes"),
  (60 * 60, "1 Hour"),
  (2 * 60 * 60, "2 Hours"),
  (5 * 60 * 60, "5 Hours"),
]

/// On battery below this percentage Awake turns off, if asked to.
let lowBattery = 10

enum Pref {
  /// The duration a left-click starts: the last one picked from the menu.
  static let duration = "duration"
  /// Hold only the system awake, so the display can still sleep.
  static let allowDisplaySleep = "allowDisplaySleep"
  /// Turn off on battery below `lowBattery`.
  static let lowBatteryOff = "lowBatteryOff"
  /// Turn on when the app launches.
  static let keepAwakeAtLaunch = "keepAwakeAtLaunch"
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
  private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
  private let defaults = UserDefaults.standard
  private let assertion = Assertion()
  /// When a timed run ends; nil while off or awake until turned off.
  private var until: Date?
  private var timer: DispatchSourceTimer?

  private var isOn: Bool { assertion.isHeld }

  func applicationDidFinishLaunching(_ notification: Notification) {
    defaults.register(defaults: [Pref.lowBatteryOff: true])
    guard let button = item.button else { return }
    button.target = self
    button.action = #selector(clicked)
    button.sendAction(on: [.leftMouseUp, .rightMouseUp])
    if defaults.bool(forKey: Pref.keepAwakeAtLaunch) && !batteryLow {
      start(seconds: defaults.integer(forKey: Pref.duration))
    }
    render()
  }

  func applicationWillTerminate(_ notification: Notification) {
    stop()
  }

  // MARK: Clicks and menu

  @objc private func clicked() {
    let event = NSApp.currentEvent
    let wantsMenu =
      event?.type == .rightMouseUp
      || event?.modifierFlags.contains(.option) == true
      || event?.modifierFlags.contains(.control) == true
    if wantsMenu {
      // A status item opens its menu on click only while .menu is set, so set
      // it for this one click and clear it again, keeping left-click a toggle.
      item.menu = buildMenu()
      item.button?.performClick(nil)
      item.menu = nil
    } else {
      toggle()
    }
  }

  private func buildMenu() -> NSMenu {
    let menu = NSMenu()
    menu.autoenablesItems = false

    let header = NSMenuItem(title: statusText(), action: nil, keyEquivalent: "")
    header.isEnabled = false
    menu.addItem(header)
    menu.addItem(action(isOn ? "Allow Sleep" : "Keep Awake", #selector(toggle)))

    menu.addItem(.separator())
    menu.addItem(.sectionHeader(title: "Keep Awake For"))
    let chosen = defaults.integer(forKey: Pref.duration)
    for (seconds, title) in durations {
      let entry = action(title, #selector(pickDuration(_:)))
      entry.tag = seconds
      entry.state = seconds == chosen ? .on : .off
      menu.addItem(entry)
    }

    menu.addItem(.separator())
    menu.addItem(option("Allow Display to Sleep", Pref.allowDisplaySleep))
    if Battery.isPresent {
      menu.addItem(option("Turn Off Below \(lowBattery)% Battery", Pref.lowBatteryOff))
    }
    menu.addItem(option("Keep Awake at Launch", Pref.keepAwakeAtLaunch))
    let login = action("Start at Login", #selector(toggleLogin))
    login.state = SMAppService.mainApp.status == .enabled ? .on : .off
    menu.addItem(login)

    menu.addItem(.separator())
    menu.addItem(
      NSMenuItem(
        title: "Quit Awake", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    return menu
  }

  private func action(_ title: String, _ selector: Selector) -> NSMenuItem {
    let entry = NSMenuItem(title: title, action: selector, keyEquivalent: "")
    entry.target = self
    return entry
  }

  /// A checkmark item that flips a Boolean preference.
  private func option(_ title: String, _ key: String) -> NSMenuItem {
    let entry = action(title, #selector(toggleOption(_:)))
    entry.representedObject = key
    entry.state = defaults.bool(forKey: key) ? .on : .off
    return entry
  }

  @objc private func toggle() {
    if isOn { stop() } else { start(seconds: defaults.integer(forKey: Pref.duration)) }
  }

  @objc private func pickDuration(_ sender: NSMenuItem) {
    defaults.set(sender.tag, forKey: Pref.duration)
    start(seconds: sender.tag)
  }

  @objc private func toggleOption(_ sender: NSMenuItem) {
    guard let key = sender.representedObject as? String else { return }
    defaults.set(!defaults.bool(forKey: key), forKey: key)
    guard isOn else { return }
    switch key {
    case Pref.allowDisplaySleep: hold()
    case Pref.lowBatteryOff: watchBattery()
    default: break
    }
  }

  @objc private func toggleLogin() {
    let service = SMAppService.mainApp
    do {
      if service.status == .enabled { try service.unregister() } else { try service.register() }
      if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    } catch {
      NSSound.beep()
      NSLog("Awake: couldn't change Start at Login: \(error)")
    }
  }

  // MARK: Staying awake

  /// Turns on, or restarts the clock if already on; 0 seconds means until turned off.
  private func start(seconds: Int) {
    guard !batteryLow else {
      NSSound.beep()
      return
    }
    guard isOn || hold() else { return }
    timer?.cancel()
    timer = nil
    until = nil
    if seconds > 0 {
      until = Date(timeIntervalSinceNow: TimeInterval(seconds))
      // Wall time, so time asleep with the lid closed counts too.
      let timer = DispatchSource.makeTimerSource(queue: .main)
      timer.schedule(wallDeadline: .now() + .seconds(seconds))
      timer.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.stop() } }
      timer.resume()
      self.timer = timer
    }
    watchBattery()
    render()
  }

  private func stop() {
    assertion.release()
    timer?.cancel()
    timer = nil
    until = nil
    Battery.unwatch()
    render()
  }

  /// Takes the assertions the preferences ask for. Returns false if macOS refused.
  @discardableResult private func hold() -> Bool {
    if assertion.hold(display: !defaults.bool(forKey: Pref.allowDisplaySleep)) { return true }
    NSSound.beep()
    NSLog("Awake: macOS refused the power assertion")
    stop()
    return false
  }

  // MARK: Battery

  /// Whether the battery is too low to stay awake on.
  private var batteryLow: Bool {
    guard defaults.bool(forKey: Pref.lowBatteryOff), let percent = Battery.dischargingPercent
    else { return false }
    return percent < lowBattery
  }

  /// Watches the battery while on and asked to; it isn't watched otherwise.
  private func watchBattery() {
    guard Battery.isPresent && defaults.bool(forKey: Pref.lowBatteryOff) else {
      Battery.unwatch()
      return
    }
    Battery.watch { [weak self] in
      guard let self, self.batteryLow else { return }
      self.stop()
    }
    if batteryLow { stop() }
  }

  // MARK: Display

  private func statusText() -> String {
    guard isOn else {
      return batteryLow ? "Off: battery below \(lowBattery)%" : "Sleeping normally"
    }
    let what = defaults.bool(forKey: Pref.allowDisplaySleep) ? "System awake" : "Awake"
    guard let until else { return "\(what) until turned off" }
    let minutes = max(1, Int((until.timeIntervalSinceNow / 60).rounded(.up)))
    let left =
      minutes >= 60 ? String(format: "%d:%02d h", minutes / 60, minutes % 60) : "\(minutes) min"
    return "\(what) for \(left) more"
  }

  private func render() {
    guard let button = item.button else { return }
    let tip: String
    if !isOn {
      tip = "Click to keep awake. Right-click for options."
    } else if let until {
      tip = "Awake until \(until.formatted(date: .omitted, time: .shortened))"
    } else {
      tip = "Awake until turned off"
    }
    button.image = cup(awake: isOn)
    button.toolTip = tip
  }

  /// Double shot. The bowl stays put as it fills and the two curls of steam appear.
  private func cup(awake: Bool) -> NSImage {
    let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
      NSColor.black.set()
      let cup = NSBezierPath()
      cup.lineCapStyle = .round
      cup.lineJoinStyle = .round
      cup.lineWidth = 1.55
      cup.appendArc(withCenter: NSPoint(x: 7.5, y: 8.5), radius: 6.5, startAngle: 0, endAngle: 180)
      cup.close()
      if awake {
        cup.fill()
        for start in [NSPoint(x: 5.35, y: 1.25), NSPoint(x: 9.65, y: 2.1)] {
          cup.move(to: start)
          cup.curve(
            to: NSPoint(x: start.x, y: 5.85), controlPoint1: NSPoint(x: start.x + 1.85, y: 3.4),
            controlPoint2: NSPoint(x: start.x - 1.85, y: 4))
        }
      }

      // Handle
      cup.move(to: NSPoint(x: 14, y: 8.5))
      cup.line(to: NSPoint(x: 14.75, y: 8.5))
      cup.curve(
        to: NSPoint(x: 13, y: 13.8), controlPoint1: NSPoint(x: 18.5, y: 8.5),
        controlPoint2: NSPoint(x: 17.35, y: 13.8))
      cup.line(to: NSPoint(x: 11.75, y: 13.8))
      cup.stroke()
      return true
    }
    image.isTemplate = true
    image.accessibilityDescription = awake ? "Awake" : "Sleeping normally"
    return image
  }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
