import Flutter
import UIKit
import app_links

class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    if let url = connectionOptions.userActivities.compactMap(\.webpageURL).first {
      AppLinks.shared.handleLink(url: url)
    }
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }
}
