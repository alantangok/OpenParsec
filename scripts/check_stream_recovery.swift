import Foundation

@main
struct CheckStreamRecovery {
	static func main() {
		var restore = StreamRestoreGuard()
		precondition(!restore.isActive)
		restore.begin(at: 100)
		precondition(restore.isActive, "PiP restore must cover the stream before the first poll")
		restore.expire(at: 119.9)
		precondition(restore.isActive)
		restore.expire(at: 120)
		precondition(!restore.isActive, "A stalled restore must not leave the menu covered forever")
		restore.begin(at: 200)
		restore.recordHealthy(at: 200.5)
		restore.recordHealthy(at: 201.4)
		precondition(restore.isActive, "One healthy second is required before revealing the stream")
		restore.recordFailure()
		restore.recordHealthy(at: 201.5)
		precondition(restore.isActive, "A failure must restart the healthy second")
		restore.recordHealthy(at: 202.5)
		precondition(!restore.isActive)
		print("Stream recovery regression checks passed")
	}
}
