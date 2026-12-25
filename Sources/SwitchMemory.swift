import Foundation

/// Which volumes were switched off, and during which start of the Mac.
/// macOS mounts every disk when it starts, so without this a restart turns all switches on.
final class SwitchMemory {
    private let defaults: UserDefaults
    private let boot: String
    private let key = "switchedOff"

    init(defaults: UserDefaults = .standard, boot: String = SwitchMemory.currentBoot) {
        (self.defaults, self.boot) = (defaults, boot)
    }

    /// Volume UUID -> the start of the Mac in which it was switched off.
    private var switchedOff: [String: String] {
        get { defaults.dictionary(forKey: key) as? [String: String] ?? [:] }
        set { defaults.set(newValue, forKey: key) }
    }

    func rememberOff(_ uuid: String) { switchedOff[uuid] = boot }
    func forget(_ uuid: String) { switchedOff[uuid] = nil }

    /// False when it was switched off since the last start: then somebody has just mounted it on purpose.
    func wasOffBeforeRestart(_ uuid: String) -> Bool {
        switchedOff[uuid].map { $0 != boot } ?? false
    }

    static var currentBoot: String {
        var size = 0
        sysctlbyname("kern.bootsessionuuid", nil, &size, nil, 0)
        var text = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("kern.bootsessionuuid", &text, &size, nil, 0)
        return String(cString: text)
    }
}
