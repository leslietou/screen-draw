import AppKit
import CoreImage
@preconcurrency import ScreenCaptureKit

extension NSWindow {
    /// The number captures know this window by. Nil while it isn't on screen: AppKit then reports -1,
    /// sometimes even for a window that says it's visible, like the menu bar icon's.
    var captureID: CGWindowID? { windowNumber > 0 ? CGWindowID(exactly: windowNumber) : nil }
}

/// Grabs still images of a display with ScreenCaptureKit.
enum ScreenCapturer {
    /// Our own windows that should never appear in a capture (toolbar, halo, zoom).
    @MainActor
    static func ownWindowsToSkip() -> Set<CGWindowID> {
        let canvases = Set(AppController.shared.overlay.windows.values.compactMap(\.captureID))
        return Set(NSApp.windows.filter { $0.isVisible }.compactMap(\.captureID)).subtracting(canvases)
    }

    static func filter(for displayID: CGDirectDisplayID, skipping skip: Set<CGWindowID>) async throws -> (SCContentFilter, SCDisplay) {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
            throw NSError(domain: "ScreenDraw", code: 1, userInfo: [NSLocalizedDescriptionKey: "Display not found"])
        }
        let excluded = content.windows.filter { skip.contains($0.windowID) }
        return (SCContentFilter(display: display, excludingWindows: excluded), display)
    }

    /// Everything except Screen Draw's own windows, including ones opened later.
    static func filterWithoutApp(for displayID: CGDirectDisplayID) async throws -> (SCContentFilter, SCDisplay) {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
            throw NSError(domain: "ScreenDraw", code: 1, userInfo: [NSLocalizedDescriptionKey: "Display not found"])
        }
        let me = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
        return (SCContentFilter(display: display, excludingApplications: me, exceptingWindows: []), display)
    }

    static func image(displayID: CGDirectDisplayID, scale: CGFloat, skipping skip: Set<CGWindowID>) async throws -> CGImage {
        let (filter, display) = try await filter(for: displayID, skipping: skip)
        let config = SCStreamConfiguration()
        config.width = Int(CGFloat(display.width) * scale)
        config.height = Int(CGFloat(display.height) * scale)
        config.showsCursor = false
        config.colorSpaceName = CGColorSpace.sRGB
        if #available(macOS 14.0, *) {
            return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        }
        return try await OneFrame().grab(filter: filter, config: config)
    }
}

/// macOS 13 has no screenshot call, so take the first frame of a short stream.
private final class OneFrame: NSObject, SCStreamOutput, @unchecked Sendable {
    private var continuation: CheckedContinuation<CGImage, Error>?
    private var stream: SCStream?
    private let queue = DispatchQueue(label: "screendraw.oneframe")

    func grab(filter: SCContentFilter, config: SCStreamConfiguration) async throws -> CGImage {
        config.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        let s = SCStream(filter: filter, configuration: config, delegate: nil)
        try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
        stream = s
        return try await withCheckedThrowingContinuation { c in
            queue.async { self.continuation = c }
            s.startCapture { error in
                if let error { self.queue.async { self.finish(.failure(error)) } }
            }
        }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sb: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, continuation != nil, FrameInfo.isComplete(sb),
              let pb = CMSampleBufferGetImageBuffer(sb) else { return }
        let ci = CIImage(cvPixelBuffer: pb)
        guard let img = CIContext().createCGImage(ci, from: ci.extent) else { return }
        finish(.success(img))
    }

    private func finish(_ r: Result<CGImage, Error>) {
        guard let c = continuation else { return }
        continuation = nil
        stream?.stopCapture { _ in }
        stream = nil
        c.resume(with: r)
    }
}

enum FrameInfo {
    static func isComplete(_ sb: CMSampleBuffer) -> Bool {
        guard let arr = CMSampleBufferGetSampleAttachmentsArray(sb, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let raw = arr.first?[.status] as? Int, let status = SCFrameStatus(rawValue: raw) else { return false }
        return status == .complete
    }
}
