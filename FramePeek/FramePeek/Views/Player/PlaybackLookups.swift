import FramePeekCore

// Readings at a playback position. All inputs are sorted by time.

func amplitude(at time: Double, in samples: [WaveformSample]) -> Double? {
    binarySearchClosest(in: samples, targetTime: time, timeKeyPath: \.time).map { samples[$0].amplitude }
}

/// The last GOP also covers everything after its end.
@MainActor
func gopIndex(at time: Double, in segments: [GOPSegment]) -> Int? {
    if let match = TimestampDataProvider.findGOPAt(time: time, segments: segments) { return match.index }
    guard let last = segments.last, time >= last.endTime else { return nil }
    return segments.count - 1
}

/// Seconds since the keyframe at or before `time`, and until the one after it.
func keyframeDistances(at time: Double, in keyframes: [Double]) -> (prev: Double?, next: Double?)? {
    guard !keyframes.isEmpty else { return nil }

    var following = lowerBound(in: keyframes, targetTime: time, timeKeyPath: \.self)
    if following < keyframes.count, keyframes[following] <= time { following += 1 }

    return (
        prev: following > 0 ? time - keyframes[following - 1] : nil,
        next: following < keyframes.count ? keyframes[following] - time : nil
    )
}

/// The bitrate of the sample window holding `time`, otherwise interpolated between neighbours.
func bitrate(at time: Double, in samples: [BitrateSample]) -> Double? {
    guard let index = binarySearchClosest(in: samples, targetTime: time, timeKeyPath: \.time) else { return nil }

    let closest = samples[index]
    if time >= closest.time - closest.duration && time <= closest.time { return closest.bitrate }

    guard let (before, after, t) = binarySearchInterpolationPair(in: samples, targetTime: time, timeKeyPath: \.time) else {
        return closest.bitrate
    }
    return before.bitrate + (after.bitrate - before.bitrate) * t
}

/// The sample within half a second of `time`, otherwise interpolated between neighbours.
@MainActor
func light(at time: Double, in samples: [ColorSample]) -> (brightness: Double, colorTemperature: Double?)? {
    guard let index = binarySearchClosest(in: samples, targetTime: time, timeKeyPath: \.time) else { return nil }

    let closest = samples[index]
    if abs(closest.time - time) >= 0.5,
       let interpolated = TimestampDataProvider.interpolateColor(at: time, samples: samples) {
        return interpolated
    }
    return (closest.brightness, closest.colorTemperature)
}
