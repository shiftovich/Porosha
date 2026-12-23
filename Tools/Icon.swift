import AppKit

// The artwork is specified on a 1024-point grid. Draw each icon at its final scale.
func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x:x, y:y) }
func color(_ rgb: Int, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(rgb >> 16)/255,
            green: CGFloat((rgb >> 8) & 255)/255, blue: CGFloat(rgb & 255)/255, alpha:a)
}
func drawIcon(_ pixels: Int, _ n: Int) throws -> Data {
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let c = CGContext(data:nil, width:pixels, height:pixels, bitsPerComponent:8, bytesPerRow:0,
                      space:space, bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    let factor = CGFloat(pixels) / 1024
    c.translateBy(x:0, y:CGFloat(pixels))
    c.scaleBy(x:factor, y:-factor)
    c.setLineCap(.round)
    c.setLineJoin(.round)
    typealias Shape = CGMutablePath
    func path(_ startX: CGFloat, _ startY: CGFloat, _ body:(Shape) -> Void) -> CGPath {
        let p = Shape()
        p.move(to:point(startX,startY))
        body(p)
        return p
    }
    func fill(_ p: CGPath, _ rgb: Int, _ a: CGFloat = 1) {
        c.setFillColor(color(rgb,a))
        c.addPath(p)
        c.fillPath()
    }
    func stroke(_ p: CGPath, _ rgb: Int, _ width: CGFloat, _ a: CGFloat = 1) {
        c.setStrokeColor(color(rgb,a))
        c.setLineWidth(width)
        c.addPath(p)
        c.strokePath()
    }
    func linear(_ p: CGPath, _ rgb: [Int], _ from: CGPoint, _ to: CGPoint) {
        let gradient = CGGradient(colorsSpace:space, colors:rgb.map { color($0) } as CFArray, locations:nil)!
        c.saveGState()
        c.addPath(p)
        c.clip()
        c.drawLinearGradient(gradient,start:from,end:to,options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
        c.restoreGState()
    }
    func glow(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ rgb: Int, _ alpha: CGFloat, _ ratio: CGFloat = 1) {
        let g = CGGradient(colorsSpace:space, colors:[color(rgb,alpha),color(rgb,0)] as CFArray, locations:nil)!
        c.saveGState()
        c.translateBy(x:x,y:y)
        c.scaleBy(x:1,y:ratio)
        c.drawRadialGradient(g, startCenter:.zero, startRadius:0, endCenter:.zero, endRadius:radius, options:[])
        c.restoreGState()
    }
    func disc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ rgb: Int, _ alpha: CGFloat = 1) {
        c.setFillColor(color(rgb,alpha))
        c.fillEllipse(in:CGRect(x:x-r,y:y-r,width:r*2,height:r*2))
    }
    func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
        CGPath(roundedRect:CGRect(x:x,y:y,width:w,height:h),cornerWidth:r,cornerHeight:r,transform:nil)
    }
    let tile = path(512,100) { p in
        for i in 0..<4 {
            let t = CGAffineTransform(translationX:512,y:512).rotated(by:CGFloat(i)*(.pi/2))
            p.addLine(to:point(146,-412).applying(t))
            p.addCurve(to:point(357,-357).applying(t), control1:point(267,-412).applying(t), control2:point(313,-401).applying(t))
            p.addCurve(to:point(412,-146).applying(t), control1:point(401,-313).applying(t), control2:point(412,-267).applying(t))
        }
        p.closeSubpath()
    }
    c.saveGState()
    c.setShadow(offset:CGSize(width:0,height:-12*factor),blur:22*factor,color:color(0x001536,0.35))
    fill(tile,0x093663)
    c.restoreGState()
    c.addPath(tile)
    c.clip()
    linear(tile,[0x0A1C51,0x075799,0x13ADBD,0x99F6EE],point(340,100),point(520,720))
    glow(670,568,427,0x7FFFF4,0.6)
    glow(334,342,325,0x009DF6,0.7)
    // Distant banks of snow.
    let ridge = path(88,525) { p in
        p.addCurve(to:point(673,439),control1:point(376,401),control2:point(426,708))
        p.addCurve(to:point(934,406),control1:point(764,336),control2:point(808,378))
        p.addLine(to:point(934,931)); p.addLine(to:point(88,931))
    }
    linear(ridge,[0x31B1CD,0x92F0F2],point(600,392),point(600,676))
    let drift = path(88,470) { p in
        p.addCurve(to:point(934,508),control1:point(476,675),control2:point(680,422))
        p.addLine(to:point(934,931)); p.addLine(to:point(88,931))
    }
    linear(drift,[0x238CB5,0x66D0D6],point(459,475),point(459,676))
    func pine(_ x: CGFloat, _ y: CGFloat, _ h: CGFloat, _ rgb: Int) {
        c.saveGState()
        c.translateBy(x:x,y:y-h)
        c.scaleBy(x:h/300,y:h/300)
        let p = path(0,0) { p in
            for sign:CGFloat in [1,-1] {
                let t = CGAffineTransform(scaleX:sign,y:1)
                p.move(to:.zero)
                p.addQuadCurve(to:point(57,136).applying(t),control:point(18,65).applying(t))
                p.addLine(to:point(33,133).applying(t))
                p.addQuadCurve(to:point(79,207).applying(t),control:point(51,168).applying(t))
                p.addLine(to:point(47,202).applying(t))
                p.addQuadCurve(to:point(99,279).applying(t),control:point(66,236).applying(t))
                p.addLine(to:point(7,271).applying(t))
                p.addLine(to:point(7,300).applying(t))
                p.addLine(to:point(-2*sign,300).applying(t))
                p.closeSubpath()
            }
        }
        fill(p,rgb)
        c.restoreGState()
    }
    for i in 0..<27 {
        let x = CGFloat(96 + i*33)
        let h = CGFloat(94 + (i * 73) % 88)
        pine(x,677,h,0x137D9E)
    }
    let hill = path(94,614) { p in
        p.addCurve(to:point(950,670),control1:point(548,554),control2:point(582,837))
        p.addLine(to:point(950,940)); p.addLine(to:point(94,940))
    }
    linear(hill,[0x48BECE,0x11709C],point(470,599),point(470,774))
    pine(139,693,309,0x0D5E8E)
    pine(358,713,211,0x0B6189)
    pine(834,731,367,0x08436E)
    pine(919,720,262,0x095980)
    pine(251,737,300,0x073D64)
    pine(134,765,236,0x072C51)
    // Snow-covered cabin and lantern window.
    let bank = path(88,753) { p in
        p.addCurve(to:point(612,675),control1:point(323,760),control2:point(386,662))
        p.addCurve(to:point(941,640),control1:point(739,684),control2:point(748,700))
        p.addLine(to:point(941,948)); p.addLine(to:point(88,948))
    }
    linear(bank,[0xF7FCFF,0x99DAF8,0x4999DE],point(540,675),point(591,859))
    glow(605,718,234,0x316DB0,0.68,0.25)
    let house = path(476,731) { p in
        p.addLine(to:point(476,583)); p.addLine(to:point(606,452))
        p.addLine(to:point(736,583)); p.addLine(to:point(736,706)); p.closeSubpath()
    }
    linear(house,[0x061738,0x103666],point(618,539),point(621,726))
    fill(rect(668,444,51,126,6),0x081E44)
    fill(rect(660,434,65,25,12),0xD4FCFF)
    let roof = path(443,605) { p in p.addLine(to:point(606,441)); p.addLine(to:point(769,605)) }
    c.saveGState()
    c.translateBy(x:0,y:19)
    stroke(roof,0x061735,59)
    c.restoreGState()
    stroke(roof,0xA3DAF6,60)
    c.saveGState()
    c.translateBy(x:0,y:-8)
    stroke(roof,0xF5FFFF,49)
    c.restoreGState()
    glow(606,632,134,0xFB854F,0.67)
    fill(rect(546,570,120,120,19),0x562D37)
    linear(rect(555,579,102,103,12),[0xFFFDD7,0xFFDB76,0xFFA14E],point(604,582),point(607,681))
    fill(rect(600,575,12,110,3),0xA55733)
    fill(rect(551,622,110,12,3),0xA55733)
    fill(rect(538,679,136,21,10),0xF7FBFF)
    let foot = path(80,728) { p in
        p.addCurve(to:point(646,705),control1:point(283,652),control2:point(452,751))
        p.addCurve(to:point(954,676),control1:point(749,680),control2:point(850,706))
        p.addLine(to:point(954,959)); p.addLine(to:point(80,959))
    }
    linear(foot,[0xF3FDFF,0xA3DBFA,0x4088D2],point(542,699),point(590,929))
    glow(606,721,126,0xFFDD91,0.86,0.34)
    let foreground = path(47,756) { p in
        p.addCurve(to:point(921,821),control1:point(484,638),control2:point(397,907))
        p.addLine(to:point(922,985)); p.addLine(to:point(67,990))
    }
    linear(foreground,[0xEFFCFF,0x68B2EE],point(420,748),point(380,916))
    let sweep = path(208,964) { p in
        p.addCurve(to:point(936,749),control1:point(501,873),control2:point(672,723))
        p.addLine(to:point(960,971))
    }
    linear(sweep,[0xF2FDFF,0x7DB8ED],point(706,783),point(762,931))
    // Falling flakes.
    let dots: [(CGFloat,CGFloat,CGFloat)] = [
        (185,236,9),(267,172,6),(464,197,11),(544,306,7),(757,182,7),(862,341,11),
        (641,163,5),(518,417,12),(160,345,7),(403,517,10),(202,553,5),(308,662,9),
        (377,598,6),(876,591,11),(189,653,12),(802,488,7),(723,364,8),(570,229,4),
        (280,541,6),(850,234,4),(767,273,5),(480,356,4),(385,152,4),(136,461,4)
    ]
    for (x,y,r) in dots where pixels >= 64 || r >= 9 { disc(x,y,r,0xF3FCFF, r < 8 ? 0.69:0.94) }
    func spark(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
        glow(x,y,r*2.5,0xFFD894,0.34)
        let spark = path(x,y-r) { p in
            for q in 0..<4 {
                let t = CGAffineTransform(translationX:x,y:y).rotated(by:.pi*CGFloat(q)/2)
                p.addQuadCurve(to:point(r,0).applying(t),control:point(0,0).applying(t))
            }
        }
        fill(spark,0xFFF2C6)
    }
    spark(655,257,50)
    spark(787,318,20)
    if pixels >= 64 { spark(363,429,12) }
    c.translateBy(x:345,y:321)
    c.rotate(by:0.18)
    glow(0,0,189,0x63FFFF,0.66)
    let ice = Shape()
    for i in 0..<6 {
        let transform = CGAffineTransform(rotationAngle:CGFloat(i)*(.pi/3))
        ice.move(to:.zero)
        ice.addLine(to:point(0,-130).applying(transform))
        ice.move(to:point(-38,-104).applying(transform))
        ice.addLine(to:point(0,-72).applying(transform))
        ice.addLine(to:point(38,-104).applying(transform))
    }
    stroke(ice,0xFFFFFF,pixels <= 32 ? 30:23)
    let result = NSBitmapImageRep(cgImage:c.makeImage()!)
    result.size = NSSize(width:n, height:n)
    return result.representation(using:.png,properties:[:])!
}

let dir = URL(fileURLWithPath:"AppIcon.iconset",isDirectory:true)
try FileManager.default.createDirectory(at:dir, withIntermediateDirectories:true)
for n in [16,32,128,256,512] {
    for scale in [1,2] {
        let size = n*scale
        let png = try drawIcon(size, n)
        try png.write(to:dir.appendingPathComponent("icon_\(n)x\(n)" + (scale==1 ? "" : "@2x") + ".png"))
        if size==512 { try png.write(to:URL(fileURLWithPath:"preview.png")) }
    }
}

// Combine the standard and high-resolution icon sizes in a single ICNS.
let names = ["is32","ic11","il32","ic12","ic07","ic13","ic08","ic14","ic09","ic10"]
func chunk(_ name: String, _ payload: Data) -> Data {
    var size = UInt32(payload.count + 8).bigEndian
    return Data(name.utf8) + Data(bytes:&size,count:4) + payload
}
var contents = Data()
for (i,n) in [16,32,128,256,512].enumerated() {
    for k in 0...1 {
        let file = "icon_\(n)x\(n)" + (k==0 ? "" : "@2x") + ".png"
        let png = try Data(contentsOf:dir.appendingPathComponent(file))
        if k == 0 && n <= 32 {
            // Older sizes expect run-length encoded planar data. Use 128-byte literal runs.
            let rep = NSBitmapImageRep(data:png)!
            var bytes = Data()
            var mask = Data()
            for channel in [3,0,1,2] {
                for j in 0..<(n*n) {
                    if channel != 3 && j % 128 == 0 { bytes.append(127) }
                    let color = rep.colorAt(x:j % n, y:j / n)!.usingColorSpace(.sRGB)!
                    let value = [color.redComponent,color.greenComponent,color.blueComponent,color.alphaComponent][channel]
                    let byte = UInt8(clamping:Int(round(value * 255)))
                    if channel == 3 { mask.append(byte) } else { bytes.append(byte) }
                }
            }
            contents.append(chunk(names[i*2+k],bytes))
            contents.append(chunk(n == 16 ? "s8mk":"l8mk",mask))
        } else {
            contents.append(chunk(names[i*2+k],png))
        }
    }
}
try chunk("icns",contents).write(to:URL(fileURLWithPath:"AppIcon.icns"))
