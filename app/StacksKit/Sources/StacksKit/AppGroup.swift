import Foundation

// The shared container the app and its share extension both use.
// iPhone and iPad use an iOS app group, which the provisioning profile grants. On the Mac (Catalyst),
// macOS only lets an app into a group container its profile authorizes, and Xcode signs the Mac build
// with the wildcard team profile, which has no app groups. So the Mac uses a team-prefixed group,
// which the code signature's team ID authorizes on its own. The prefix comes from the build's team
// (Info.plist key StacksMacAppGroup, set in project.yml), so no team ID lives in the source.

public enum AppGroup {
    #if targetEnvironment(macCatalyst)
    public static let id = Bundle.main.object(forInfoDictionaryKey: "StacksMacAppGroup") as? String ?? "group.com.nicholai.stacks"
    #else
    public static let id = "group.com.nicholai.stacks"
    #endif
}
