// Décodage des MP3 ElevenLabs vers un tampon PCM (format du lecteur).
import AVFoundation
import Foundation

enum TgElevenDecode {
    static func pcmBuffer(url: URL, format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let file = try? AVAudioFile(forReading: url) else { return nil }
        let srcFormat = file.processingFormat
        let n = AVAudioFrameCount(file.length)
        guard n > 0, let src = AVAudioPCMBuffer(pcmFormat: srcFormat, frameCapacity: n) else { return nil }
        do { try file.read(into: src) } catch { return nil }
        if srcFormat.sampleRate == format.sampleRate
            && srcFormat.channelCount == format.channelCount
            && srcFormat.commonFormat == format.commonFormat
            && srcFormat.isInterleaved == format.isInterleaved {
            return src
        }
        let ratio = format.sampleRate / srcFormat.sampleRate
        let outN = AVAudioFrameCount((Double(src.frameLength) * ratio).rounded(.up) + 32)
        guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: outN),
              let conv = AVAudioConverter(from: srcFormat, to: format) else { return nil }
        var error: NSError?
        var consumed = false
        let status = conv.convert(to: out, error: &error) { _, statusPtr in
            if consumed {
                statusPtr.pointee = .endOfStream
                return nil
            }
            consumed = true
            statusPtr.pointee = .haveData
            return src
        }
        if status == .error || out.frameLength == 0 { return nil }
        return out
    }

    static func duree(url: URL) -> Double? {
        guard let f = try? AVAudioFile(forReading: url) else { return nil }
        let sr = f.processingFormat.sampleRate
        guard sr > 0 else { return nil }
        return Double(f.length) / sr
    }
}
