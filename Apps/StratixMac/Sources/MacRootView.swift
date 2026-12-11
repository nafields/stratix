// MacRootView.swift
// Chooses the main-window surface from the shared session auth state.
//

import SwiftUI
import StratixCore

struct MacRootView: View {
    @Environment(SessionController.self) private var sessionController

    var body: some View {
        switch sessionController.authState {
        case .unknown:
            ProgressView("Starting…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)

        case .unauthenticated:
            MacSignInView()

        case .authenticating(let info):
            MacDeviceCodeView(info: info)

        case .authenticated:
            MacConsoleListView()
        }
    }
}
