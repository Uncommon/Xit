import Rundown
import XCTest
@testable import Xit

final class ConfigTest: Rundown.TestCase
{
  @MainActor
  func testValues() throws
  {
    try spec("Dictionary configuration") {
      valueExamples("with strings", values: ("value1", "value2"),
                    read: { $0[$1] }, write: { $0[$1] = $2 })
      valueExamples("with integers", values: (1, 2),
                    read: { $0[$1] }, write: { $0[$1] = $2 })
      valueExamples("with booleans", values: (true, false),
                    read: { $0[$1] }, write: { $0[$1] = $2 })
    }
  }

  @MainActor
  private func valueExamples<Value: ConfigValueType>(
      _ name: String, values: (Value, Value),
      read: @escaping @MainActor (DictionaryConfig, String) -> Value?,
      write: @escaping @MainActor (DictionaryConfig, String, Value) -> Void)
    -> ExampleGroup<SyncMainCall>
  {
    let configuration = MainActorFixture {
      let config = DictionaryConfig()

      config.set(value: values.0, for: "key1")
      write(config, "key2", values.1)
      return config
    }

    return context(name) {

      it("reads both values through the typed subscript",
         using: configuration) { config in
        XCTAssertEqual(read(config, "key1"), values.0)
        XCTAssertEqual(read(config, "key2"), values.1)
      }

      it("reads both values through the generic accessor",
         using: configuration) { config in
        let first: Value? = config.value(for: "key1")
        let second: Value? = config.value(for: "key2")

        XCTAssertEqual(first, values.0)
        XCTAssertEqual(second, values.1)
      }

      it("returns nil for a missing key through either accessor",
         using: configuration) { config in
        let missing: Value? = config.value(for: "missing")

        XCTAssertNil(read(config, "missing"))
        XCTAssertNil(missing)
      }
    }
  }
}
