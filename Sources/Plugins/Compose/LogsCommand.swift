import ArgumentParser
import Foundation

struct LogsCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "logs",
        abstract: "Fetch container logs"
    )

    @Option(name: [.customShort("f"), .long], help: "Compose file path")
    var file: String?

    @Option(name: .shortAndLong, help: "Project name (defaults to directory name)")
    var project: String?

    @Flag(name: [.customShort("F"), .customLong("follow")], help: "Follow log output")
    var follow = false

    @Argument(help: "Service name (default: all)")
    var service: String?

    func run() throws {
        let (compose, dir) = try loadComposeFile(path: file)
        let projectName = inferProjectName(composeDir: dir, override: project)

        let targets: [String]
        if let svc = service {
            targets = [svc]
        } else {
            targets = topologicalSort(compose.services)
        }

        for svcName in targets {
            guard let svc = compose.services[svcName] else { continue }
            let name = svc.container_name ?? containerName(project: projectName, service: svcName)
            var args = ["logs"]
            if follow { args.append("--follow") }
            if targets.count > 1 { print("==> \(name) <==") }
            args.append(name)
            runContainer(args)
        }
    }
}
