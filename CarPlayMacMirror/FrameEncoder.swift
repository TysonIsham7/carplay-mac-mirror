import CoreGraphics
import CoreMedia
import CoreVideo
import Foundation
import UIKit
import VideoToolbox

final class FrameEncoder {
    var onAccessUnit: ((Data, Bool, Double, Date) -> Void)?

    private var session: VTCompressionSession?
    private var width = 0
    private var height = 0
    private var frameIndex: Int64 = 0
    private let maxEdge: Int

    init(maxEdge: Int = 1280) {
        self.maxEdge = maxEdge
    }

    func submit(image: CGImage, capturedAt: Date, pts: Double) {
        let fitted = StreamScale.fit(width: image.width, height: image.height, maxEdge: maxEdge)
        guard fitted.width >= 2, fitted.height >= 2 else { return }
        if session == nil || width != fitted.width || height != fitted.height {
            openSession(width: fitted.width, height: fitted.height)
        }
        guard let session, let buffer = Self.pixelBuffer(from: image, width: fitted.width, height: fitted.height, capturedAt: capturedAt) else {
            return
        }
        let context = EncodeStamp(date: capturedAt, pts: pts)
        var flags = VTEncodeInfoFlags()
        let force = (frameIndex % 8) == 0
        let properties = force ? [kVTEncodeFrameOptionKey_ForceKeyFrame: true] as CFDictionary : nil
        let time = CMTime(seconds: max(0, pts), preferredTimescale: 90_000)
        VTCompressionSessionEncodeFrame(
            session,
            imageBuffer: buffer,
            presentationTimeStamp: time,
            duration: CMTime(value: 1, timescale: 15),
            frameProperties: properties,
            sourceFrameRefcon: Unmanaged.passRetained(context).toOpaque(),
            infoFlagsOut: &flags
        )
        frameIndex += 1
    }

    func stop() {
        if let session {
            VTCompressionSessionCompleteFrames(session, untilPresentationTimeStamp: .invalid)
            VTCompressionSessionInvalidate(session)
        }
        session = nil
        width = 0
        height = 0
    }

    private func openSession(width: Int, height: Int) {
        stop()
        var created: VTCompressionSession?
        let status = VTCompressionSessionCreate(
            allocator: kCFAllocatorDefault,
            width: Int32(width),
            height: Int32(height),
            codecType: kCMVideoCodecType_H264,
            encoderSpecification: nil,
            imageBufferAttributes: nil,
            compressedDataAllocator: nil,
            outputCallback: Self.callback,
            refcon: Unmanaged.passUnretained(self).toOpaque(),
            compressionSessionOut: &created
        )
        guard status == noErr, let created else { return }
        VTSessionSetProperty(created, key: kVTCompressionPropertyKey_RealTime, value: kCFBooleanTrue)
        VTSessionSetProperty(created, key: kVTCompressionPropertyKey_AllowFrameReordering, value: kCFBooleanFalse)
        VTSessionSetProperty(created, key: kVTCompressionPropertyKey_ProfileLevel, value: kVTProfileLevel_H264_Baseline_AutoLevel)
        VTSessionSetProperty(created, key: kVTCompressionPropertyKey_MaxKeyFrameInterval, value: NSNumber(value: 8))
        VTSessionSetProperty(created, key: kVTCompressionPropertyKey_ExpectedFrameRate, value: NSNumber(value: 15))
        VTSessionSetProperty(created, key: kVTCompressionPropertyKey_AverageBitRate, value: NSNumber(value: 2_500_000))
        VTCompressionSessionPrepareToEncodeFrames(created)
        session = created
        self.width = width
        self.height = height
    }

    private static let callback: VTCompressionOutputCallback = { refcon, frameRefcon, status, _, sample in
        guard let refcon else { return }
        let encoder = Unmanaged<FrameEncoder>.fromOpaque(refcon).takeUnretainedValue()
        let stamp = frameRefcon.map { Unmanaged<EncodeStamp>.fromOpaque($0).takeRetainedValue() }
        guard status == noErr, let sample, let stamp else { return }
        encoder.finish(sample, stamp: stamp)
    }

    private func finish(_ sample: CMSampleBuffer, stamp: EncodeStamp) {
        guard let annex = Self.annexB(from: sample) else { return }
        let key = Self.isKeyframe(sample)
        var payload = Data()
        if key {
            payload.append(Self.parameterSets(from: sample))
        }
        payload.append(annex)
        onAccessUnit?(payload, key, stamp.pts, stamp.date)
    }

    private static func isKeyframe(_ sample: CMSampleBuffer) -> Bool {
        guard let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false) as? [[CFString: Any]],
              let first = attachments.first
        else { return true }
        return (first[kCMSampleBufferAttachmentKey_NotSync] as? Bool) != true
    }

    private static func annexB(from sample: CMSampleBuffer) -> Data? {
        guard let block = CMSampleBufferGetDataBuffer(sample) else { return nil }
        var length = 0
        var pointer: UnsafeMutablePointer<Int8>?
        let status = CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length, dataPointerOut: &pointer)
        guard status == kCMBlockBufferNoErr, let pointer, length > 0 else { return nil }
        let data = Data(bytes: pointer, count: length)
        return AnnexB.fromAVCC(data)
    }

    private static func parameterSets(from sample: CMSampleBuffer) -> Data {
        guard let format = CMSampleBufferGetFormatDescription(sample) else { return Data() }
        var count = 0
        CMVideoFormatDescriptionGetH264ParameterSetAtIndex(
            format,
            parameterSetIndex: 0,
            parameterSetPointerOut: nil,
            parameterSetSizeOut: nil,
            parameterSetCountOut: &count,
            nalUnitHeaderLengthOut: nil
        )
        var data = Data()
        if count > 0 {
            for index in 0..<count {
                var pointer: UnsafePointer<UInt8>?
                var size = 0
                let status = CMVideoFormatDescriptionGetH264ParameterSetAtIndex(
                    format,
                    parameterSetIndex: index,
                    parameterSetPointerOut: &pointer,
                    parameterSetSizeOut: &size,
                    parameterSetCountOut: nil,
                    nalUnitHeaderLengthOut: nil
                )
                guard status == noErr, let pointer, size > 0 else { continue }
                data.append(contentsOf: [0, 0, 0, 1])
                data.append(pointer, count: size)
            }
        }
        return data
    }

    private static func pixelBuffer(from image: CGImage, width: Int, height: Int, capturedAt: Date) -> CVPixelBuffer? {
        let attributes: [CFString: Any] = [
            kCVPixelBufferCGImageCompatibilityKey: true,
            kCVPixelBufferCGBitmapContextCompatibilityKey: true
        ]
        var buffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            kCVPixelFormatType_32BGRA,
            attributes as CFDictionary,
            &buffer
        )
        guard status == kCVReturnSuccess, let buffer else { return nil }
        CVPixelBufferLockBaseAddress(buffer, [])
        defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let bytesPerRow = CVPixelBufferGetBytesPerRow(buffer)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmap = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let context = CGContext(
            data: base,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: bitmap
        ) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        context.saveGState()
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        UIGraphicsPushContext(context)
        let stamp = "t=\(Int(capturedAt.timeIntervalSince1970 * 1000))" as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedDigitSystemFont(ofSize: 28, weight: .bold),
            .foregroundColor: UIColor.white,
            .backgroundColor: UIColor.black
        ]
        stamp.draw(at: CGPoint(x: 16, y: 16), withAttributes: attributes)
        UIGraphicsPopContext()
        context.restoreGState()
        return buffer
    }
}

private final class EncodeStamp {
    let date: Date
    let pts: Double
    init(date: Date, pts: Double) {
        self.date = date
        self.pts = pts
    }
}

enum PatternImage {
    static func make(frameIndex: Int, capturedAt: Date) -> CGImage? {
        let width = 1280
        let height = 720
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmap = CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmap
        ) else { return nil }
        let shift = frameIndex % width
        for band in 0..<3 {
            let color: CGColor
            switch band {
            case 0: color = CGColor(red: 0.15, green: 0.45, blue: 0.95, alpha: 1)
            case 1: color = CGColor(red: 0.95, green: 0.55, blue: 0.15, alpha: 1)
            default: color = CGColor(red: 0.15, green: 0.75, blue: 0.45, alpha: 1)
            }
            context.setFillColor(color)
            let origin = ((band * width / 3) + shift) % width
            context.fill(CGRect(x: origin, y: 0, width: width / 3, height: height))
        }
        context.saveGState()
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: 1, y: -1)
        UIGraphicsPushContext(context)
        let stamp = "t=\(Int(capturedAt.timeIntervalSince1970 * 1000))" as NSString
        stamp.draw(
            at: CGPoint(x: 24, y: 24),
            withAttributes: [
                .font: UIFont.monospacedDigitSystemFont(ofSize: 42, weight: .bold),
                .foregroundColor: UIColor.white,
                .backgroundColor: UIColor.black
            ]
        )
        UIGraphicsPopContext()
        context.restoreGState()
        return context.makeImage()
    }
}
