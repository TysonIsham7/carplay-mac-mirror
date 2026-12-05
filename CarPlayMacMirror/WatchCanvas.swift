import SwiftUI

struct WatchCanvas: View {
    @ObservedObject var session: SessionController

    var body: some View {
        GeometryReader { geo in
            let viewSize = PlaneSize(width: geo.size.width, height: geo.size.height)
            ZStack {
                Color.black
                if let image = session.frameImage {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: geo.size.width, height: geo.size.height)
                } else {
                    Text(session.statusText)
                        .foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        guard let point = PictureMap.framebufferPoint(
                            viewPoint: PlanePoint(x: value.location.x, y: value.location.y),
                            viewSize: viewSize,
                            framebuffer: session.framebuffer
                        ) else { return }
                        session.pointerMoved(to: point)
                    }
                    .onEnded { value in
                        let distance = hypot(value.translation.width, value.translation.height)
                        guard distance < 12 else { return }
                        guard let point = PictureMap.framebufferPoint(
                            viewPoint: PlanePoint(x: value.location.x, y: value.location.y),
                            viewSize: viewSize,
                            framebuffer: session.framebuffer
                        ) else { return }
                        session.click(.left, at: point)
                    }
            )
        }
        .ignoresSafeArea()
    }
}
