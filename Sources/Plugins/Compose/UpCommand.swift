import ArgumentParser
import Foundation

struct UpCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "up",
        abstract: "Create and start containers"
    )

    @Flag(name: .shortAndLong, help: "Detach: run containers in the background")
    var detach = false

    @Option(name: [.customShort("f"), .long], help: "Compose file path")
    var file: String?

    @Option(name: .shortAndLong, help: "Project name (defaults to directory name)")
    var project: String?

    @Argument(help: "Services to start (default: all)")
    var services: [String] = []

    func run() throws {
        let (compose, dir) = try loadComposeFile(path: file)
        let projectName = inferProjectName(composeDir: dir, override: project)

        let order = topologicalSort(compose.services)
        let targets = services.isEmpty ? order : services.filter { order.contains($0) }

        for svcName in targets {
            guard let svc = compose.services[svcName] else { continue }
            let name = svc.container_name ?? containerName(project: projectName, service: svcName)

            // Build image if needed
            let image: String
            if let img = svc.image {
                image = img
            } else if let build = svc.build {
                image = "\(projectName)-\(svcName)"
                let ctx = build.context.hasPrefix("/")
                    ? build.context
                    : dir.appendingPathComponent(build.context).path
                var buildArgs = ["build", "-t", image]
                if let df = build.dockerfile { buildArgs += ["--file", df] }
                buildArgs.append(ctx)
                print("[+] Building \(image)...")
                let rc = runContainer(buildArgs)
                guard rc == 0 else {
                    fputs("Error: build failed for service '\(svcName)'\n", stderr)
                    throw ExitCode(rc)
                }
            } else {
                fputs("Error: service '\(svcName)' has no image or build\n", stderr)
                throw ExitCode(1)
            }

            var args: [String] = ["run"]
            if detach { args.append("--detach") }
            args += ["--name", name]
            args += ["--label", "com.docker.compose.project=\(projectName)"]
            args += ["--label", "com.docker.compose.service=\(svcName)"]

            for pair in svc.environment?.pairs ?? [] { args += ["--env", pair] }
            for port in svc.ports ?? [] where !port.spec.isEmpty { args += ["--publish", port.spec] }
            for vol in svc.volumes ?? [] { args += ["--volume", vol] }
            for cap in svc.cap_add ?? [] { args += ["--cap-add", cap] }
            for cap in svc.cap_drop ?? [] { args += ["--cap-drop", cap] }
            for pair in svc.labels?.pairs ?? [] { args += ["--label", pair] }
            if let u = svc.user { args += ["--user", u] }
            if let wd = svc.working_dir { args += ["--workdir", wd] }
            if let cpus = svc.cpus { args += ["--cpus", cpus.value] }
            if let mem = svc.mem_limit { args += ["--memory", mem] }
            if let shm = svc.shm_size { args += ["--shm-size", shm] }
            if let dns = svc.dns { for d in dns.items { args += ["--dns", d] } }
            if let ep = svc.entrypoint { args += ["--entrypoint", ep.items.joined(separator: " ")] }

            args.append(image)
            if let cmd = svc.command { args += cmd.items }

            print("[+] Starting \(name)...")
            let rc = runContainer(args)
            guard rc == 0 else {
                fputs("Error: failed to start '\(svcName)'\n", stderr)
                throw ExitCode(rc)
            }
        }
    }
}
