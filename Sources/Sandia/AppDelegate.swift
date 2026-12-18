import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let preferences = Preferences()
    private lazy var engine = Engine(preferences: preferences)
    private var menuController: MenuController?
    private var controlServer: ControlServer?
    private var signalSources: [DispatchSourceSignal] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        installSignalHandlers()
        preferences.pausedUntil = nil // a pause never survives a relaunch
        let control = ControlService(preferences: preferences, engine: engine)
        menuController = MenuController(engine: engine, preferences: preferences, control: control)
        do {
            let server = try ControlServer(service: control)
            server.start()
            controlServer = server
        } catch {
            NSLog("Sandia: could not prepare the control channel: \(error)")
        }
        engine.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        controlServer?.stop()
        engine.shutdown()
    }

    /// Restore colours on Ctrl-C and `kill -TERM`. (`kill -9` cannot be caught; use `Sandia --reset`.)
    private func installSignalHandlers() {
        for sig in [SIGINT, SIGTERM] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler { [weak self] in
                self?.engine.shutdown()
                exit(0)
            }
            source.resume()
            signalSources.append(source)
        }
    }
}
