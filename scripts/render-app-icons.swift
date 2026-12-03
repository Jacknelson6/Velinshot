// Renders the App icon presets from the layered Icon Composer source in Resources/AppIcon.icon.
//
//   swift scripts/render-app-icons.swift
//
// Writes Resources/Icons/AppIcon-{Dark,Light,Tinted}.png (1024 px, the macOS icon grid: an 824 px plate
// with 100 px of padding), copies Dark to Resources/AppIcon.png (the bundled icon, since Dark is the
// default) and writes windows/Resources/Velinshot.ico from Dark. Rerun it whenever the layers change.
import AppKit

let root = URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
let layers = root.appendingPathComponent("Resources/AppIcon.icon/Assets")
let output = root.appendingPathComponent("Resources/Icons",isDirectory:true)

struct Preset {
    let name:String
    let plate:NSColor
    /// Solid fills for the fold, right stroke and left stroke; nil keeps the layer's own colors.
    let fills:[NSColor?]
}
func rgb(_ hex:UInt32,_ alpha:CGFloat = 1) -> NSColor {
    NSColor(srgbRed:CGFloat(hex>>16 & 0xFF)/255,green:CGFloat(hex>>8 & 0xFF)/255,blue:CGFloat(hex & 0xFF)/255,alpha:alpha)
}
// Plate and fill colors come from Resources/AppIcon.icon/icon.json (light and dark appearances).
let presets = [
    Preset(name:"Dark",plate:rgb(0x17131F),fills:[rgb(0x6A54D8),rgb(0x8576F0),nil]),
    Preset(name:"Light",plate:rgb(0xFCFBFF),fills:[nil,nil,nil]),
    Preset(name:"Tinted",plate:rgb(0x2C2C30),fills:[.white.withAlphaComponent(0.42),.white.withAlphaComponent(0.7),.white.withAlphaComponent(0.95)]),
]
let layerNames = ["1-fold","2-right-stroke","3-left-stroke"]

func render(_ preset:Preset,size:Int = 1024) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:size,pixelsHigh:size,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    rep.size = NSSize(width:size,height:size)
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep:rep)!;NSGraphicsContext.current = context
    let cg = context.cgContext,scale = CGFloat(size)/1024
    cg.scaleBy(x:scale,y:scale)
    let plate = CGRect(x:100,y:100,width:824,height:824)
    let shape = NSBezierPath(roundedRect:plate,xRadius:185,yRadius:185)
    // The plate's soft drop shadow, as on the macOS icon grid.
    cg.saveGState();cg.setShadow(offset:CGSize(width:0,height:-10),blur:24,color:NSColor.black.withAlphaComponent(0.3).cgColor)
    preset.plate.setFill();shape.fill();cg.restoreGState()
    // Glyph layers fill the 1024 canvas in Icon Composer; the plate takes 824 of it.
    cg.saveGState();shape.addClip()
    cg.translateBy(x:100,y:100);cg.scaleBy(x:824/1024,y:824/1024)
    cg.setShadow(offset:CGSize(width:0,height:-6),blur:18,color:NSColor.black.withAlphaComponent(preset.name == "Light" ? 0.12 : 0.35).cgColor)
    cg.beginTransparencyLayer(auxiliaryInfo:nil)
    for (index,name) in layerNames.enumerated() {
        let image = NSImage(contentsOf:layers.appendingPathComponent(name+".png"))!
        let box = CGRect(x:0,y:0,width:1024,height:1024)
        guard let fill = preset.fills[index] else { image.draw(in:box);continue }
        cg.beginTransparencyLayer(auxiliaryInfo:nil)
        image.draw(in:box)
        fill.setFill();box.fill(using:.sourceIn)
        cg.endTransparencyLayer()
    }
    cg.endTransparencyLayer();cg.restoreGState()
    NSGraphicsContext.restoreGraphicsState()
    return rep
}
func png(_ rep:NSBitmapImageRep) -> Data { rep.representation(using:.png,properties:[:])! }

try FileManager.default.createDirectory(at:output,withIntermediateDirectories:true)
for preset in presets {
    let data = png(render(preset))
    try data.write(to:output.appendingPathComponent("AppIcon-\(preset.name).png"))
    if preset.name == "Dark" {
        try data.write(to:root.appendingPathComponent("Resources/AppIcon.png"))
        // A Windows .ico with PNG-compressed entries, smallest first.
        let sizes = [16,20,24,32,40,48,64,96,128,256]
        let images = sizes.map { png(render(preset,size:$0)) }
        var ico = Data([0,0,1,0,UInt8(sizes.count),0])
        var offset = 6+16*sizes.count
        for (size,image) in zip(sizes,images) {
            let side = UInt8(size == 256 ? 0 : size)
            ico += [side,side,0,0,1,0,32,0]
            withUnsafeBytes(of:UInt32(image.count).littleEndian) { ico += $0 }
            withUnsafeBytes(of:UInt32(offset).littleEndian) { ico += $0 }
            offset += image.count
        }
        for image in images { ico += image }
        try ico.write(to:root.appendingPathComponent("windows/Resources/Velinshot.ico"))
    }
}
print("Rendered \(presets.map(\.name).joined(separator:", ")) into Resources/Icons; Dark is Resources/AppIcon.png and windows/Resources/Velinshot.ico.")
