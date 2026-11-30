# To Fix

Open bugs in the Inform app and in Zoom and CocoaGlk, found during the modernisation (`modernisation_plan.md`). When one is fixed, take it out of here and record the fix in the plan, with the work it was fixed in. Problems that belong in Inform Core itself are in `for_g.txt`, a local, git-ignored list.

Each says how it was found, and none has been seen in the app unless it says so.

## Extension projects

- **The Public Library page and the app disagree about their messages.** `messages_to_objc.js` posts `askInterfaceForLocalVersion`, `askInterfaceForLocalVersionText` and `downloadMultipleExtensions`, which `IFWebViewHelper` doesn't act on, and its `openURL` posts `openFile`, so the helper takes the URL for a file's path. Inform Core's `pl404.html` also uses the first two's return values at once, which WKWebView messages can't give, so this needs an asynchronous design on both sides (see `for_g.txt`). The helper had handlers for the first two under other names, which nothing reached and whose answers were thrown away; they were taken out (a84b8641), and the lookup of an installed extension's version will have to be written for that design. Older than this work; found reading the scripts (November 2026).
- **A download from the Public Library can't be installed once the next one has arrived.** Downloads go one at a time, and each is handed to the project controller as it arrives, which runs inbuild to report on it and keeps it as the one extension whose install the report's button confirms (`IFProjectController.installExtensionURL`, `confirmInbuildAction`). So if a second download arrives before the first's install is confirmed, its report takes the first's place, and the first has to be downloaded again. Older than this work (1ff5bca8, August 2023); found reading the code while removing the temporary copies of installed extensions (14 November 2026). Not seen in the app. Left for now (14 November 2026): downloads are meant to go one at a time, and the maintainer is content with that for now.
- **An example with a heading can't be tested in an extension project.** Inform 10.2 warns about files in a project's bundle that an ordinary project doesn't have, and an extension project always has some: `Source/extension.i7x` beside `story.ni`, and a skein for each example, `SkeinA.skein` and so on, in place of `Skein.skein` (`IFProjectFile`). That would only be a warning, but in Inform 10.2 a warning about a project's files stops ni with "internal error (Parse tree broken)" when the source has a heading, so testing an example whose source has one fails, as example E of Approaches by Emily Short, "Riverside Path", did for the maintainer (14 November 2026). Reproduced with the bundled ni on copies: with the skeins and `extension.i7x` moved out, the example compiles, and an ordinary project with a heading and one extra file fails the same way. Both halves are Inform Core's, and are in `for_g.txt` (items 13 and 14), with the question of what an extension project should look like for 10.2; the app's side is the layout, if Inform Core doesn't come to accept it.

## Documentation

- **Searching the documentation is slow.** Find in Files reads and parses every documentation page for each search, and the pages the app has shown since May 2024 are about 100 MB, five times the old ones. A search of the documentation takes about 15 seconds in the tests, in a Debug build, against 4 with the old pages, and the whole test run went from about 205 seconds to 374. The parsed text could be kept between searches, or made when the app is built. Found while making Find in Files search the new documentation (11 November 2026); not timed in the app. Left for now (14 November 2026): Release builds are faster, and the maintainer hopes to move the pages' CSS into a separate file, which should make it faster still.

## Found reading the app's code (30 November 2026)

Found reading all of the app's Swift, a folder at a time. The ones that stopped the app or lost work are fixed (see the plan's Phase 4). Of those left, the ones under "Building and running", apart from the story that ends, and the launcher's were read again in the code afterwards; the rest were read once. The ones marked "by script" had their premise shown by a small program outside the app. None has a test yet, and none was run in the app. Those marked "unverified" rest on something only the app can show.

### Building and running

- **Test Me, Replay Entire Skein or Export iFiction Record during a compile runs the old compile's next stage.** They're enabled while the compiler runs, which the plan says "stops that compile and starts another". `IFCompiler.prepareForLaunch` stops the task but queues stages only when the queue is empty, and during Inform 7 it still holds Inform 6, so Inform 6 alone runs, on the last build's `auto.inf` (or fails without one). The old story is tested, and counts as up to date until the source is saved again.
- **`compiling` stays true when the first stage can't be run.** `performCompile` calls `theCompiler.launch()` and then sets `compiling = true`; a stage that can't run posts `IFCompilerFinished` inside `launch()`, which sets it false first. Go, Release, Replay and Refresh Index then stay disabled. With "Run build.sh" on and no `~/build.sh`, Go does it.
- **Refresh Index counts as a compile of the story.** It runs only Inform 7, but `compileDidStart(forRelease: false)` and `compileDidSucceed()` are still called, so after Release and then Refresh Index, Go runs the story made for release (what 8eecbb4f fixed, by another way), and in an extension project a newly chosen test case runs the last one's story.
- **Stop during an extension project's test run leaves the run unfinished.** `stopProcess` ends the story but not the `IFTestCaseRun`, which only moves on from `inputSourceHasFinished` or a failed compile. Test Me and the replays stay disabled and "Testing n of m" stays up; the status view's cancel is only read at the next test case.
- **Playing to a knot beyond a "test me" types its commands again.** `IFSkein.inputSource(from:to:)` and `IFGamePage.setPointToRunTo` take the command of every knot on the way, the test's own among them, so the story runs them twice and the knots typed after them are added as a new thread.
- **A story that ends by itself isn't noticed.** `IFGamePage` has `taskHasStarted` but not `GlkViewDelegate`'s `taskHasFinished` or `taskHasCrashed`, so after QUIT the Stop button and "Story started at" stay. Zoom's side wasn't checked. Probably as it always was.

### Editing and finding

- **Undoing a pasted example with a section shown alone puts back the wrong text.** `IFSourcePage.pasteSourceCode` reads the text to restore from the whole file's storage with the view's selection, which is in the section's.
- **A preference change doesn't reach a section shown alone.** `IFSyntaxData.preferencesChanged` highlights everything again with `isHighlighting` true, when `didProcessEditing` returns before updating the restricted storages, so the section keeps its old fonts, colours and tab stops (dark text on dark paper after a change of theme) until it's shown again.
- **A `source:` link into an extension also moves the project's source.** `IFProjectController.selectSourceFile` always answers true, whether it showed a file of the project, opened an extension in its own window or put up its alert, so `IFWebViewHelper` and `IFErrorsPage` go on to `move(toSourceFileLine:)` in `story.ni`. `testASourceLinkToAFileThatCantBeShownDoesNothing` uses a stand-in that answers false.
- **A heading numbered in words at the end of its line isn't read when typing.** A symbol's name keeps its newline, so the number is `"Two\n"`, which isn't the spelling of 2. After `Chapter Two` alone on a line, a typed `Chapter` gets no number. By script. Renumber All Sections strips the ending first.
- **Replace All replaces inside what it has just put in.** Find All lists overlapping matches, and Replace All skips a later one only if the text there no longer equals the match; `--` to `-` in `x---y` gives `x-y`, and two spaces to one in a run of four gives one. By script, on a copy of the loop.
- **Smaller, in the Find panel:** finding a new phrase hides the regular expression help while that type is still chosen (`setLastSearch` calls `showAuxiliaryView(nil)`); Use Selection for Find leaves the panel's buttons disabled until something is typed; and Replace with `\1` after choosing a Find All result uses the last match's groups.
- **Replace in a running Glk story changes the transcript (unverified).** `IFFindTextView` replaces straight in the storage of any editable view, without `shouldChangeText`, which is how `GlkTextWindow` protects the text before the input. Replace All at a prompt would leave `inputPos` past the end of the text.
- **The headings page doesn't highlight a heading in an extension's documentation.** The story's root `IFHeaderNode` has no symbol, so `withLines` answers the root itself before the documentation's node is tried.
- **A project under `/private/…` may not have its highlights removed (unverified).** `IFProjectController` keeps a file's highlights by its path, which is standardised when they're removed and may not be when they're added. Whether a document's URL ever keeps `/private` isn't known; opening a project in `/tmp` would show.
- **Smaller:** a heading stays in the intelligence on the empty last line after a replacement that ends in a newline, and a table cut to one row keeps its elastic tab stops.

### Skein

- **Choosing a test case in an extension project marks it edited** and puts the skeins' titles on the undo stack: `IFProjectSkeins.setSkeinTestCaseTitles` sets every skein's root command with undo on, so the next Undo changes the roots back rather than the typing.
- **Smaller:** a transcript that is only white space is read back empty, though written with `xml:space="preserve"`; Set Winning Command doesn't mark the document changed; dragging a thread with the winning knot loses the star; the bless button on a knot with no transcripts flips with nothing changed; and an extension with more than 26 examples has skeins only for the first 26.

### Launcher, menus and preferences

- **The launcher's "Create Extension..." does nothing with no project open,** and hides the launcher. `IFAppDelegate.newExtension` acts only for the front project, since 4a93a1ce (July 2023). File › Add Extension to Project › Create a New Extension is enabled and does nothing in the same way.
- **Open Installed Extension can list each author twice.** `updateExtensionsMenu(forCompilerVersion:)` empties the menus and then asks for the authors, which can rebuild the list and post `IFCensusFinished` inside it; the nested call fills the menus and the outer one fills them again. Installing an extension already installed, from an extension project, does it. And with no project window in front the menus aren't made again at all after an install.
- **Export Extension saves with `project.save(self)`,** under a comment that says "without user interaction"; that's NSDocument's own save, which can ask about a changed file and skips the controller's `prepareToSave`.
- **The Results page's Back with the console shown does nothing,** and leaves `inhibitAddToHistory` raised so the next page isn't recorded: `openHistoricalURL` loads into `currentWebView`, which is nil for a text tab. The other pages follow navigations rather than count.
- **Smaller:** the preferences window's position is saved against its own screen's height and restored against the first screen's; unticking and ticking "Clean build files" clears "Also clean out index files"; the New Colour Scheme sheet suggests "Custom" when a theme "custom" exists, and then refuses it; and the install panel allows several files but installs one.
- **Unverified:** a second New Project begun while the first's save panel is open shares one `IFNewProject`, and the second save would write an empty project; and `IFPageBarView.performKeyEquivalent` compares only the characters, without modifiers or `isEnabled`, with `""` as most cells' key.

### Build scripts

Reported only, as they touch signing.

- **`post_archive.sh` can package the last archive's app.** The export's exit status isn't checked, only whether `$TMPDIR/Export/Inform.app` exists, and that folder is never emptied, so after a failed export the DMG is made from the app exported before, and "OK" is printed.
- **`final_build_phase.sh` and `compiler_injection.sh`** don't quote `${TARGET_BUILD_DIR}`, `${SRCROOT}` and the rest, and `eval` splits paths again, so a checkout in a folder with a space in its name fails; without `set -e` on an ordinary build, a `codesign` or `cp` that fails is passed over and "Signed!" still printed; and `CODESIGN_ALLOCATE` is fixed at `/Applications/Xcode.app`.
- **`cli_build.sh --update-baseline`** replaces the baseline after a build that failed.

## Zoom and CocoaGlk

Found looking for bugs in Zoom and CocoaGlk at `origin/madds` (15 November 2026; see the plan's Phase 4), and to be fixed upstream. None has been seen in the app.

- **Reading a text file is slow, though not wrong.** CocoaGlk buffers a binary file opened only to read, on the interpreter's side, but not a text file, so each `glk_get_char_stream` from a text file takes a round trip to Inform. A Unicode text file is decoded by `GlkUTF8Stream` a byte or two at a time, so each character read from it takes one, by whichever call. This said that read-only binary files were slow, which was wrong (corrected 16 November 2026).
- The static analyser's findings in their own code, which were listed here, were checked by hand. Apart from `glk_style_measure`'s (in the plan), they are false positives, or small leaks in Zoom's `debug.c` and `rc.c`, of debugging information and at start-up.

## GitHub issues

- Open on 6 November 2026: #29 (dark mode for the story view) and #31 (colour-blind options), both requests for features rather than bugs.
