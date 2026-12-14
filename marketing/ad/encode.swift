// Encodes PNG frames + a WAV into an Instagram-ready H.264/AAC MP4 using AVFoundation (no ffmpeg needed).
// Build: swiftc -O encode.swift -o encode
// Usage: ./encode <framesDir> <fps> <audio.wav> <out.mp4>
import AVFoundation
import CoreGraphics
import Foundation
import ImageIO

let args = CommandLine.arguments
guard args.count >= 5 else { print("usage: encode <framesDir> <fps> <audio.wav> <out.mp4>"); exit(1) }
let framesDir = URL(fileURLWithPath: args[1])
let fps = Int32(args[2])!
let audioURL = URL(fileURLWithPath: args[3])
let outURL = URL(fileURLWithPath: args[4])
try? FileManager.default.removeItem(at: outURL)

let frames = try FileManager.default.contentsOfDirectory(atPath: framesDir.path)
  .filter { $0.hasPrefix("f_") && $0.hasSuffix(".png") }.sorted()
guard let first = frames.first,
  let src0 = CGImageSourceCreateWithURL(framesDir.appendingPathComponent(first) as CFURL, nil),
  let img0 = CGImageSourceCreateImageAtIndex(src0, 0, nil)
else { print("no frames"); exit(1) }
let W = img0.width, H = img0.height

let writer = try AVAssetWriter(outputURL: outURL, fileType: .mp4)
writer.shouldOptimizeForNetworkUse = true

let videoIn = AVAssetWriterInput(mediaType: .video, outputSettings: [
  AVVideoCodecKey: AVVideoCodecType.h264,
  AVVideoWidthKey: W, AVVideoHeightKey: H,
  AVVideoColorPropertiesKey: [
    AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
    AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
    AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
  ],
  AVVideoCompressionPropertiesKey: [
    AVVideoAverageBitRateKey: 16_000_000,
    AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
    AVVideoMaxKeyFrameIntervalKey: Int(fps),
    AVVideoExpectedSourceFrameRateKey: Int(fps),
  ],
])
videoIn.expectsMediaDataInRealTime = false
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: videoIn, sourcePixelBufferAttributes: [
  kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
  kCVPixelBufferWidthKey as String: W, kCVPixelBufferHeightKey as String: H,
  kCVPixelBufferCGImageCompatibilityKey as String: true,
  kCVPixelBufferCGBitmapContextCompatibilityKey as String: true,
])
writer.add(videoIn)

let audioAsset = AVURLAsset(url: audioURL)
let audioTrack = try await audioAsset.loadTracks(withMediaType: .audio).first!
let reader = try AVAssetReader(asset: audioAsset)
let readerOut = AVAssetReaderTrackOutput(track: audioTrack, outputSettings: [
  AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 16,
  AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false,
])
reader.add(readerOut)
let audioIn = AVAssetWriterInput(mediaType: .audio, outputSettings: [
  AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48000, AVNumberOfChannelsKey: 2, AVEncoderBitRateKey: 256_000,
])
audioIn.expectsMediaDataInRealTime = false
writer.add(audioIn)

writer.startWriting()
reader.startReading()
writer.startSession(atSourceTime: .zero)

let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let group = DispatchGroup()
let vq = DispatchQueue(label: "video"), aq = DispatchQueue(label: "audio")

group.enter()
var frameIndex = 0
videoIn.requestMediaDataWhenReady(on: vq) {
  while videoIn.isReadyForMoreMediaData {
    if frameIndex >= frames.count { videoIn.markAsFinished(); group.leave(); return }
    autoreleasepool {
      let url = framesDir.appendingPathComponent(frames[frameIndex])
      guard let s = CGImageSourceCreateWithURL(url as CFURL, nil), let img = CGImageSourceCreateImageAtIndex(s, 0, nil) else { return }
      var pb: CVPixelBuffer?
      CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &pb)
      guard let buf = pb else { return }
      CVPixelBufferLockBaseAddress(buf, [])
      let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buf), width: W, height: H, bitsPerComponent: 8,
                          bytesPerRow: CVPixelBufferGetBytesPerRow(buf), space: cs,
                          bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
      ctx.draw(img, in: CGRect(x: 0, y: 0, width: W, height: H))
      CVPixelBufferUnlockBaseAddress(buf, [])
      adaptor.append(buf, withPresentationTime: CMTime(value: CMTimeValue(frameIndex), timescale: fps))
    }
    frameIndex += 1
  }
}

group.enter()
audioIn.requestMediaDataWhenReady(on: aq) {
  while audioIn.isReadyForMoreMediaData {
    if let sb = readerOut.copyNextSampleBuffer() { audioIn.append(sb) }
    else { audioIn.markAsFinished(); group.leave(); return }
  }
}

group.wait()
writer.endSession(atSourceTime: CMTime(value: CMTimeValue(frames.count), timescale: fps))
await writer.finishWriting()
if writer.status == .completed { print("wrote \(outURL.path) — \(frames.count) frames, \(W)x\(H) @ \(fps)fps") }
else { print("failed: \(String(describing: writer.error))"); exit(1) }
