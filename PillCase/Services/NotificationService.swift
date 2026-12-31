import Foundation
import UserNotifications

public final class NotificationService: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    public static let shared = NotificationService()

    public static let categoryId = "DOSE_REMINDER"
    public static let markTakenActionId = "MARK_TAKEN"

    @Published public private(set) var authorizationStatus: UNAuthorizationStatus = .notDetermined
    public var onMarkTakenFromNotification: ((UUID, UUID) -> Void)?

    private override init() {
        super.init()
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let markAction = UNNotificationAction(
            identifier: Self.markTakenActionId,
            title: "Mark taken",
            options: []
        )
        let category = UNNotificationCategory(
            identifier: Self.categoryId,
            actions: [markAction],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
        refreshStatus()
    }

    public func refreshStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            DispatchQueue.main.async {
                self?.authorizationStatus = settings.authorizationStatus
            }
        }
    }

    public func requestAuthorization() async -> Bool {
        do {
            let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
            refreshStatus()
            return granted
        } catch {
            refreshStatus()
            return false
        }
    }

    /// Schedule reminders for a profile's meds with 10-minute repeat nudges up to 60 minutes (7 alerts per med).
    public func reschedule(profile: FamilyProfile, shiftMode: ShiftMode, schedule: ShiftSchedule, enabled: Bool, takenTodayMedIds: Set<UUID>) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard enabled else { return }

        // Keep well under iOS 64-notification cap (up to 8 meds * 7 = 56)
        let medsToSchedule = Array(profile.meds.prefix(8))
        let cal = Calendar.current
        let now = Date()

        for med in medsToSchedule {
            let isTaken = takenTodayMedIds.contains(med.id)
            let slotTime = schedule.time(for: shiftMode, slot: med.slot)
            let baseDate = slotTime.asDateToday

            for nudgeIndex in 0...6 {
                let offsetMinutes = nudgeIndex * 10
                guard let fireDate = cal.date(byAdding: .minute, value: offsetMinutes, to: baseDate) else { continue }

                let content = UNMutableNotificationContent()
                content.title = nudgeIndex == 0
                    ? "\(profile.name): \(med.slot.label)"
                    : "Reminder: \(med.name)"
                let doseSuffix = med.dose.isEmpty ? "" : " (\(med.dose))"
                content.body = nudgeIndex == 0
                    ? "Time for \(med.name)\(doseSuffix). Tap or hold to mark taken."
                    : "\(med.name)\(doseSuffix) is still due."
                content.sound = .default
                content.categoryIdentifier = Self.categoryId
                content.userInfo = [
                    "profileId": profile.id.uuidString,
                    "medId": med.id.uuidString,
                ]

                let targetDate: Date
                if isTaken || fireDate <= now {
                    // Schedule for tomorrow so recurring reminders continue
                    targetDate = cal.date(byAdding: .day, value: 1, to: fireDate) ?? fireDate
                } else {
                    targetDate = fireDate
                }

                let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: targetDate)
                let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                let reqId = notificationId(profileId: profile.id, medId: med.id, nudge: nudgeIndex)
                let req = UNNotificationRequest(identifier: reqId, content: content, trigger: trigger)
                center.add(req)
            }
        }
    }

    public func cancelNudges(profileId: UUID, medId: UUID) {
        let ids = (0...6).map { notificationId(profileId: profileId, medId: medId, nudge: $0) }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids)
    }

    private func notificationId(profileId: UUID, medId: UUID, nudge: Int) -> String {
        "dose-\(profileId.uuidString)-\(medId.uuidString)-n\(nudge)"
    }

    // MARK: - UNUserNotificationCenterDelegate

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        if response.actionIdentifier == Self.markTakenActionId {
            let info = response.notification.request.content.userInfo
            if let pStr = info["profileId"] as? String,
               let mStr = info["medId"] as? String,
               let pId = UUID(uuidString: pStr),
               let mId = UUID(uuidString: mStr) {
                cancelNudges(profileId: pId, medId: mId)
                DispatchQueue.main.async {
                    self.onMarkTakenFromNotification?(pId, mId)
                }
            }
        }
    }
}
