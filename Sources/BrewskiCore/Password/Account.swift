import Darwin
import Foundation

/// What the account that is logged in may do on this Mac.
public enum Account: Hashable, Sendable {
    /// Can do things as administrator, with its own password.
    case administrator
    /// Can't, whatever password is typed: `sudo` asks for the password of whoever is logged in, not
    /// for that of an administrator.
    case standard

    /// macOS lets everyone in the group `admin` use `sudo`, and nobody else. Someone can have changed
    /// that by hand, which can't be found out without `sudo` itself.
    public static var current: Account {
        #if DEBUG
            // To see what a standard account gets to see. Only this way round.
            if ProcessInfo.processInfo.environment["BREWSKI_STANDARD_ACCOUNT"] != nil { return .standard }
        #endif
        guard let user = getpwuid(getuid()), let admin = getgrnam("admin") else { return .standard }
        let group = Int32(bitPattern: admin.pointee.gr_gid)
        var count: Int32 = 64
        while count <= 4_096 {
            var groups = [Int32](repeating: 0, count: Int(count))
            var found = count
            if getgrouplist(user.pointee.pw_name, Int32(bitPattern: user.pointee.pw_gid), &groups, &found) != -1 {
                return groups[..<Int(found)].contains(group) ? .administrator : .standard
            }
            count *= 4
        }
        return .standard
    }
}
