import AppKit

/// Drives the states scripts/measure-idle.sh samples, behind the hidden `--measure-script` launch argument.
/// Normal launches never schedule any of this. Times are seconds after launch; the shell samples between them.
enum MeasureScript {
    static let opens:[TimeInterval] = [20,24,28],closeDelay:TimeInterval = 3,closeAll:TimeInterval = 55
    static func start(_ delegate:AppDelegate) {
        guard CommandLine.arguments.contains("--measure-script") else { return }
        mark("launched")
        for (index,time) in opens.enumerated() {
            DispatchQueue.main.asyncAfter(deadline:.now()+time) { delegate.openDemo();mark("editor \(index+1) opened") }
            DispatchQueue.main.asyncAfter(deadline:.now()+time+closeDelay) {
                NSApp.windows.filter{$0 is EditorWindow && $0.isVisible}.forEach{$0.close()};mark("editor \(index+1) closed")
            }
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+closeAll) { NSApp.windows.filter{$0.isVisible}.forEach{$0.close()};mark("all windows closed") }
    }
    private static func mark(_ text:String) { FileHandle.standardError.write(Data("measure-script \(Date().timeIntervalSince1970) \(text)\n".utf8)) }
}
