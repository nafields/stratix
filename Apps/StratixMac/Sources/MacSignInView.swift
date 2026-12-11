// MacSignInView.swift
// Microsoft device-code sign-in for macOS: start sign-in, then show the code with
// copy / open-in-browser actions while StratixCore polls for authorization.
//

import AppKit
import SwiftUI
import StratixCore
import XCloudAPI

struct MacSignInView: View {
    @Environment(SessionController.self) private var sessionController
    @State private var isStarting = false

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "gamecontroller.fill")
                .font(.system(size: 48))
                .foregroundStyle(.green)
            Text("Stratix")
                .font(.largeTitle.bold())
            Text("Stream your Xbox to this Mac.")
                .foregroundStyle(.secondary)

            if let error = sessionController.lastAuthError {
                Text(error)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }

            Button {
                isStarting = true
                Task {
                    await sessionController.beginSignIn()
                    isStarting = false
                }
            } label: {
                Text("Sign in with Microsoft")
                    .frame(minWidth: 200)
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
            .disabled(isStarting)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct MacDeviceCodeView: View {
    let info: DeviceCodeInfo
    @State private var didCopy = false

    private var signInURL: URL? {
        URL(string: info.verificationUriComplete ?? info.verificationUri)
    }

    var body: some View {
        VStack(spacing: 20) {
            Text("Sign in with Microsoft")
                .font(.title.bold())

            Text("Go to **\(info.verificationUri)** and enter this code:")
                .multilineTextAlignment(.center)

            Text(info.userCode)
                .font(.system(size: 44, weight: .bold, design: .monospaced))
                .textSelection(.enabled)
                .padding(.vertical, 6)

            HStack(spacing: 12) {
                Button(didCopy ? "Copied" : "Copy Code") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(info.userCode, forType: .string)
                    didCopy = true
                }

                Button("Copy Code & Open Browser") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(info.userCode, forType: .string)
                    didCopy = true
                    if let signInURL {
                        NSWorkspace.shared.open(signInURL)
                    }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
            .controlSize(.large)

            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Waiting for you to finish signing in…")
                    .foregroundStyle(.secondary)
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
