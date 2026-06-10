import Foundation
import Yams

// MARK: - Flexible YAML leaf types

struct StringOrArray: Decodable, Sendable {
    let items: [String]

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self) {
            items = [s]
        } else {
            items = (try? c.decode([String].self)) ?? []
        }
    }
}

// Handles environment / labels as either ["KEY=val"] list or {KEY: val} dict.
struct EnvMap: Decodable, Sendable {
    let pairs: [String]

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let list = try? c.decode([String].self) {
            pairs = list
            return
        }
        // Dict — values may be strings, numbers, bools, or null.
        struct AnyVal: Decodable {
            let s: String?
            init(from decoder: Decoder) throws {
                let c = try decoder.singleValueContainer()
                if let v = try? c.decode(String.self) { s = v }
                else if let v = try? c.decode(Int.self) { s = String(v) }
                else if let v = try? c.decode(Double.self) { s = String(v) }
                else if let v = try? c.decode(Bool.self) { s = String(v) }
                else { s = nil }
            }
        }
        if let dict = try? c.decode([String: AnyVal].self) {
            pairs = dict.sorted { $0.key < $1.key }.map { k, v in
                v.s.map { "\(k)=\($0)" } ?? k
            }
            return
        }
        pairs = []
    }
}

struct DependsOn: Decodable, Sendable {
    let services: [String]

    struct Condition: Decodable, Sendable { let condition: String? }

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let list = try? c.decode([String].self) {
            services = list
        } else {
            let dict = (try? c.decode([String: Condition].self)) ?? [:]
            services = dict.keys.sorted()
        }
    }
}

struct CPUValue: Decodable, Sendable {
    let value: String
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let d = try? c.decode(Double.self) { value = String(d) }
        else { value = try c.decode(String.self) }
    }
}

// Ports may be strings "8080:80" or bare integers 8080.
struct PortSpec: Decodable, Sendable {
    let spec: String
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self) { spec = s }
        else if let i = try? c.decode(Int.self) { spec = "\(i):\(i)" }
        else { spec = "" }
    }
}

// MARK: - Compose model

struct ComposeService: Decodable, Sendable {
    var image: String?
    var build: BuildConfig?
    var command: StringOrArray?
    var entrypoint: StringOrArray?
    var environment: EnvMap?
    var ports: [PortSpec]?
    var volumes: [String]?
    var depends_on: DependsOn?
    var labels: EnvMap?
    var container_name: String?
    var user: String?
    var working_dir: String?
    var cpus: CPUValue?
    var mem_limit: String?
    var cap_add: [String]?
    var cap_drop: [String]?
    var shm_size: String?
    var dns: StringOrArray?

    struct BuildConfig: Decodable, Sendable {
        var context: String
        var dockerfile: String?

        init(from decoder: Decoder) throws {
            // build: "./path"  OR  build: {context: ..., dockerfile: ...}
            if let c = try? decoder.singleValueContainer(), let s = try? c.decode(String.self) {
                context = s; dockerfile = nil; return
            }
            let c = try decoder.container(keyedBy: CodingKeys.self)
            context = try c.decodeIfPresent(String.self, forKey: .context) ?? "."
            dockerfile = try c.decodeIfPresent(String.self, forKey: .dockerfile)
        }
        enum CodingKeys: String, CodingKey { case context, dockerfile }
    }
}

struct ComposeFile: Decodable, Sendable {
    let version: String?
    let services: [String: ComposeService]

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(String.self, forKey: .version)
        services = (try c.decodeIfPresent([String: ComposeService].self, forKey: .services)) ?? [:]
    }
    enum CodingKeys: String, CodingKey { case version, services }
}
