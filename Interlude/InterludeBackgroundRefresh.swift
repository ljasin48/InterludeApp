import Foundation
#if os(iOS)
import BackgroundTasks
#endif

enum InterludeBackgroundRefresh {
    static let identifier = "com.loganjasin.Interlude.refresh"

    static func register() {
        #if os(iOS)
        BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: nil) { task in
            handle(task)
        }
        schedule()
        #endif
    }

    static func schedule() {
        #if os(iOS)
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        Task {
            try? await BGTaskScheduler.shared.submitTaskRequest(request)
        }
        #endif
    }

    #if os(iOS)
    private static func handle(_ task: BGTask) {
        schedule()
        InterludeNotifications.syncFromStore {
            task.setTaskCompleted(success: true)
        }
        task.expirationHandler = {
            task.setTaskCompleted(success: false)
        }
    }
    #endif
}
