//
//  main.swift
//  FramePeekCLI
//
//  Created by Oscar Nord on 2026-01-24.
//

import ArgumentParser
import FramePeekCore

@main
struct FramePeekCLI: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "framepeek-cli",
        abstract: "Analyze media files from the command line",
        version: MCPServer.serverVersion,
        subcommands: [AnalyzeCommand.self, MCPCommand.self],
        defaultSubcommand: AnalyzeCommand.self
    )
}
