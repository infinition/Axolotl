import Foundation

// Only session IDs, state, host and numeric counters leave this helper.
func forward(_ input: [String: Any], client: String) {
    guard ["codex", "claude", "gemini", "cursor"].contains(client),
          let raw = (input["session_id"] ?? input["conversation_id"]) as? String,
          let id = UUID(uuidString: raw) else { return }
    let names = ["beforeSubmitPrompt": "UserPromptSubmit", "postToolUse": "PostToolUse", "stop": "Stop"]
    let hook = input["hook_event_name"] as? String ?? (input["cost"] == nil ? "" : "Metrics")
    let event = names[hook] ?? hook
    guard ["UserPromptSubmit", "PermissionRequest", "PostToolUse", "Stop", "Interrupt", "Notification", "Metrics"].contains(event) else { return }
    var info: [String: Any] = ["id": id.uuidString, "event": event]
    if let bundle = ProcessInfo.processInfo.environment["__CFBundleIdentifier"] {
        info["host"] = String(bundle.prefix(128))
    }
    let cost = input["cost"] as? [String: Any]
    if let usd = (cost?["total_cost_usd"] ?? input["total_cost_usd"]) as? Double, usd.isFinite, usd >= 0 {
        info["usd"] = usd
        if event == "Metrics" { print(usd.formatted(.currency(code: "USD"))) }
    }
    if let limits = input["rate_limits"] as? [String: Any] {
        for key in ["five_hour", "seven_day"] {
            if let window = limits[key] as? [String: Any], let used = window["used_percentage"] as? Double,
               (0...100).contains(used) { info[key] = used }
        }
    }
    let tokens = ["input_tokens", "output_tokens", "cache_read_tokens", "cache_write_tokens"]
        .compactMap { input[$0] as? Int }.filter { (0...1_000_000_000).contains($0) }.reduce(0,+)
    if tokens > 0 { info["tokens"] = tokens }
    DistributedNotificationCenter.default().postNotificationName(
        .init("com.infinition.Axolotl.session"), object: client, userInfo: info, deliverImmediately: true
    )
}

if let client = CommandLine.arguments.dropFirst().first,
   let data = try? FileHandle.standardInput.readToEnd(),
   let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
    forward(payload, client: client)
}
