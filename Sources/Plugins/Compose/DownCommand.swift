import ArgumentParser
import Foundation

struct DownCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "down",
        abstract: "Stop and remove containers"
    )

    @Option(name: [.customShort("f"), .long], help: "Compose file path")
    var file: String?

    @Option(name: .shortAndLong, help: "Project name (defaults to directory name)")
    var project: String?

    @Argument(help: "Services to stop (default: all)")
    var services: [String] = []

    func run() throws {
        let (compose, dir) = try loadComposeFile(path: file)
        let projectName = inferProjectName(composeDir: dir, override: project)

        // Reverse topological order for teardown
        let order = topologicalSort(compose.services).reversed()
        let targets = services.isEmpty ? Array(order) : services.filter { order.contains($0) }

        for svcName in targets {
            guard let svc = compose.services[svcName] else { continue }
            let name = svc.container_name ?? containerName(project: projectName, service: svcName)
            print("[-] Stopping \(name)...")
            runContainer(["stop", name], quiet: true)
            runContainer(["rm", name], quiet: true)
        }
    }
}
