import RealmSwift
import Foundation

/// The local store: the learner's own decks and cards. Dictionary content (words, kanji, grammar, examples)
/// is not stored here; it comes from the API. No database is bundled with the app.
final class RealmService {
    static let databaseName = "flash_card.realm"
    /// 1: the bundled database, which also held the dictionary tables. 2: decks and cards only.
    /// 3: adds `RCardExample`, the learner's own example sentences (additive, nothing to migrate).
    /// 4: adds `RReviewAttempt`, the learner's answered questions (additive, nothing to migrate).
    /// 5: adds `RReviewState`, when each card is next due (additive, nothing to migrate).
    /// 6: `RReviewState` loses `lastAttemptId`, a column nothing read that the first schema-5 build had written. Realm drops it
    /// during the version bump; every row is kept (a store written by that build would otherwise not open).
    /// 7: adds `RLessonProgress`, the learner's progress through structured lessons (additive, nothing to migrate).
    /// 8: adds multi-account `ownerKey`, sync metadata and tombstones on `RDesk`/`RCard`, `isSyncedToServer` on `RReviewAttempt`,
    ///    and the `RSyncOutbox` / `RSyncCursor` tables for two-way sync. Existing decks/cards backfill to Guest (`ownerKey == ""`).
    static let schemaVersion: UInt64 = 8
    static let storedTypes: [Object.Type] = [
        RDesk.self, RCard.self, RCardExample.self, RReviewAttempt.self, RReviewState.self, RLessonProgress.self,
        RSyncOutbox.self, RSyncCursor.self
    ]
    /// Tables of the retired bundled dictionary. An upgraded install empties them; the decks are untouched.
    static let retiredDictionaryTables: [Object.Type] = [RetiredJaVi.self, RetiredViJa.self, RetiredKanji.self, RetiredGrammar.self, RetiredExample.self]
    /// How those tables are named in the file (the stand-in classes map to them with `_realmObjectName`).
    static let retiredDictionaryTableNames = ["RJaVi", "RViJa", "RKanji", "RGrammar", "RExample"]

    static let shared = RealmService()
    var realm: Realm!

    static var defaultFileURL: URL {
        FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0].appendingPathComponent(databaseName)
    }

    static func makeConfiguration(fileURL: URL = defaultFileURL) -> Realm.Configuration {
        Realm.Configuration(fileURL: fileURL, schemaVersion: schemaVersion,
                            migrationBlock: { migration, oldVersion in migrate(migration: migration, oldVersion: oldVersion) },
                            shouldCompactOnLaunch: { total, used in shouldCompact(totalBytes: total, usedBytes: used) },
                            objectTypes: storedTypes)
    }

    func configuration(onComplete: @escaping () -> Void = {}, onError: ((AppError) -> Void)? = nil) {
        let config = Self.makeConfiguration()
        do {
            realm = try Realm(configuration: config)
            Realm.Configuration.defaultConfiguration = config
            onComplete()
        } catch {
            logger.error("Database open failed: \(error.localizedDescription)")
            onError?(.databaseInitializationFailed(NSLocalizedString("Couldn't open the offline data. Existing data was kept.", comment: "")))
        }
    }

    static func migrate(migration: Migration, oldVersion: UInt64) {
        if oldVersion < 2 {
            retiredDictionaryTableNames.forEach { _ = migration.deleteData(forType: $0) }
        }
        if oldVersion < 8 {
            // Keep migration completely deterministic (never touch Keychain or AuthSession inside migrationBlock).
            // Existing local decks/cards belong to Guest ("") until SyncCoordinator claims them on sign-in.
            let systemDeckKeys: Set<String> = DeskManagement.systemDeckKeys
            let systemCardPrefixes = DeskManagement.systemCardPrefixes
            let fallbackDate = Date()

            migration.enumerateObjects(ofType: RDesk.className()) { oldObject, newObject in
                guard let newObject else { return }
                let id = (oldObject?["id"] as? String) ?? ""
                let deckDate = (oldObject?["date"] as? Date) ?? fallbackDate
                newObject["ownerKey"] = ""
                newObject["clientDeckKey"] = systemDeckKeys.contains(id) ? id : ""
                newObject["updatedAt"] = deckDate
                newObject["syncStateRaw"] = DeckSyncState.pending.rawValue
                newObject["visibility"] = "private"
            }

            migration.enumerateObjects(ofType: RCard.className()) { oldObject, newObject in
                guard let newObject else { return }
                let id = (oldObject?["id"] as? String) ?? ""
                newObject["ownerKey"] = ""
                newObject["clientCardKey"] = systemCardPrefixes.contains(where: { id.hasPrefix($0) }) ? id : ""
                newObject["updatedAt"] = fallbackDate
            }

            migration.enumerateObjects(ofType: RReviewAttempt.className()) { _, newObject in
                newObject?["isSyncedToServer"] = false
            }
        }
    }

    /// Dropping the dictionary tables frees most of a 100+ MB file; compact it on a later launch (the check
    /// runs before the upgrade commits) so the space is returned to the device.
    static func shouldCompact(totalBytes: Int, usedBytes: Int) -> Bool {
        let threshold = 20 * 1024 * 1024
        return totalBytes > threshold && Double(usedBytes) / Double(totalBytes) < 0.5
    }
}
