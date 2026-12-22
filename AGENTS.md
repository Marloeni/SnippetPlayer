# Product

Snippet Player is a native iOS app for importing and listening to short preview clips of unreleased songs, which artists share themselves on TikTok and similar platforms. Importing a clip should be fast and take as few steps as possible, and listening should feel like using a standard music app. A typical user has about 3 to 30 clips.

Clips are mostly TikTok videos saved to Photos, but can also be video or audio files in the Files app. They rarely come with useful information: file names usually mean nothing, and often the video itself is the only hint. Audio files don't even have that. Users don't need details about a clip, they just want to recognize which one is playing.

On TikTok, a snippet stops when users leave the app or lock the phone. They want to listen anytime, also in the background, and either repeat one snippet or play several in a row. Even though clips are short, a series of them should be pleasant to listen to.

Everything is local, no server backend, no sync, no accounts.

# Architecture

Build features with The Composable Architecture, and test every reducer with TestStore so state changes stay predictable.

# Interface

Follow Apple's Human Interface Guidelines and Apple's SwiftUI agent skill, which ships with Xcode.

# Verification

While working, run only the tests for what you changed. SwiftFormat and SwiftLint with Airbnb's rules, the build and all tests run automatically when you finish, so you don't need to run the full suite yourself.

After larger changes, run the `simplify` skill, then the `verify` skill.

Use XcodeBuildMCP to build, test and run the app, and `xcodebuild` or `simctl` only for what it can't do. Fix formatting with `swiftformat .`.
