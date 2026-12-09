import Foundation

struct StreamRestoreGuard: Equatable {
	private var deadline: TimeInterval?
	private var healthySince: TimeInterval?

	var isActive: Bool { deadline != nil }

	mutating func begin(at time: TimeInterval) {
		deadline = time + 20
		healthySince = nil
	}

	mutating func expire(at time: TimeInterval) {
		if let deadline, time >= deadline { self = StreamRestoreGuard() }
	}

	mutating func recordFailure() {
		healthySince = nil
	}

	mutating func recordHealthy(at time: TimeInterval) {
		guard isActive else { return }
		if healthySince == nil { healthySince = time }
		if time - healthySince! >= 1 { self = StreamRestoreGuard() }
	}
}
