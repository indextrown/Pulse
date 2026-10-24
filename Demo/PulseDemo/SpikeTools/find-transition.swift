// Core v3 P0 스파이크용 녹화 분석 도구입니다.
// 첫 프레임과 평균 밝기가 크게 달라지는 첫 시각(전환 시작 근처)을 출력합니다.
// 화면 전체 밝기만 보므로 Tab처럼 배경이 같은 전환은 늦게 잡힙니다. 그때는 frames로 직접 확인하세요.
//
// 사용법: swiftc -O find-transition.swift -o find-transition
//         ./find-transition <video>
import AVFoundation
let a = CommandLine.arguments
let asset = AVURLAsset(url: URL(fileURLWithPath: a[1]))
let gen = AVAssetImageGenerator(asset: asset)
gen.requestedTimeToleranceBefore = .zero; gen.requestedTimeToleranceAfter = .zero
gen.maximumSize = CGSize(width: 40, height: 87)
func lum(_ img: CGImage) -> Double {
  let ctx = CGContext(data: nil, width: 40, height: 87, bitsPerComponent: 8, bytesPerRow: 160, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  ctx.draw(img, in: CGRect(x:0,y:0,width:40,height:87))
  let p = ctx.data!.bindMemory(to: UInt8.self, capacity: 160*87)
  var s = 0.0; for i in stride(from: 0, to: 160*87, by: 4) { s += Double(p[i]) }
  return s / Double(40*87)
}
var t = 0.0; var base: Double? = nil
while t < CMTimeGetSeconds(asset.duration) {
  if let img = try? gen.copyCGImage(at: CMTime(seconds: t, preferredTimescale: 600), actualTime: nil) {
    let l = lum(img); if base == nil { base = l }
    if abs(l - base!) > 8 { print(String(format: "change at %.3f", t)); break }
  }
  t += 0.0167
}
