#!/bin/bash
# Integration test for the compiled plugin with IsiX's synthetic host and the local Debug framework.
set -euo pipefail
cd "$(dirname "$0")/../.."
export CLANG_MODULE_CACHE_PATH="$PWD/build/Cache"
frameworks="$PWD/build/Build/Products/Debug"
target="$PWD/build/Hartis/host"
mkdir -p "$target"
# Keep the fixture types and the plugin inspector, adapt the fake MR geometry to axial 3 mm CT.
sed '/^private final class FakeMPR:/,$d' tests/fixtures/isix-plugin-kit/HostHarness.swift | sed -e '$d' -e 's/modality: "MR"/modality: "CT"/g' \
  -e 's/x: 0.6, y: 0.8, z: 0/x: 1, y: 0, z: 0/' -e 's/x: 0, y: 0, z: -1/x: 0, y: 1, z: 0/' \
  -e 's/2.0 \* Double(slice)/3.0 * Double(slice)/g' -e 's/sliceThickness: 2, sliceInterval: 2/sliceThickness: 3, sliceInterval: 3/' -e 's/sliceLocation: 2 /sliceLocation: 3 /' > "$target/main.swift"
cat >> "$target/main.swift" <<'SWIFT'
@MainActor func verify() throws {
    _ = NSApplication.shared
    NSApp.setActivationPolicy(.accessory)
    NSApp.finishLaunching()
    let host = FakeHost()
    var info: [String:Any] = [:]
    let url = URL(fileURLWithPath:CommandLine.arguments[1])
    guard let runtime = load(url,host:host,output:&info) else { fatalError(String(describing:info)) }
    print(info)
    precondition(runtime.commands.map(\.id).contains("hartis-calcium"))
    precondition(!runtime.canRun(commandID:"hartis-calcium",frontmostViewerOpen:false))
    host.viewers = [FakeViewer()]
    precondition(runtime.canRun(commandID:"hartis-calcium",frontmostViewerOpen:true))
    // Respond only to the modal of this test process, never the running viewer.
    let timer = Timer(timeInterval:0.1,repeats:true) { _ in
        MainActor.assumeIsolated {
            if NSApp.modalWindow != nil { NSApp.stopModal(withCode:.alertSecondButtonReturn) }
        }
    }
    RunLoop.main.add(timer,forMode:.modalPanel)
    defer { timer.invalidate() }
    try runtime.run(commandID:"hartis-calcium")
    let shown = NSApp.windows.contains { $0.title.hasPrefix("Hartis Calcium") && $0.isVisible }
    precondition(shown, "Missing calcium window for synthetic CT")
    print("PASS compiled command on mock CT viewer")
    runtime.deactivate()
    print("PASS activation, command registration, viewer requirement and deactivation")
}
try verify()
SWIFT
swiftc -swift-version 6 -I "$frameworks" -F "$frameworks" -framework IsiXPluginKit \
    -Xlinker -rpath -Xlinker "$frameworks" "$frameworks/IsiXPluginLoading.o" "$target/main.swift" -o "$target/test"
"$target/test" "$PWD/build/Hartis/HartisCardio.isixplugin"
