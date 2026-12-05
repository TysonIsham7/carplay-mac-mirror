import AVKit
import SwiftUI

struct AirPlayButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.prioritizesVideoDevices = true
        picker.tintColor = .white
        picker.activeTintColor = UIColor(red: 0.48, green: 0.64, blue: 1, alpha: 1)
        return picker
    }

    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}
