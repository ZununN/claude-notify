// ClaudeNotify -- уведомление macOS, клик по которому закрывает его и активирует
// приложение, из которого оно было отправлено (Terminal, Android Studio, VS Code...).
//
//   ClaudeNotify --message TEXT [--title TEXT] [--activate BUNDLE_ID]
//       публикует уведомление и завершается
//   ClaudeNotify --setup
//       только запрашивает разрешение на уведомления и печатает статус
//   ClaudeNotify   (без аргументов)
//       так приложение поднимает система при клике по уведомлению:
//       ждём коллбэк, активируем целевое приложение, выходим

import AppKit
import UserNotifications

func argValue(_ name: String) -> String? {
    let a = CommandLine.arguments
    guard let i = a.firstIndex(of: name), i + 1 < a.count else { return nil }
    return a[i + 1]
}

func hasFlag(_ name: String) -> Bool { CommandLine.arguments.contains(name) }

func log(_ text: String) {
    FileHandle.standardError.write(("ClaudeNotify: " + text + "\n").data(using: .utf8)!)
}

func quit(_ code: Int32) { DispatchQueue.main.async { Darwin.exit(code) } }

let deniedHint = "уведомления запрещены. Включи их: Системные настройки → Уведомления → «Claude Code» → " +
    "«Допускать уведомления», стиль «Предупреждения» (Alerts)."

final class Notifier: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    let center = UNUserNotificationCenter.current()
    let message = argValue("--message")
    let title = argValue("--title") ?? "Claude Code"
    let activate = argValue("--activate") ?? ""
    let setupOnly = hasFlag("--setup")

    func applicationDidFinishLaunching(_ note: Notification) {
        center.delegate = self
        if message == nil && !setupOnly {
            // Поднялись по клику: ждём delegate-коллбэк, но не висим вечно.
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { quit(0) }
            return
        }
        center.getNotificationSettings { s in self.handle(status: s.authorizationStatus, firstPass: true) }
    }

    private func handle(status: UNAuthorizationStatus, firstPass: Bool) {
        switch status {
        case .authorized, .provisional, .ephemeral:
            if setupOnly { log("разрешение есть, всё готово"); quit(0) } else { post() }
        case .denied:
            log(deniedHint)
            quit(3)
        default:
            guard firstPass else { log("ответа на системный диалог не дождались"); quit(4); return }
            log("появился системный диалог -- нажми «Разрешить» (Allow), жду до 5 минут…")
            // requestAuthorization возвращается только после ответа пользователя.
            // Процесс не должен завершиться раньше -- иначе диалог пропадёт.
            center.requestAuthorization(options: [.alert, .sound]) { _, _ in
                self.center.getNotificationSettings { s in self.handle(status: s.authorizationStatus, firstPass: false) }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 300) {
                log("ответа на системный диалог не дождались")
                quit(4)
            }
        }
    }

    private func post() {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = message ?? ""
        content.userInfo = ["activate": activate]
        // Звук намеренно не задаём: его играет notify.sh через afplay, иначе он
        // зависел бы от галки «Воспроизводить звук» в настройках уведомлений.
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        center.add(request) { error in
            if let error = error { log("не удалось показать уведомление: \(error.localizedDescription)"); quit(1) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { quit(0) }
        }
    }

    // Клик по уведомлению.
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let request = response.notification.request
        if let bundleID = request.content.userInfo["activate"] as? String, !bundleID.isEmpty {
            bringToFront(bundleID)
        }
        // Убираем из Центра уведомлений, чтобы клик действительно закрывал уведомление.
        center.removeDeliveredNotifications(withIdentifiers: [request.identifier])
        completionHandler()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { quit(0) }
    }

    private func bringToFront(_ bundleID: String) {
        if let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first {
            running.activate()
            return
        }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            log("приложение \(bundleID) не найдено")
            return
        }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: config, completionHandler: nil)
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = Notifier()
app.delegate = delegate
app.run()
