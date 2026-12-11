// StreamContext.swift
// Defines the stream launch target shared by every stream entry point (cloud library, consoles, macOS shell).
//

import Foundation
import StratixModels
import XCloudAPI

/// Represents the currently active stream launch target for cloud and home-console entry paths.
enum StreamContext: Identifiable {
    enum ID: Hashable {
        case cloud(TitleID)
        case home(consoleID: String)
    }

    case cloud(titleId: TitleID)
    case home(console: RemoteConsole)

    /// Produces a stable stream identity for routing, presentation, and cover presentation state.
    var id: ID {
        switch self {
        case .cloud(let titleId): return .cloud(titleId)
        case .home(let console): return .home(consoleID: console.serverId)
        }
    }
}
