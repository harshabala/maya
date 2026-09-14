import Foundation

/// Speaks newline-delimited JSON-RPC to `maya-daemon --stdio`.
/// Never opens `/dev/cu.usbmodem*`.
struct CoreClient {
    func helloRequest() -> String {
        #"{"jsonrpc":"2.0","id":1,"method":"core.hello","params":{}}"# + "\n"
    }

    func replayLoadRequest(path: String) -> String {
        let escaped = path.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        return #"{"jsonrpc":"2.0","id":2,"method":"replay.load","params":{"source":"replay","path":"\#(escaped)"}}"# + "\n"
    }
}
