import CoreGraphics

// Toạ độ gốc dưới-trái (AppKit). Panel đặt dưới-phải anchor rồi kẹp vào visibleFrame.
public enum PanelPlacement {
    public static func origin(size: CGSize, anchor: CGPoint, visibleFrame: CGRect, offset: CGFloat = 12) -> CGPoint {
        clamp(CGPoint(x: anchor.x + offset, y: anchor.y - offset - size.height), size: size, visibleFrame: visibleFrame)
    }

    public static func centered(size: CGSize, visibleFrame: CGRect) -> CGPoint {
        clamp(CGPoint(x: visibleFrame.midX - size.width / 2, y: visibleFrame.midY - size.height / 2), size: size, visibleFrame: visibleFrame)
    }

    // Khi panel lớn hơn màn hình: ưu tiên giữ mép trái và mép trên trong vùng nhìn thấy.
    public static func clamp(_ origin: CGPoint, size: CGSize, visibleFrame: CGRect) -> CGPoint {
        let x = max(visibleFrame.minX, min(origin.x, visibleFrame.maxX - size.width))
        var y = max(visibleFrame.minY, min(origin.y, visibleFrame.maxY - size.height))
        if size.height > visibleFrame.height { y = visibleFrame.maxY - size.height }
        return CGPoint(x: x, y: y)
    }
}
