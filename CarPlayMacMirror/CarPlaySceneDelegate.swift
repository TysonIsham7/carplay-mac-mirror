import Foundation
#if CARPLAY_VIDEO_SCENE
import CarPlay
import CoreMedia
import UIKit
#endif

enum CarPlayVideoScene {
    #if CARPLAY_VIDEO_SCENE
    static let isCompiled = true
    #else
    static let isCompiled = false
    #endif
}

#if CARPLAY_VIDEO_SCENE
final class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {
    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didConnect interfaceController: CPInterfaceController
    ) {
        let item = CPListItem(
            text: "Mac stream",
            detailText: "Parked system player. This stub does not draw the Mac framebuffer."
        )
        item.handler = { _, completion in
            completion()
        }
        #if CARPLAY_PLAYBACK_CONFIG
        if #available(iOS 26.4, *) {
            item.playbackConfiguration = CPPlaybackConfiguration(
                preferredPresentation: .video,
                playbackAction: .play,
                elapsedTime: .zero,
                duration: .zero
            )
        }
        #endif
        let section = CPListSection(items: [item])
        let template = CPListTemplate(title: "Mac Mirror", sections: [section])
        interfaceController.setRootTemplate(template, animated: true, completion: nil)
    }

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didDisconnectInterfaceController interfaceController: CPInterfaceController
    ) {}
}
#endif
