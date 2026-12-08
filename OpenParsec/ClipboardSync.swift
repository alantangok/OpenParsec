import UIKit
import ParsecSDK
import os

// Mirrors text between UIPasteboard and the host over user data ID 7, which the stock host
// handles in both directions when its app_copy_paste setting allows it.
final class ClipboardSync {
	static let shared = ClipboardSync()

	// The SDK warns that its message channel is not meant for bulk data.
	private let maxTextBytes = 1 << 20
	private let pollInterval: TimeInterval = 1
	// Universal Clipboard echoes a host copy back to this device, bumping changeCount again.
	private let echoWindow: TimeInterval = 3
	private var timer: Timer?
	// Every pasteboard read shows the system paste notice, so read only once the count settles.
	private var pendingChangeCount: Int?
	private var lastReceivedAt = Date.distantPast
	private var lastSyncedText: String?

	// Persisted so a copy made before launching the app still reaches the host, while an
	// unchanged pasteboard does not overwrite the host clipboard on every connection.
	private var lastChangeCount = UserDefaults.standard.integer(forKey: "lastClipboardChangeCount") {
		didSet { UserDefaults.standard.set(lastChangeCount, forKey: "lastClipboardChangeCount") }
	}

	func start() {
		stop()
		// Polling because UIPasteboard.changedNotification misses copies made in other apps.
		timer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
			self?.sendIfChanged()
		}
		sendIfChanged()
	}

	func stop() {
		timer?.invalidate()
		timer = nil
	}

	func receive(_ text: String) {
		// Off by default because the host would otherwise overwrite the local clipboard.
		guard SettingsHandler.clipboardSync else { return }
		DispatchQueue.main.async {
			UIPasteboard.general.string = text
			self.lastChangeCount = UIPasteboard.general.changeCount
			self.lastReceivedAt = Date()
			self.lastSyncedText = text
		}
	}

	private func sendIfChanged() {
		guard SettingsHandler.clipboardSync else { return }
		let pasteboard = UIPasteboard.general
		let changeCount = pasteboard.changeCount
		guard changeCount != lastChangeCount,
			UIApplication.shared.applicationState == .active,
			CParsec.getStatus() == PARSEC_OK else { return }

		// Changes right after a host copy are its echo; mark them seen without reading.
		if Date().timeIntervalSince(lastReceivedAt) < echoWindow {
			lastChangeCount = changeCount
			pendingChangeCount = nil
			return
		}
		// A single copy can bump the count several times; wait one poll for it to settle.
		guard pendingChangeCount == changeCount else {
			pendingChangeCount = changeCount
			return
		}
		pendingChangeCount = nil

		// Mark it seen before reading, so a declined paste prompt is not repeated every poll.
		lastChangeCount = changeCount
		guard pasteboard.hasStrings, let text = pasteboard.string, text != lastSyncedText else { return }
		lastSyncedText = text

		let data = Data(text.utf8)
		guard data.count <= maxTextBytes else {
			os_log("%{public}@", log: sdkLog, "[clipboard] skipped \(data.count) bytes")
			return
		}
		CParsec.sendUserData(type: .clipboard, message: data)
	}
}
