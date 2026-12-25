import AppIntents
import AppKit

// What a switch in Control Center shows, without Control Center. verify.sh compiles this together with
// the sources of the extension and lets the program start here, in the folder of the project.
@_cdecl("verifyControls") func verifyControls() -> Int32 {
    Task { @MainActor in
        var faults = 0
        let translated = NSDictionary(contentsOfFile: "Resources/en.lproj/Localizable.strings") ?? [:]
        func expect(_ what: String, _ disk: ShownDisk, _ wanted: String) {
            func look(_ isOn: Bool) -> String { "\(disk.icon(isOn: isOn)), \(disk.text(isOn: isOn))" }
            let shown = "\(disk.entity.name): on \(look(true)); off \(look(false)); \(disk.canSwitch ? "can be pressed" : "disabled")"
            if shown != wanted { print("FAIL: \(what) shows \"\(shown)\", not \"\(wanted)\""); faults += 1 }
            for isOn in [true, false] where translated[disk.text(isOn: isOn)] == nil {
                print("FAIL: \(what) has a text that is not in Localizable.strings: \(disk.text(isOn: isOn))")
                faults += 1
            }
        }
        let provider = DiskProvider()
        let nothing = ChooseDisk()
        // A disk may really have this name, and the letters that go with it. No disk has this UUID.
        let named = ChooseDisk()
        named.disk = DiskEntity(uuid: "00000000-0000-0000-0000-000000000000", name: "Choose a disk")
        do {
            expect("a switch without a disk", try await provider.currentValue(configuration: nothing),
                   "Choose a disk: on disk.on, Connected; off disk.off, Disconnected; disabled")
            expect("a switch with an unplugged disk", try await provider.currentValue(configuration: named),
                   "Choose a disk: on disk.on.ca, Not plugged in; off disk.off.ca, Not plugged in; disabled")
            // Control Center shows the other position from a press until it has read the switch again:
            // that one is the disk still switching.
            expect("the gallery", provider.previewValue(configuration: nothing),
                   "Choose a disk: on disk.on, Connected; off disk.switching, Disconnecting…; can be pressed")
            expect("a switch with a disk", provider.previewValue(configuration: named),
                   "Choose a disk: on disk.on.ca, Connected; off disk.switching, Disconnecting…; can be pressed")
            expect("a switch with a connected disk", ShownDisk(chosen: named.disk, state: .on),
                   "Choose a disk: on disk.on.ca, Connected; off disk.switching, Disconnecting…; can be pressed")
            expect("a switch with a disconnected disk", ShownDisk(chosen: named.disk, state: .off),
                   "Choose a disk: on disk.switching, Connecting…; off disk.off.ca, Disconnected; can be pressed")
        } catch {
            print("FAIL: \(error)")
            faults += 1
        }
        // The bolt of a disk still switching fills through Apple's variable colour effect, and that "affect[s] only
        // symbols containing variable color layers". So the symbol of the built extension, drawn off screen at
        // rising values, has to light up part by part from the bottom, and to be whole when no effect plays.
        let side = 96
        let controls = Bundle(path: FileManager.default.currentDirectoryPath + "/build/DiskSwitch.app/Contents/PlugIns/DiskSwitchControls.appex")
        func drawn(_ value: Double?) -> [Int] {
            let symbol = value.map { NSImage(symbolName: "disk.switching", bundle: controls, variableValue: $0) } ?? controls?.image(forResource: "disk.switching")
            guard let image = symbol?.withSymbolConfiguration(.init(pointSize: 40, weight: .regular)),
                  let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                             isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0), let data = rep.bitmapData else { return [] }
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
            image.draw(in: CGRect(x: (CGFloat(side) - image.size.width) / 2, y: (CGFloat(side) - image.size.height) / 2, width: image.size.width, height: image.size.height))
            NSGraphicsContext.current = nil
            return (0..<side * side).map { Int(data[($0 / side) * rep.bytesPerRow + ($0 % side) * 4 + 3]) }
        }
        let whole = drawn(nil), steps = [0, 0.1, 0.3, 0.6, 0.8].map(drawn)
        if whole.isEmpty || steps.contains([]) {
            print("FAIL: the built extension has no symbol disk.switching to draw")
            faults += 1
        } else {
            // Where each part lies: the rows, counted from the top, of the points that a step lights up.
            let parts = zip(steps, steps.dropFirst()).map { before, after -> Int in
                let lit = (0..<side * side).filter { after[$0] > before[$0] + 8 }
                return lit.isEmpty ? -1 : lit.reduce(0) { $0 + $1 / side } / lit.count
            }
            if parts.contains(-1) || parts != parts.sorted(by: >) || Set(parts).count != parts.count {
                print("FAIL: the bolt of disk.switching does not light up in four parts from the bottom (rows of the parts: \(parts))")
                faults += 1
            }
            if steps[4] != whole || drawn(1) != whole {
                print("FAIL: disk.switching is not whole when no effect plays")
                faults += 1
            }
        }
        exit(faults == 0 ? 0 : 1)
    }
    dispatchMain()
}
