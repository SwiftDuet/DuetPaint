/// Lets the mouse activate a document's window once after it was over a tool window.
///
/// The application has one ticket for all of its windows: a tool window gives it, and the next document window that
/// the mouse enters spends it. There is never more than one, however many tool windows the mouse goes over.
@MainActor
final class HoverTicket {
    private var isHeld = false

    /// The mouse entered a tool window.
    func gain() {
        isHeld = true
    }

    /// The mouse entered a document window. Returns whether there was a ticket, which is now gone.
    func spend() -> Bool {
        defer { isHeld = false }
        return isHeld
    }
}
