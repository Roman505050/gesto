/// Something a hand does that the app reacts to. It is fed every camera frame, also those without hands.
protocol Gesture: AnyObject {
    var id: String { get }
    var isActive: Bool { get }
    func process(_ frame: HandFrame)
    func reset()
}
