import Foundation

/// Where spatha4mac keeps its settings. The app was called "Spatha" (bundle id com.nofriction.spatha);
/// its settings folder and preferences are carried over the first time the renamed app runs.
public enum AppPaths {
    public static let name = "spatha4mac"
    public static let bundleID = "org.nofriction.spatha4mac"
    static let legacyFolder = "Spatha"
    static let legacyBundleID = "com.nofriction.spatha"

    public static let support: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent(name)
        let legacy = base.appendingPathComponent(legacyFolder)
        let fm = FileManager.default
        if !fm.fileExists(atPath: dir.path), fm.fileExists(atPath: legacy.path) {
            try? fm.moveItem(at: legacy, to: dir)
        }
        return dir
    }()

    /// Copies preferences saved under the old bundle id into the current defaults, once.
    /// Returns true on the run that migrated from an existing install of the old app.
    @discardableResult
    public static func migrateDefaults(keys: [String]) -> Bool {
        let d = UserDefaults.standard
        guard !d.bool(forKey: "migratedFromSpatha") else { return false }
        d.set(true, forKey: "migratedFromSpatha")
        guard let old = UserDefaults(suiteName: legacyBundleID), !old.dictionaryRepresentation().isEmpty,
              FileManager.default.fileExists(atPath: support.path) else { return false }
        for k in keys where d.object(forKey: k) == nil {
            if let v = old.object(forKey: k) { d.set(v, forKey: k) }
        }
        return true
    }
}
