# 1. Set up the project

Create the Xcode project and install the tools that are missing on this Computer. Ask me for anything only I can do.

Use the newest stable versions, except for SwiftFormat: it has to be the version Airbnb currently uses, because other releases may not support its rules.

Turn on TCA's package trait for stricter deprecation warnings and treat warnings as errors, so outdated patterns don't get in. Test on the newest basic iPhone.

Don't build any features yet. You're done when the empty app opens in the simulator and one simple test passes.

The setup itself is untested, so prove that it works too: XcodeBuildMCP can control the app, and the hook really stops you when you leave in a deliberate mistake.

At the end, remove everything you only built for testing, so we can start from zero.

# 2. Plan the first version

I want to build the first version of this app but haven't thought it through yet. Interview me until you could write the spec, then write it to SPEC.md.

# 3. Build it in a new session

ultracode: Build the first version described in SPEC.md. Be ambitious about the quality, but don't add features that aren't in the spec.

Use as many subagents as the work can really use. Let several draft a plan from different angles and continue with the best one. Build independent parts in parallel, each in its own worktree, then bring them together.

Have a fresh subagent review the UI with the evaluator method and the exact criteria from https://www.anthropic.com/engineering/harness-design-long-running-apps, using the simulator instead of a browser. If the originality criterion conflicts with Apple's guidelines, follow Apple.

Have fresh subagents that didn't write the code compare the app with SPEC.md and look for bugs, and let others confirm what they find. Fix the confirmed problems and review again, up to three rounds.

At the end, try the finished app in the simulator like a user would, and tell me what you couldn't check.
