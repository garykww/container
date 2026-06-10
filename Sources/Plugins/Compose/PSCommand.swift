import ArgumentParser
import Foundation

struct PSCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "ps",
        abstract: "List containers for the project"
    )

    @Option(name: [.customShort("f"), .long], help: "Compose file path")
    var file: String?

    @Option(name: .shortAndLong, help: "Project name (defaults to directory name)")
    var project: String?

    func run() throws {
        let (compose, dir) = try loadComposeFile(path: file)
        let projectName = inferProjectName(composeDir: dir, override: project)

        let nameCol = 40
        let svcCol = 20
        let header = "NAME".padding(toLength: nameCol, withPad: " ", startingAt: 0)
            + "SERVICE".padding(toLength: svcCol, withPad: " ", startingAt: 0)
            + "STATUS"
        print(header)
        print(String(repeating: "-", count: header.count))

        for svcName in topologicalSort(compose.services) {
            guard let svc = compose.services[svcName] else { continue }
            let name = svc.container_name ?? containerName(project: projectName, service: svcName)

            // Inspect to get status; suppress errors for containers that don't exist yet
            let status: String
            if let out = captureContainer(["inspect", name]),
               let data = out.data(using: .utf8),
               let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
               let first = arr.first,
               let statusObj = first["status"] as? [String: Any],
               let st = statusObj["state"] as? String
            {
                status = st
            } else {
                status = "not created"
            }

            let row = name.padding(toLength: nameCol, withPad: " ", startingAt: 0)
                + svcName.padding(toLength: svcCol, withPad: " ", startingAt: 0)
                + status
            print(row)
        }
    }
}
