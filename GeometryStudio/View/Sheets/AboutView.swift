// The About window: a standard macOS identity layout with icon, version,
// description and buttons for Info and License.

import AppKit
import SwiftUI

/// The About window, laid out like the standard macOS About panel: the app
/// icon on the left and the name, version, description, copyright and actions
/// on the right.
struct AboutView: View {
    @State private var showsInfo = false
    @State private var showsLicense = false

    var body: some View {
        HStack(alignment: .center, spacing: 30) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .frame(width: 112, height: 112)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                Text("Geometry Studio")
                    .font(.system(size: 30, weight: .semibold))
                Text(verbatim: AboutInfo.versionText)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
                    .textSelection(.enabled)

                Text("An app for exploring geometry through interactive shapes, drawings, and mathematical concepts.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 20)
                Text("Copyright © 2026 Ngoc Hari. Developed by a Hanoian student. Released under the GPLv3.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 6)

                HStack(spacing: 10) {
                    Spacer(minLength: 0)
                    Button("Info") {
                        showsInfo = true
                    }
                    Button("License") {
                        showsLicense = true
                    }
                }
                .controlSize(.large)
                .padding(.top, 16)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 36)
        .padding(.top, 34)
        .padding(.bottom, 24)
        .frame(width: 540)
        .sheet(isPresented: $showsInfo) {
            InfoSheet()
        }
        .sheet(isPresented: $showsLicense) {
            LicenseSheet()
        }
    }
}

/// The identity lines the About window and its previews read from the bundle.
enum AboutInfo {
    /// The bundle's short version and build, e.g. "Version 0.8.0 (12)", or
    /// "Development build" when running without bundle metadata.
    static var versionText: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String
        let build = info?["CFBundleVersion"] as? String
        switch (short, build) {
        case let (short?, build?):
            return String(format: String(localized: "Version %@ (%@)"), short, build)
        case let (short?, nil):
            return String(format: String(localized: "Version %@"), short)
        default:
            return String(localized: "Development build")
        }
    }
}

/// The Info sheet opened from About: how the app is built and where the icon
/// artwork comes from.
private struct InfoSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Info")
                .font(.title2.weight(.semibold))
            VStack(alignment: .leading, spacing: 7) {
                Label("Native Swift and SwiftUI", systemImage: "swift")
                Label("Built for Apple Silicon", systemImage: "cpu")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            Text("App icon artwork uses SVG resources from SVG Repo (svgrepo.com).")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("Done") {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 380)
    }
}

/// The License sheet opened from About: the GPLv3 notice the app ships under.
private struct LicenseSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("License")
                .font(.title2.weight(.semibold))
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Geometry Studio is free software: you can redistribute it and/or modify it under the terms of the GNU General Public License as published by the Free Software Foundation, either version 3 of the License, or (at your option) any later version.")
                    Text("This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU General Public License for more details.")
                    Text("You should have received a copy of the GNU General Public License along with this program. If not, see <https://www.gnu.org/licenses/>.")
                }
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            }
            HStack {
                Spacer()
                Button("Done") {
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 460, height: 340)
    }
}

#Preview("About") {
    AboutView()
}

#Preview("Info") {
    InfoSheet()
}

#Preview("License") {
    LicenseSheet()
}
