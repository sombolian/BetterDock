import AppKit

/// Only with an invented store. The real setting is never read or written here.
@main struct InstantFillTests {
    final class Store: InstantFillStore {
        var value: AppleDockValue?
        var isLocked = false, isStubborn = false, canRemember = true
        var remembered: AppleDockValue?
        var log: [String] = []

        init(_ value: AppleDockValue?) { self.value = value }
        func write(_ value: AppleDockValue) {
            log.append("write")
            if !isStubborn { self.value = value }
        }
        func remember(_ value: AppleDockValue?) throws {
            log.append(value == nil ? "forget" : "remember")
            guard canRemember || value == nil else { throw InstantFillProblem.memory }
            remembered = value
        }
    }

    static func main() {
        // Exactly back to what was there: no key, an explicit no, even an odd value.
        for before in [AppleDockValue.absent, .flag(false), .integer(0), .text("NO")] {
            let store = Store(before), fill = InstantFill(store: store)
            precondition(!fill.isOn && store.log.isEmpty, "looking changes nothing")
            fill.set(true)
            precondition(fill.isOn && store.value == .flag(true) && store.remembered == before && store.log == ["remember", "write"])
            fill.set(true)
            precondition(store.log.count == 2 && store.remembered == before, "a second yes must not forget the first answer")
            // BetterDock was quit and opened again.
            let later = InstantFill(store: store)
            precondition(later.isOn)
            later.set(false)
            precondition(!later.isOn && store.value == before && store.remembered == nil && later.problem == nil)
        }

        // Reinstalled, with everything BetterDock knew gone; or turned on by someone else.
        for value in [AppleDockValue.flag(true), .integer(1)] {
            let store = Store(value), fill = InstantFill(store: store)
            precondition(fill.isOn)
            fill.set(false)
            precondition(!fill.isOn && store.value == .absent && fill.problem == nil)
        }
        // A memory that says "on" would leave the switch stuck.
        let odd = Store(.flag(true))
        odd.remembered = .flag(true)
        InstantFill(store: odd).set(false)
        precondition(odd.value == .absent)

        // Changed behind our back: the switch follows, and the next yes remembers what is there then.
        let shared = Store(.absent), fill = InstantFill(store: shared)
        fill.set(true)
        shared.value = .flag(false)
        fill.refresh()
        precondition(!fill.isOn)
        fill.set(true)
        fill.set(false)
        precondition(shared.value == .flag(false))

        // It can't be done: say so, change nothing, remember nothing.
        for spoil in [{ $0.isLocked = true }, { $0.isStubborn = true }, { $0.canRemember = false }, { $0.value = nil }] as [(Store) -> Void] {
            let store = Store(.absent), fill = InstantFill(store: store)
            spoil(store)
            let before = store.value
            fill.set(true)
            precondition(!fill.isOn && fill.problem != nil && store.value == before && store.remembered == nil)
        }
        let locked = Store(.absent), kept = InstantFill(store: locked)
        kept.set(true)
        locked.isLocked = true
        kept.set(false)
        precondition(kept.isOn && kept.problem != nil && locked.remembered == .absent, "still known for the next try")
        locked.isLocked = false
        kept.set(false)
        precondition(!kept.isOn && kept.problem == nil && locked.value == .absent)
        print("Instant fill tests passed")
    }
}
