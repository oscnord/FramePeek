import Foundation
import FramePeekCore

/// Formats analysis results as human-readable text
struct TextOutputFormatter: OutputFormatter {
    func format(results: [FileAnalysisResult]) throws -> String {
        var lines: [String] = []
        
        for (index, fileResult) in results.enumerated() {
            if index > 0 {
                lines.append("")
                lines.append(String(repeating: "=", count: 80))
                lines.append("")
            }
            
            lines.append("File: \(fileResult.path)")
            lines.append(String(repeating: "-", count: 80))
            
            if let error = fileResult.error {
                lines.append("ERROR: \(error)")
                continue
            }
            
            guard let result = fileResult.result else {
                lines.append("No results available")
                continue
            }
            
            for warning in result.warnings ?? [] {
                lines.append("WARNING: \(warning)")
            }
            
            // Metadata
            if let metadata = result.metadata {
                lines.append("")
                lines.append("METADATA")
                lines.append("  File: \(metadata.fileName)")
                lines.append("  Size: \(metadata.fileSize)")
                lines.append("  Duration: \(metadata.durationFormatted)")
                lines.append("  Resolution: \(metadata.resolution)")
                lines.append("  Frame Rate: \(metadata.frameRate)")
                lines.append("  Codec: \(metadata.codec)")
                lines.append("  Bitrate: \(metadata.overallBitrate)")
                
                if let hdrFormat = metadata.hdrFormat {
                    lines.append("  HDR: \(hdrFormat)")
                }
                
                if !metadata.audioTracks.isEmpty {
                    lines.append("  Audio Tracks: \(metadata.audioTracks.count)")
                    for (i, track) in metadata.audioTracks.enumerated() {
                        lines.append("    Track \(i + 1): \(track.codec ?? "Unknown") - \(track.channelLayout ?? "Unknown")")
                    }
                }
            }
            
            // Bitrate
            if let bitrate = result.bitrate {
                lines.append("")
                lines.append("BITRATE ANALYSIS (\(bitrate.mode) mode)")
                lines.append("  Average: \(formatBitrate(bitrate.stats.average))")
                lines.append("  Min: \(formatBitrate(bitrate.stats.min))")
                lines.append("  Max: \(formatBitrate(bitrate.stats.max))")
                if let stdDev = bitrate.stats.stdDev {
                    lines.append("  Std Dev: \(formatBitrate(stdDev))")
                }
                lines.append("  Samples: \(bitrate.samples.count)")
            }
            
            // GOP
            if let gop = result.gop {
                lines.append("")
                lines.append("GOP ANALYSIS")
                lines.append("  Structure: \(gop.structureType)")
                if let fixedCount = gop.fixedFrameCount {
                    lines.append("  Fixed Frame Count: \(fixedCount)")
                }
                lines.append("  Total GOPs: \(gop.stats.count)")
                if let avg = gop.stats.avgFrameCount {
                    lines.append("  Avg Frame Count: \(String(format: "%.1f", avg))")
                }
                if let min = gop.stats.minFrameCount, let max = gop.stats.maxFrameCount {
                    lines.append("  Frame Count Range: \(min) - \(max)")
                }
                if let avgDur = gop.stats.avgDuration {
                    lines.append("  Avg Duration: \(String(format: "%.3f", avgDur))s")
                }
            }
            
            // Waveforms
            if let waveforms = result.waveforms, !waveforms.isEmpty {
                lines.append("")
                lines.append("AUDIO WAVEFORMS")
                for (trackId, samples) in waveforms {
                    lines.append("  Track \(trackId): \(samples.count) samples")
                }
            }
            
            // Sync
            if let sync = result.sync {
                lines.append("")
                lines.append("A/V SYNC ANALYSIS")
                lines.append("  Overall Status: \(sync.overallStatus)")
                lines.append("  Video First PTS: \(String(format: "%.3f", sync.video.firstPTS))s")
                lines.append("  Video Duration: \(String(format: "%.3f", sync.video.duration))s")
                lines.append("  Variable Frame Rate: \(sync.video.isVariableFrameRate ? "Yes" : "No")")
                
                for track in sync.audio {
                    lines.append("  Audio Track \(track.trackIndex):")
                    lines.append("    Offset: \(String(format: "%.1f", track.syncOffsetMs))ms")
                    lines.append("    Status: \(track.status)")
                }
            }
            
            // Loudness
            if let loudness = result.loudness {
                lines.append("")
                lines.append("LOUDNESS (EBU R128)")
                if let integrated = loudness.integratedLUFS {
                    lines.append("  Integrated: \(String(format: "%.1f", integrated)) LUFS")
                }
                if let range = loudness.loudnessRangeLU {
                    lines.append("  Range: \(String(format: "%.1f", range)) LU")
                }
                if let peak = loudness.truePeakDBTP {
                    lines.append("  True Peak: \(String(format: "%.1f", peak)) dBTP")
                }
                if let maxShortTerm = loudness.maxShortTermLUFS {
                    lines.append("  Max Short-term: \(String(format: "%.1f", maxShortTerm)) LUFS")
                }
            }

            if let channels = result.channels {
                lines.append("")
                lines.append("CHANNELS")
                for (index, channel) in channels.channels.enumerated() {
                    let average = channel.isSilent ? "silent" : channel.averageDB.map { String(format: "%.1f dB", $0) } ?? "unknown"
                    let peak = channel.isSilent ? "" : channel.peakDB.map { String(format: ", peak %.1f dB", $0) } ?? ""
                    lines.append("  \(channel.name ?? "Channel \(index + 1)"): \(average)\(peak)")
                }
                if let correlation = channels.stereoCorrelation {
                    lines.append("  Stereo Correlation: \(String(format: "%.2f", correlation))")
                }
            }

            if let atmos = result.atmos {
                lines.append("")
                lines.append("DOLBY ATMOS")
                lines.append("  Objects: \(atmos.objects.count)")
                lines.append("  Above at \(String(format: "%.1f", atmos.time))s: \(atmos.objectsAbove)")
                for object in atmos.objects {
                    let position = object.position.map { String(format: "x %.2f, y %.2f, z %.2f", $0.x, $0.y, $0.z) }
                    lines.append("    Object \(object.index): \(position ?? "off")")
                }
            }

            // Color
            if let color = result.color {
                lines.append("")
                lines.append("COLOR ANALYSIS")
                lines.append("  Type: \(color.hdrContentType ?? "unknown")")
                if let stats = color.stats {
                    lines.append("  Average Luminance: \(String(format: "%.1f%%", stats.luminanceAvg * 100))")
                    lines.append("  Average Saturation: \(String(format: "%.1f%%", stats.saturationAvg * 100))")
                    if let temperature = stats.cctAvg {
                        lines.append("  Average Color Temperature: \(Int(temperature)) K")
                    }
                }
                lines.append("  Frames Sampled: \(color.sampleCount)")
            }

            // Thumbnails
            if let thumbnails = result.thumbnails {
                lines.append("")
                lines.append("THUMBNAILS")
                for thumbnail in thumbnails {
                    lines.append("  \(String(format: "%8.3f", thumbnail.time))s  \(thumbnail.path)")
                }
            }

            // Keyframes
            if let keyframes = result.keyframes, !keyframes.isEmpty {
                lines.append("")
                lines.append("KEYFRAMES")
                lines.append("  Total: \(keyframes.count)")
                if keyframes.count <= 20 {
                    for kf in keyframes {
                        lines.append("    \(String(format: "%8.3f", kf.time))s")
                    }
                } else {
                    // Show first 5, last 5
                    for kf in keyframes.prefix(5) {
                        lines.append("    \(String(format: "%8.3f", kf.time))s")
                    }
                    lines.append("    ... (\(keyframes.count - 10) more)")
                    for kf in keyframes.suffix(5) {
                        lines.append("    \(String(format: "%8.3f", kf.time))s")
                    }
                }
            }
        }
        
        return lines.joined(separator: "\n")
    }
    
    private func formatBitrate(_ bps: Double) -> String {
        if bps >= 1_000_000 {
            return String(format: "%.2f Mbps", bps / 1_000_000)
        } else if bps >= 1_000 {
            return String(format: "%.1f Kbps", bps / 1_000)
        } else {
            return String(format: "%.0f bps", bps)
        }
    }
}
