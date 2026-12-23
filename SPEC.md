# Snippet Player: version 1

This spec describes what the first version does. `AGENTS.md` covers the product background, architecture and tooling.

Version 1 is for the owner and a few testers. It is an iPhone app for iOS 27 and runs on their own devices or through TestFlight.

Items marked *(default)* were not discussed in the interview. They are sensible starting points and can be changed freely.

## Scope

**Included:** importing from Photos and Files, a grid of clips, optional names, favorites, manual order, shuffle, repeat, a player with moving video, background playback, even volume and short fades.

**Not included:** share extension, importing from a TikTok link, trimming, playlists, search, duplicate detection, deleting originals from Photos, sync, widgets, iPad layout, App Store material.

## Main screen

There is one main screen, a two-column grid of large portrait pictures. The full player opens on top of it.

```
 Snippets                    +
 [ ⤨ ]  [ ♡ Favorites ]
 ┌──────────┐  ┌══════════┐
 │          │  ║          ║   playing: outline
 │          │  ║      ılı ║   and sound bars
 └──────────┘  └══════════┘
                Forest one
 ┌──────────┐  ┌──────────┐
 │          │  │          │
 ┌────────────────────────────┐
 │ ▣  Forest one  ◀◀ ❚❚ ▶▶ ↻  │
 │    Up next ▣               │
 └────────────────────────────┘
```

### Clips in the grid

- **Video clips** show a still frame. Avoid black or nearly black frames, which are common at the start of a video *(default)*.
- **Audio clips** show the picture embedded in the file, if there is one. Otherwise they get generated artwork made of a color and the clip's own waveform, so that two clips look different and one clip always looks the same *(default)*. A small "♪ Audio" label marks them.
- **Names** are optional. A name appears below the picture. Without one, nothing is shown: no file name, date or placeholder.
- **Every clip has a heart button** in its top corner, outlined or filled. Tapping it adds or removes the favorite and never starts playback. Its touch area is at least 44 × 44 pt.

### Making the playing order obvious

People must understand that clips play one after the other, even though they are in a grid. Playing the next clip is simply what happens, so there is no setting for it. These cues are required:

1. The playing clip has an outline and moving sound bars, which move on to each new clip.
2. The player bar shows "Up next" with a picture of the clip that will really follow, also in shuffle. It is a label, separate from the skip button. With Repeat, it reads "Repeats".

There is no "Play All" button, because it suggests that tapping a clip plays only that clip. To hear everything, tap the first clip. There are no position numbers on the pictures.

### Shuffle and Repeat

- They are two separate switches, as in other music apps. When on, a button is filled with the accent color.
- **Shuffle** is at the head of the grid and in the full player, not in the player bar, because two of them on one screen confused testers. It needs no text.
- **Repeat** is in the player bar and the full player, and needs no text. Its symbol only shows a "1" when it is on, because testers otherwise thought it already was.

See [Grid test](#grid-test) for the evidence behind the playing order. It was done with an earlier control that named what happens when a snippet ends.

### Actions

- **Tap a clip:** it plays, and the grid stays open. The player bar appears at the bottom.
- **Tap the playing clip:** opens the full player *(default)*.
- **Long press:** a menu with Favorite, Rename and Delete *(default)*.
- **Drag:** changes the order. Pressing, holding and then dragging must work even if the menu has already opened.
- **Delete** asks for confirmation, because the app may hold the only remaining copy. The dialog shows the clip's picture and says: "This removes it from this app for good. Your original in Photos or Files is not touched." If the clip is playing, the next one starts; if it was paused, the next one loads paused *(default)*.

### Order

- There is exactly one order, shared by the full grid and the favorites filter.
- New clips go to the top. Clips imported together keep the order in which they were picked *(default)*.
- **Dragging while the favorites filter is on also changes the full order.** The moved clip goes directly before the favorite that now follows it. If it was moved to the end, it goes directly after the favorite that now precedes it. All other clips keep their relative order. A short message confirms it: "Moved here and in all snippets".

Example: the full order is A, b, C, d, E, and the favorites are A, C, E. Moving E before C in the filter shows A, E, C. The full order becomes A, b, E, C, d.

### Favorites filter

- "♡ Favorites" beside Shuffle at the head of the grid switches between all clips and favorites. When on, it is filled and the title reads "Favorites". It keeps its text, because a heart alone looks like the hearts on the clips.
- With no favorites, the filtered grid says to go back to all snippets and tap the heart on the ones you like, with a "Show All Snippets" button.

### Empty state

With no clips, the screen shows one sentence about what the app does and the buttons "Add from Photos" and "Add from Files". Shuffle and the filter are hidden *(default)*.

## Import

1. Tap **+** and choose "Add from Photos" or "Add from Files".
2. Pick one or more clips in the system picker. Photos shows only videos; Files accepts video and audio.
3. The clips appear at the top of the grid.

- Nothing starts playing, and current playback continues.
- No name or other input is requested, and no photo library permission is needed.
- The app stores its own copy, so a clip keeps working if the original is deleted. Originals are never changed.
- **Importing the same clip again adds it again.** There is no check and no message. The user can delete the extra copy.
- While a clip is being copied or fetched from iCloud, its place in the grid shows progress *(default)*.
- If some clips fail, the others are still imported. One message says how many failed and why, for example because a video has no sound or the format is unsupported *(default)*.

## Playback

### What plays next

- The following clip starts automatically, left to right and row by row. After the last one, the list starts over.
- Playback covers the view it was started from: all clips, or only favorites. Switching the filter does not affect it until the user taps a clip *(default)*.
- New order, imports, deletions and favorite changes apply to what plays next, without interrupting the current clip *(default)*.
- With **Repeat**, the same clip plays again. Skipping still changes the clip, and the new one then repeats *(default)*.
- With **Shuffle**, every clip plays once in random order before reshuffling, and never twice in a row if there is more than one. Tapping a clip starts there and continues randomly *(default)*.
- With both on, the clip repeats, and skipping leads to a random one.
- Switching either does not interrupt the current clip or start playback; it only affects what follows *(default)*.
- **Previous** restarts the clip after its first 3 seconds, and otherwise goes back one clip *(default)*. At the first clip there is nothing before it, so it restarts the clip.

### Sound

- Clips play at an even perceived volume. Loudness is measured once at import. Raising a quiet clip must not cause distortion.
- Each clip fades in and out briefly, without overlapping the next. Start with 0.3 s in and 0.5 s out, then adjust by ear *(default)*.
- The same fades apply when one clip repeats.
- There is no added silence between clips.
- Pausing, resuming and skipping respond immediately.

### Player bar

The bar shows the current clip's picture, its name if it has one, "Up next", previous, play/pause, next and Repeat. All buttons are always there, also with a single clip. While only favorites are playing, "Up next" reads "♥ Only favorites · Next", or "♥ Up next" where that does not fit. The bar is visible whenever a clip is loaded. Tapping it opens the full player.

### Full player

- Video clips show the moving video in full, without cropping. Audio clips show their artwork.
- The name is a button that opens renaming. Without a name it reads "Add Name" with a pencil. A name has no pencil.
- A ••• button offers Rename and Delete. Favorite is left out, because its button is already visible.
- Controls: progress with seeking, Shuffle, previous, play/pause, next, Repeat, and favorite.
- Next and previous use the skip symbols with a bar (`forward.end.fill`, `backward.end.fill`) everywhere in the app, because plain double arrows can be read as fast-forward.
- Swiping down closes it, and playback continues.

### Outside the app

- Sound continues when the phone is locked or another app is open. Returning to the app shows the video at the right position.
- The Lock Screen, Control Center and headphone buttons control play/pause, next, previous and seeking. They show the clip's picture and its name, or "Snippet" if it has none *(default)*. The second line reads "Snippet Player".
- Clips are audible when the phone is on silent *(default)*.
- Playback pauses for calls and resumes afterwards when iOS allows it. It also pauses when headphones are disconnected *(default)*.

### Reopening the app

After a full restart, the player bar shows the last clip, paused at its beginning. Shuffle, Repeat and the view it was playing from are kept. If no clips are left, there is no player bar.

## Data

Everything stays on the device. Each clip stores:

- an ID, and whether it is video or audio
- the copied media file and its picture
- its duration and measured loudness
- an optional name
- whether it is a favorite
- its position in the shared order

Names, favorites and order must survive restarts and app updates. A failed or cancelled import leaves no files behind, and deleting a clip removes all of its files.

## Technical notes

- Put playback, import, storage and Lock Screen controls behind dependency clients, so reducers can be tested without real media.
- Keep the order and next-clip rules as plain logic in reducers or value types, not in the audio code.
- iOS can pause a video when its app goes to the background. Continuing the sound needs explicit handling and must be tested on a real iPhone.
- Volume matching and fades must also work in the background, so they cannot depend on the player screen being visible.

## Accessibility

- With VoiceOver, a clip reads its name or "Snippet", its position, and whether it is a favorite or playing.
- Reordering is also possible without dragging.
- Text follows Dynamic Type. The moving sound bars respect Reduce Motion.

## Done when

Reducer tests cover:

- importing on top, importing the same clip twice, and partly failed imports
- reordering in both views, including the example above and moves to the start and end
- next, previous, end of list, Shuffle and Repeat, alone and together, switching them during playback, and playback from favorites
- deleting the playing clip, the last clip, and a clip that is up next
- restoring the last clip and settings

Checked on a real iPhone:

- a clip from Photos can be imported and played without typing anything
- sound continues across several clips with the phone locked, and Lock Screen controls work
- a quiet and a loud clip sound equally loud, and changes between clips are not abrupt
- video resumes in sync after returning to the app

The grid test below passes on screenshots of the finished app.

## Grid test

### Results from mockups

On 2026-12-22, mockups were compared in four rounds. Each tester was a new AI process that knew nothing about the app and saw one screenshot. It imagined tapping the third clip and leaving the phone alone for five minutes, then listed what might happen with probabilities. The table shows the approximate average probability given to playback continuing in order.

| Design, nothing playing yet | Continues |
| --- | --- |
| Play All and Shuffle buttons only | 20% |
| Small arrows between pictures | 24% |
| Play All, Shuffle and position numbers | 26% |
| Play All, Shuffle and a player bar with "Up next" | 50% |
| Numbers and the player bar together (earlier version of this spec) | 55% |
| Text line "played one after another" | 55% |
| "Autoplay next" switch | 69% |
| "When a snippet ends" as a text menu | 79% |
| **"When a snippet ends" with three visible choices** | **79%** |

Each average is from four testers using larger models. In the last round, two testers per design used a small model. They were confused by all three designs, often thinking the tap would be ignored while another clip was loaded in the bar. They are not in the averages.

The last round also asked how sure testers were about reaching a goal (six testers per design, all models):

| Goal | Earlier version | Text menu | Three choices |
| --- | --- | --- | --- |
| Repeat one clip | 34% | 68% | 74% |
| Play in random order | 90% | 55% | 73% |
| Play everything in order | 90% | 78% | 78% |

The three choices were chosen because they are as clear as the menu about the order, and make repeat and shuffle easier to find. The cost is that starting everything from the top or in shuffle is less obvious than with dedicated buttons.

AI testers only approximate people, and the numbers are useful for comparing designs, not as real success rates.

On 2026-12-23 the control was removed at the owner's request, in favor of the Shuffle and Repeat switches of other music apps. Four layouts were compared with three testers each, then the chosen one was tested with four new ones, all on mockups:

- Shuffle on one screen twice made testers unsure which one to tap (65 to 70%, against 75 to 93% with a single one).
- A repeat symbol with a "1" looked as if it was already on. Without it, all four read the state correctly.
- Without anything playing, all four expected the following clips to play in order, on average 77%.

### Repeating it on the finished app

1. Take one screenshot with a clip loaded but paused, and one with a clip playing, both with Shuffle and Repeat off.
2. Show each to at least four testers who know nothing about the app. Ask them to list what might happen, with probabilities, if they tap a clip (or leave the playing one alone) and put the phone down for five minutes. Do not mention order or lists.
3. It passes if continuing with the following clips is the most likely outcome for every tester, and averages at least 70%.

Subagents started inside a project session can receive the conversation and `AGENTS.md`, which gives the answer away. Use a separate `claude -p` process in an empty folder outside the project. Also ask one or two real people.

## Test of all screens

On 2026-12-22, AI testers without context used a clickable prototype of the whole app: 20 tasks checked by a program, and 11 questions graded by a separate process. There were three rounds of fixes, then a final round with new testers and reworded tasks, four testers each.

| Problem found | Before | Chosen solution | Final round |
| --- | --- | --- | --- |
| Name the song from the full player | 1 of 4 within 7 steps | "Add Name" | 4 of 4 in 3 steps |
| Remove a favorite | all tapped the heart, which played the clip | heart is a button | 4 of 4 in 1 step |
| Is the original in Photos safe when deleting? | 1 of 4 sure | text and picture in the dialog | 4 of 4 |
| Does moving a favorite change the full order? | 1 of 4 | message after moving | 3 of 4 |
| Which clips follow when playing favorites? | 1 of 4 | "♥ Only favorites · Next" | 1 of 4 by the strict rule; all 4 knew that non-favorites are skipped |

- In the final round, 19 of 20 tasks were completed by all testers. One tester failed to reorder, because the long-press menu opened first.
- For the empty favorites view, the grader still demanded the old long press and passed 1 of 4. The three rejected answers described the new heart button correctly.
- Asked which version they prefer, testers were split 3 to 3 on the grid with a heart on every clip, and preferred the new full player 4 to 2. Most found the old versions tidier.
- The five weakest points (what follows a clip, playing favorites, empty favorites, order after moving a favorite, reordering) were then retested with four new testers playing different kinds of people. All five passed 4 of 4 with the design unchanged. Two unclear questions had been corrected first, and the small model, which caused many of the earlier failures, was not used, so the results are not directly comparable.
- The prototype cannot test sound, fades, even volume, background playback, real video or accessibility. These need a real iPhone.
