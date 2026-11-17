import AppKit
import CoreGraphics
import Foundation

private struct BrightnessBaseline: Codable {
    let name: String
    let value: DisplayBrightnessValue
}

private struct BrightnessOperationResult {
    let active: Bool
    let issues: [String]
}

private func brightnessDisplayReconfigurationCallback(
    _ display: CGDirectDisplayID,
    _ flags: CGDisplayChangeSummaryFlags,
    _ userInfo: UnsafeMutableRawPointer?
) {
    guard !flags.contains(.beginConfigurationFlag), let userInfo else { return }
    let controller = Unmanaged<BrightnessController>.fromOpaque(userInfo).takeUnretainedValue()
    DispatchQueue.main.async {
        controller.scheduleDisplayRefresh()
    }
}

final class BrightnessController {
    var onChange: (() -> Void)?
    var onError: ((String) -> Void)?

    private(set) var isActive = false
    private(set) var isTransitioning = false
    private(set) var issueDescription: String?

    private let queue = DispatchQueue(label: "com.twelvebits.KeepAwake.brightness", qos: .userInitiated)
    private let defaults = UserDefaults.standard
    private let baselinesKey = "minimumBrightnessBaselines"
    private let recoveryKey = "minimumBrightnessRecoveryNeeded"
    private var baselines: [String: BrightnessBaseline] = [:]
    private var recoveryNeeded = false
    private var desiredActive = false
    private var needsDisplayRefresh = false
    private var refreshTimer: Timer?
    private var displayChangeSuppressionDeadline = Date.distantPast
    private var workspaceObservers: [NSObjectProtocol] = []
    private var isRegisteredForDisplayChanges = false

    init() {
        if let data = defaults.data(forKey: baselinesKey),
           let saved = try? JSONDecoder().decode([String: BrightnessBaseline].self, from: data) {
            baselines = saved
        }
        recoveryNeeded = defaults.bool(forKey: recoveryKey) || !baselines.isEmpty
    }

    func start() {
        registerForDisplayChanges()
        guard recoveryNeeded || !baselines.isEmpty else { return }
        desiredActive = false
        reconcile(userInitiated: false, force: true)
    }

    func toggleMinimumBrightness() {
        desiredActive.toggle()
        issueDescription = nil
        reconcile(userInitiated: true, force: false)
    }

    func scheduleDisplayRefresh() {
        guard Date() >= displayChangeSuppressionDeadline else { return }
        refreshTimer?.invalidate()
        let timer = Timer(timeInterval: 0.75, repeats: false) { [weak self] _ in
            guard let self else { return }
            guard Date() >= self.displayChangeSuppressionDeadline else {
                self.needsDisplayRefresh = false
                return
            }
            self.needsDisplayRefresh = true
            self.reconcile(userInitiated: false, force: true)
        }
        RunLoop.main.add(timer, forMode: .common)
        refreshTimer = timer
    }

    func restoreForTermination() {
        refreshTimer?.invalidate()
        for observer in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
        }
        workspaceObservers.removeAll()
        if isRegisteredForDisplayChanges {
            CGDisplayRemoveReconfigurationCallback(
                brightnessDisplayReconfigurationCallback,
                Unmanaged.passUnretained(self).toOpaque()
            )
            isRegisteredForDisplayChanges = false
        }
        desiredActive = false
        let names = displayNames()
        queue.sync {
            let discovery = DisplayDiscovery.discover(names: names)
            _ = restoreDisplays(discovery.displays)
        }
        isActive = false
    }

    private func reconcile(userInitiated: Bool, force: Bool) {
        if isTransitioning {
            needsDisplayRefresh = needsDisplayRefresh || force
            return
        }
        if !force, desiredActive == isActive {
            onChange?()
            return
        }

        refreshTimer?.invalidate()
        isTransitioning = true
        displayChangeSuppressionDeadline = Date().addingTimeInterval(2)
        needsDisplayRefresh = false
        onChange?()
        let names = displayNames()
        let shouldActivate = desiredActive
        let shouldReapply = force && isActive

        queue.async { [weak self] in
            guard let self else { return }
            let discovery = DisplayDiscovery.discover(names: names)
            let result: BrightnessOperationResult
            if shouldActivate || shouldReapply {
                result = self.applyMinimum(discovery: discovery)
                if !result.active, !self.baselines.isEmpty {
                    _ = self.restoreDisplays(discovery.displays)
                }
            } else {
                result = self.restoreDisplays(discovery.displays)
            }

            DispatchQueue.main.async {
                self.isTransitioning = false
                self.displayChangeSuppressionDeadline = Date().addingTimeInterval(0.5)
                self.isActive = result.active
                if !self.isActive, self.desiredActive {
                    self.desiredActive = false
                }
                self.issueDescription = result.issues.isEmpty ? nil : result.issues.joined(separator: "；")
                self.onChange?()
                if userInitiated, !result.issues.isEmpty {
                    self.onError?("部分显示器未能完成亮度切换：\(self.issueDescription ?? "")")
                }
                if self.needsDisplayRefresh || self.desiredActive != self.isActive {
                    let refresh = self.needsDisplayRefresh
                    self.needsDisplayRefresh = false
                    self.reconcile(userInitiated: false, force: refresh)
                }
            }
        }
    }

    private func applyMinimum(discovery: DisplayDiscoveryResult) -> BrightnessOperationResult {
        var issues = discovery.unsupportedNames.map { "\($0)不支持亮度控制" }
        var writableDisplays: [ManagedDisplay] = []

        for display in discovery.displays {
            if case .gamma = display.backend {
                writableDisplays.append(display)
                continue
            }
            if baselines[display.persistentID] == nil {
                guard let value = display.backend.read() else {
                    issues.append("无法读取\(display.name)的当前亮度")
                    continue
                }
                baselines[display.persistentID] = BrightnessBaseline(name: display.name, value: value)
            }
            writableDisplays.append(display)
        }

        if !writableDisplays.isEmpty {
            recoveryNeeded = true
            persistRecoveryState()
        }

        var successCount = 0
        for display in writableDisplays {
            if display.backend.setMinimum() {
                successCount += 1
            } else {
                issues.append("无法降低\(display.name)的亮度")
            }
        }

        if discovery.displays.isEmpty, discovery.unsupportedNames.isEmpty {
            issues.append("未找到可用显示器")
        }
        if successCount == 0, !writableDisplays.isEmpty {
            issues.append("没有显示器成功进入最低亮度模式")
        }
        return BrightnessOperationResult(active: successCount > 0, issues: issues)
    }

    private func restoreDisplays(_ displays: [ManagedDisplay]) -> BrightnessOperationResult {
        var issues: [String] = []
        for display in displays {
            if case .gamma(let displayID) = display.backend,
               !GammaController.restore(displayID: displayID) {
                issues.append("无法恢复\(display.name)的画面亮度")
            }
        }
        let displaysByID = Dictionary(displays.map { ($0.persistentID, $0) }, uniquingKeysWith: { first, _ in first })

        for (persistentID, baseline) in baselines {
            guard let display = displaysByID[persistentID] else {
                issues.append("\(baseline.name)尚未连接或不可控制，等待恢复")
                continue
            }
            if display.backend.restore(baseline.value) {
                baselines.removeValue(forKey: persistentID)
            } else {
                issues.append("无法恢复\(display.name)的亮度")
            }
        }

        recoveryNeeded = !baselines.isEmpty
        persistRecoveryState()
        return BrightnessOperationResult(active: false, issues: issues)
    }

    private func persistRecoveryState() {
        if baselines.isEmpty {
            defaults.removeObject(forKey: baselinesKey)
        } else if let data = try? JSONEncoder().encode(baselines) {
            defaults.set(data, forKey: baselinesKey)
        }
        defaults.set(recoveryNeeded, forKey: recoveryKey)
    }

    private func displayNames() -> [CGDirectDisplayID: String] {
        var names: [CGDirectDisplayID: String] = [:]
        for screen in NSScreen.screens {
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                continue
            }
            names[CGDirectDisplayID(number.uint32Value)] = screen.localizedName
        }
        return names
    }

    private func registerForDisplayChanges() {
        guard !isRegisteredForDisplayChanges else { return }
        let status = CGDisplayRegisterReconfigurationCallback(
            brightnessDisplayReconfigurationCallback,
            Unmanaged.passUnretained(self).toOpaque()
        )
        isRegisteredForDisplayChanges = status == .success

        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
            let observer = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.scheduleDisplayRefresh()
            }
            workspaceObservers.append(observer)
        }
    }
}
