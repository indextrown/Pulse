// Core v3 P0 스파이크용 녹화 분석 도구입니다.
// 영상의 [start, end] 구간을 step 간격으로 잘라 한 장의 contact sheet(sheet.png)로 만듭니다.
//
// 사용법: swiftc -O frames.swift -o frames
//         ./frames <video> <outdir> <startSec> <endSec> <stepSec> [columns=6]
import AVFoundation
import AppKit
let a = CommandLine.arguments
let asset = AVURLAsset(url: URL(fileURLWithPath: a[1]))
let gen = AVAssetImageGenerator(asset: asset)
gen.requestedTimeToleranceBefore = .zero; gen.requestedTimeToleranceAfter = .zero
gen.maximumSize = CGSize(width: 402, height: 874)
let out = a[2]; let start = Double(a[3])!; let end = Double(a[4])!; let step = Double(a[5])!
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
var images: [CGImage] = []
var t = start
while t <= end {
  if let img = try? gen.copyCGImage(at: CMTime(seconds: t, preferredTimescale: 600), actualTime: nil) { images.append(img) }
  t += step
}
// contact sheet
let cols = Int(CommandLine.arguments.count > 6 ? CommandLine.arguments[6] : "6")!, w = images.first!.width, h = images.first!.height
let rows = (images.count + cols - 1) / cols
let ctx = CGContext(data: nil, width: w*cols, height: h*rows, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.setFillColor(CGColor(red:1,green:0,blue:1,alpha:1)); ctx.fill(CGRect(x:0,y:0,width:w*cols,height:h*rows))
for (i, img) in images.enumerated() {
  let x = (i % cols) * w, y = (rows - 1 - i / cols) * h
  ctx.draw(img, in: CGRect(x: x+2, y: y+2, width: w-4, height: h-4))
}
let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out + "/sheet.png"))
print("frames", images.count, "duration", CMTimeGetSeconds(asset.duration))
