import Foundation
import IsiXPluginKit
let url = URL(fileURLWithPath: CommandLine.arguments[1])
guard let bundle = Bundle(url: url), let klass = bundle.principalClass as? any IsiXPlugin.Type else { fatalError("Plugin unavailable") }
let plugin = klass.init()
print("Loaded", type(of: plugin))
plugin.deactivate()
