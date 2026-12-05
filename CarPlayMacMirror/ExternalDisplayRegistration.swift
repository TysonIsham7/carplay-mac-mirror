import UIKit

enum ExternalDisplayAPI {
    #if IOS_27_SDK
    static let directCallCompiled = true
    #else
    static let directCallCompiled = false
    #endif
}

/// Registers the non-interactive external-display accessory when the iOS 27 SDK flag is on.
/// The pre-iOS 27 path is the scene role declared in Info.plist.
final class ExternalDisplayRegistration {
    static let shared = ExternalDisplayRegistration()
    private var held: AnyObject?

    func register(on controller: UIViewController) {
        #if IOS_27_SDK
        if #available(iOS 27.0, *) {
            let configuration = UISceneConfiguration(
                name: "ExternalDisplay",
                sessionRole: .windowExternalDisplayNonInteractive
            )
            configuration.delegateClass = ExternalDisplaySceneDelegate.self
            let accessory = UISceneAccessory.externalNonInteractive(sceneConfiguration: configuration)
            let registration = controller.registerSceneAccessory(accessory)
            held = registration
            ProbeLog.shared.add("registerSceneAccessory(externalNonInteractive) available=\(registration.isAvailable) enabled=\(registration.isEnabled)")
            return
        }
        #endif
        let present = NSClassFromString("UISceneAccessory") != nil
        ProbeLog.shared.add(
            "UISceneAccessory \(present ? "is" : "is not") in this process. The typed call UISceneAccessory.externalNonInteractive(sceneConfiguration:) is compiled only with IOS_27_SDK, which is off. Info.plist still declares the external-display scene role for the current SDK."
        )
    }
}
