import Foundation

// Forward only status and a validated session identifier. Never answer a permission prompt.
struct Event: Decodable {
    let hook_event_name: String
    let session_id: UUID
}

if let client = CommandLine.arguments.dropFirst().first, ["codex", "claude", "gemini"].contains(client),
   let data = try? FileHandle.standardInput.readToEnd(),
   let event = try? JSONDecoder().decode(Event.self, from: data),
   ["UserPromptSubmit", "PermissionRequest", "PostToolUse", "Stop", "Interrupt", "Notification"].contains(event.hook_event_name) {
    DistributedNotificationCenter.default().postNotificationName(
        .init("com.infinition.Axolotl.session"), object: client,
        userInfo: ["id": event.session_id.uuidString, "event": event.hook_event_name],
        deliverImmediately: true
    )
}
