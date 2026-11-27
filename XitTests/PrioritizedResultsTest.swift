import Foundation
import RundownSwiftTesting
import Testing
@testable import Xit

@Suite(.rundownPaths)
struct PrioritizedResultsTest: MainActorSwiftTestingSuite
{
  private enum OrderedChecks: String, CaseIterable
  {
    case first
    case second
    case third
  }

  private func resultsFixture(
      _ prepare: @escaping @Sendable (inout ProritizedResults<OrderedChecks>) -> Void
        = { _ in })
    -> Fixture<ProritizedResults<OrderedChecks>>
  {
    Fixture {
      var results = ProritizedResults<OrderedChecks>()

      prepare(&results)
      return results
    }
  }

  @Test
  func priorityOrder() throws
  {
    let firstFailure = NSError(domain: "PrioritizedResultsTest", code: 1)
    let secondFailure = NSError(domain: "PrioritizedResultsTest", code: 2)

    try spec("Prioritized results") {
      context("with no completed checks") {
        let checks = resultsFixture()

        it("has no error to report", using: checks) { results in
          #expect(results.firstError == nil)
        }

        it("has not succeeded", using: checks) { results in
          #expect(!results.allSucceeded)
        }
      }

      context("when the second check has failed") {
        context("while the first check is incomplete") {
          let checks = resultsFixture {
            $0.second = Result<Void, NSError>.failure(secondFailure)
          }

          it("withholds the later error", using: checks) { results in
            #expect(results.firstError == nil)
          }

          it("has not succeeded", using: checks) { results in
            #expect(!results.allSucceeded)
          }
        }

        context("after the first check succeeds") {
          let checks = resultsFixture {
            $0.second = Result<Void, NSError>.failure(secondFailure)
            $0.first = Result<Void, NSError>.success(())
          }

          it("reports the second check's error", using: checks) { results in
            #expect((results.firstError as NSError?)?.code == secondFailure.code)
          }
        }

        context("when the first check's success is replaced by failure") {
          let checks = resultsFixture {
            $0.second = Result<Void, NSError>.failure(secondFailure)
            $0.first = Result<Void, NSError>.success(())
            $0.first = Result<Void, NSError>.failure(firstFailure)
          }

          it("gives the earlier error priority", using: checks) { results in
            #expect((results.firstError as NSError?)?.code == firstFailure.code)
          }

          it("has not succeeded", using: checks) { results in
            #expect(!results.allSucceeded)
          }
        }
      }

      context("when every check succeeds") {
        let checks = resultsFixture {
          $0.second = Result<Void, NSError>.failure(secondFailure)
          $0.first = Result<Void, NSError>.success(())
          $0.first = Result<Void, NSError>.failure(firstFailure)
          $0.first = Result<Void, NSError>.success(())
          $0.second = Result<Void, NSError>.success(())
          $0.third = Result<Void, NSError>.success(())
        }

        it("has succeeded", using: checks) { results in
          #expect(results.allSucceeded)
        }

        it("has no error to report", using: checks) { results in
          #expect(results.firstError == nil)
        }
      }
    }
  }
}
