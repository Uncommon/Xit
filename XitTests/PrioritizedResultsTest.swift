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

  @Test
  func priorityOrder() throws
  {
    var results = ProritizedResults<OrderedChecks>()
    let firstFailure = NSError(domain: "PrioritizedResultsTest", code: 1)
    let secondFailure = NSError(domain: "PrioritizedResultsTest", code: 2)

    try spec("Prioritized results") {
      // Each direct child is a scenario. Nested contexts deliberately advance
      // that scenario's state; the examples themselves only inspect it.
      beforeEach("start a fresh scenario") {
        results = ProritizedResults<OrderedChecks>()
      }

      context("with no completed checks") {
        it("has no error to report") {
          #expect(results.firstError == nil)
        }

        it("has not succeeded") {
          #expect(!results.allSucceeded)
        }
      }

      context("when the second check fails before the first completes") {
        beforeAll {
          results.second = Result<Void, NSError>.failure(secondFailure)
        }

        it("withholds the later error") {
          #expect(results.firstError == nil)
        }

        it("has not succeeded") {
          #expect(!results.allSucceeded)
        }

        context("after the first check succeeds") {
          beforeAll {
            results.first = Result<Void, NSError>.success(())
          }

          it("reports the second check's error") {
            #expect((results.firstError as NSError?)?.code == secondFailure.code)
          }

          context("when the first check subsequently fails") {
            beforeAll {
              results.first = Result<Void, NSError>.failure(firstFailure)
            }

            it("gives the earlier error priority") {
              #expect((results.firstError as NSError?)?.code == firstFailure.code)
            }

            it("has not succeeded") {
              #expect(!results.allSucceeded)
            }
          }
        }
      }

      context("when every check succeeds") {
        beforeAll {
          results.first = Result<Void, NSError>.success(())
          results.second = Result<Void, NSError>.success(())
          results.third = Result<Void, NSError>.success(())
        }

        it("has succeeded") {
          #expect(results.allSucceeded)
        }

        it("has no error to report") {
          #expect(results.firstError == nil)
        }
      }
    }
  }
}
