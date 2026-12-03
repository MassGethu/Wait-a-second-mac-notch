import Foundation

/// Adds one row to an unchanged legacy snapshot, preserving all unrelated and unknown fields.
enum StudyLegacyHackathonAdd {
    static func payload(snapshot: [String: Any], accountID: String, expectedVersion: Int,
                        id: String, fields: [String: String]) -> [String: Any]? {
        guard snapshot["accountId"] as? String == accountID,
              snapshot["version"] as? Int == expectedVersion,
              snapshot["capabilities"] == nil,
              var state = snapshot["state"] as? [String: Any],
              var rows = state["hackathons"] as? [[String: Any]], !rows.isEmpty,
              !rows.contains(where: { $0["id"] as? String == id }) else { return nil }
        var row: [String: Any] = ["id": id, "archived": false, "createdAt": Date.now.ISO8601Format(),
                                  "idea": "", "notes": "", "deadline": "", "eventDate": "",
                                  "nextAction": "", "nextActionDate": ""]
        row.merge(fields) { _, new in new }
        rows.append(row)
        state["hackathons"] = rows
        return ["accountId": accountID, "baseVersion": expectedVersion, "state": state]
    }
}
