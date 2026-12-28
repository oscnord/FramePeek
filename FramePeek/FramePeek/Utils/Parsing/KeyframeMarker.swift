import AppKit

public struct KeyframeThumbnail: Identifiable {
    public let id = UUID()
    public let time: Double
    public let image: NSImage
    
    public init(time: Double, image: NSImage) {
        self.time = time
        self.image = image
    }
}
