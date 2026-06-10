import Foundation
import Yams

// MARK: - File loading

enum ComposeError: Error, CustomStringConvertible {
    case fileNotFound(String)
    case noImage(String)
    case runFailed(Int32)

    var description: String {
        switch self {
        case .fileNotFound(let p): return "Compose file not found: \(p)"
        case .noImage(let s): return "Service '\(s)' has no image or build context"
        case .runFailed(let c): return "container exited with status \(c)"
        }
    }
}

func loadComposeFile(path: String?) throws -> (file: ComposeFile, dir: URL) {
    let fm = FileManager.default
    let cwd = URL(fileURLWithPath: fm.currentDirectoryPath)

    let candidates = path.map { [$0] } ?? ["compose.yaml", "compose.yml", "docker-compose.yaml", "docker-compose.yml"]
    for candidate in candidates {
        let url = candidate.hasPrefix("/") ? URL(fileURLWithPath: candidate) : cwd.appendingPathComponent(candidate)
        if fm.fileExists(atPath: url.path),
           let contents = try? String(contentsOf: url, encoding: .utf8)
        {
            let decoded = try YAMLDecoder().decode(ComposeFile.self, from: contents)
            return (decoded, url.deletingLastPathComponent())
        }
    }
    throw ComposeError.fileNotFound(path ?? "compose.yml / docker-compose.yml")
}

func inferProjectName(composeDir: URL, override: String?) -> String {
    if let name = override, !name.isEmpty { return name }
    let dir = composeDir.lastPathComponent
    // Normalize: lowercase, replace non-alnum with -
    let normalized = dir.lowercased().unicodeScalars.map { c in
        CharacterSet.alphanumerics.contains(c) ? Character(c) : Character("-")
    }
    return String(normalized).trimmingCharacters(in: CharacterSet(charactersIn: "-"))
}

func containerName(project: String, service: String) -> String {
    "\(project)-\(service)-1"
}

// MARK: - Dependency ordering

func topologicalSort(_ services: [String: ComposeService]) -> [String] {
    var result: [String] = []
    var visited = Set<String>()

    func visit(_ name: String) {
        guard !visited.contains(name) else { return }
        visited.insert(name)
        if let deps = services[name]?.depends_on?.services {
            for dep in deps { visit(dep) }
        }
        result.append(name)
    }

    for name in services.keys.sorted() { visit(name) }
    return result
}

// MARK: - Container subprocess runner

let containerBin: String = {
    // Prefer the installed binary; fall back to PATH
    let installed = "/usr/local/bin/container"
    return FileManager.default.fileExists(atPath: installed) ? installed : "container"
}()

@discardableResult
func runContainer(_ args: [String], quiet: Bool = false) -> Int32 {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: containerBin)
    p.arguments = args
    if quiet {
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
    }
    try? p.run()
    p.waitUntilExit()
    return p.terminationStatus
}

func captureContainer(_ args: [String]) -> String? {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: containerBin)
    p.arguments = args
    let pipe = Pipe()
    p.standardOutput = pipe
    p.standardError = FileHandle.nullDevice
    try? p.run()
    p.waitUntilExit()
    guard p.terminationStatus == 0 else { return nil }
    return String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)
}
