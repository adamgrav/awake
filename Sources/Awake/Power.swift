import IOKit.ps
import IOKit.pwr_mgt

/// The power assertions that keep the Mac from idle sleep. macOS ties them to
/// the process, so they end when Awake quits or crashes.
@MainActor
final class Assertion {
  private var ids: [IOPMAssertionID] = []

  var isHeld: Bool { !ids.isEmpty }

  /// Holds the system awake, and the display too unless `display` is false,
  /// replacing what was held before. Returns false if macOS refused.
  func hold(display: Bool) -> Bool {
    release()
    var types = [kIOPMAssertionTypePreventUserIdleSystemSleep]
    if display { types.append(kIOPMAssertionTypePreventUserIdleDisplaySleep) }
    for type in types {
      var id: IOPMAssertionID = 0
      let result = IOPMAssertionCreateWithName(
        type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), "Awake" as CFString, &id)
      guard result == kIOReturnSuccess else {
        release()
        return false
      }
      ids.append(id)
    }
    return true
  }

  func release() {
    for id in ids { IOPMAssertionRelease(id) }
    ids = []
  }
}

/// The internal battery, if the Mac has one.
@MainActor
enum Battery {
  static let isPresent = internalBattery() != nil

  /// The charge in percent while the Mac runs on battery; nil on a power adapter.
  static var dischargingPercent: Int? {
    let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
    let providing = IOPSGetProvidingPowerSourceType(info).takeUnretainedValue() as String
    guard providing == kIOPSBatteryPowerValue,
      let battery = internalBattery(info),
      let current = battery[kIOPSCurrentCapacityKey] as? Int,
      let max = battery[kIOPSMaxCapacityKey] as? Int, max > 0
    else { return nil }
    return current * 100 / max
  }

  private static var source: CFRunLoopSource?
  private static var onChange: (() -> Void)?

  /// Calls `onChange` whenever a power source changes (about each percent of
  /// charge, and on plugging in or out) until `unwatch()`.
  static func watch(_ onChange: @escaping () -> Void) {
    self.onChange = onChange
    guard source == nil else { return }
    let created = IOPSNotificationCreateRunLoopSource(
      { _ in MainActor.assumeIsolated { Battery.onChange?() } }, nil)
    guard let created = created?.takeRetainedValue() else { return }
    // Common modes, so it still fires while the menu is open.
    CFRunLoopAddSource(CFRunLoopGetMain(), created, .commonModes)
    source = created
  }

  static func unwatch() {
    if let source { CFRunLoopSourceInvalidate(source) }
    source = nil
    onChange = nil
  }

  /// The internal battery's description, if the Mac has one.
  private static func internalBattery(
    _ info: CFTypeRef = IOPSCopyPowerSourcesInfo().takeRetainedValue()
  ) -> [String: Any]? {
    let list = IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef]
    return list.lazy
      .compactMap {
        IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any]
      }
      .first { $0[kIOPSTypeKey] as? String == kIOPSInternalBatteryType }
  }
}
