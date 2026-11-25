import Combine
import Foundation
import RundownSwiftTesting
import Synchronization
import Testing
@testable import Xit

struct TaskQueueTest: SwiftTestingSuite
{
  @Test
  func taskQueue() async throws
  {
    let queues = AsyncFixture {
      TaskQueue(id: UUID().uuidString)
    } cleanup: { queue in
      await Task.detached {
        queue.wait()
        queue.shutDown()
      }.value
    }

    try await spec("Task queue") {
      context("while running work", .concurrent) {
        for asynchronous in [false, true] {
          let kind = asynchronous ? "async" : "sync"

          it("publishes busy then idle for \(kind) work",
             using: queues) { queue in
            let states = Mutex<[Bool]>([])
            let sink = queue.busyPublisher.sink { state in
              states.withLock { $0.append(state) }
            }

            defer { sink.cancel() }

            // Both entry points must be submitted before waiting on the queue.
            await MainActor.run {
              if asynchronous {
                queue.executeAsync {}
              }
              else {
                queue.executeOffMainThread {}
              }
            }
            await Task.detached { queue.wait() }.value

            let captured = states.withLock { $0 }
            let firstBusy = try #require(captured.firstIndex(of: true))
            let lastIdle = try #require(captured.lastIndex(of: false))

            #expect(lastIdle > firstBusy)
          }
        }
      }

      context("after shutdown") {
        it("rejects synchronous work submitted from the main thread",
           using: queues) { queue in
          queue.shutDown()
          _ = await MainActor.run {
            #expect(throws: TaskQueue.Error.self) {
              try queue.syncOffMainThread { 1 }
            }
          }
        }

        it("does not execute newly submitted async work",
           using: queues) { queue in
          let executed = Mutex(false)

          queue.shutDown()
          queue.executeAsync {
            executed.withLock { $0 = true }
          }
          await Task.detached { queue.wait() }.value

          #expect(!executed.withLock { $0 })
        }
      }
    }
  }
}
