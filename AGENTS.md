# AGENTS.md

## Project

Snippet Player is a native iOS app for uploading and listening to short, official preview clips that artists share themselves before a song's release, whether it's a pre-release tease or just not out yet, posted on TikTok and similar platforms that artist usually use to leak the snippets.

## Architecture

Every feature is built with The Composable Architecture, using the same four pieces even when a feature feels too small to need them.

- State is a struct holding what's true right now.
- Action is an enum naming what just happened.
- Reducer describes how an action changes the state.
- Store holds the state and runs the reducer.

## Module Structure

The project is split into local Swift packages, added directly in Xcode with no separate generator tool.

- Core holds shared utilities and models with no dependencies on anything else.
- Interfaces holds protocols for services like networking and persistence, with no real implementations.
- Each feature lives in its own package and may depend on Core and Interfaces, never on another feature directly.

## Inside a Feature Package

The View target may depend only on the Store and on Interfaces, not on the real networking or persistence packages.

If a View needs data, it asks the Reducer for it instead of fetching it directly.

A compile failure from an import usually means that logic belongs in the Reducer instead.

## Examples

The `Examples` folder is a copy of Point-Free's own official Examples folder and is never edited.

- Before building a new feature, search it for the example that matches what the feature needs: a plain list, a search screen, a navigation flow, a background task, and so on.
- Start from that example. Every feature still gets a State, an Action, a Reducer, and a Store, but the rest follows whichever example fits.
- If a feature needs two things at once, look at both examples and combine the parts that apply.
- If nothing in Examples fits, ask instead of guessing.

## Code Style

Naming and formatting follow the Airbnb Swift style guide, checked through SwiftLint.

A failure from SwiftLint, the build, or a test blocks the change automatically.

Fix it immediately rather than noting it and moving on.

## Build and Verify

Build, run, and check the app through XcodeBuildMCP rather than guessing whether something works.

Take a screenshot in the simulator to confirm a UI change actually shows up and renders before calling a feature done.

After larger changes, run the `simplify` skill, then the `verify` skill.

## Testing

Every reducer needs a TestStore test, asserting the exact state produced by each action so nothing happens that wasn't predicted.

## Git

Commit messages and pull requests never include a `Co-Authored-By` line or any other AI attribution.

## When Unsure

Read this file again before changing how a feature is structured, instead of guessing.

If a situation isn't covered here, ask rather than improvise.

## UI and UX

Build every UI with Apple's own SwiftUI agent skill, which ships with Xcode, and follow it and Apple's Human Interface Guidelines; if it isn't available, install it.

Test UI and UX changes with the ux-assessment plugin at .agents/plugins/ux-assessment/. Test once the change builds, never by reviewing your own code or screenshot, and keep the plugin's default settings and models. Turn its decide step off once in its Settings and never run it.

- New screen, flow or navigation: Guided run, fix what the report rates as blocking or slowing users, then "Verify fixes" on those findings.
- Change to an existing screen: Quick run, fix the same way, then "Verify fixes" on those findings.
- Purely visual tweak (spacing, color, font size): no test.
- Fix for an earlier finding: "Verify fixes" on that finding only.

## Constraints

- No server backend, everything is local, no sync, no accounts.