import ArgumentParser

struct ComposeCommand: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "compose",
        abstract: "Run multi-container applications from a Compose file",
        subcommands: [UpCommand.self, DownCommand.self, PSCommand.self, LogsCommand.self]
    )
}

ComposeCommand.main()
