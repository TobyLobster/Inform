//
//  IFProjectControllerTests.swift
//  InformTests
//

import WebKit
import XCTest

/// User defaults kept in memory, so that the tests never read or write the user's own
private final class MemoryDefaults: UserDefaults {
    var values: [String: Any] = [:]

    init() {
        super.init(suiteName: "IFProjectControllerTests.never-written")!
    }

    override func object(forKey defaultName: String) -> Any? {
        return values[defaultName]
    }

    override func set(_ value: Any?, forKey defaultName: String) {
        values[defaultName] = value
    }

    override func removeObject(forKey defaultName: String) {
        values[defaultName] = nil
    }
}

/// A project controller whose window, once loaded, isn't given an autosave name, which would keep its frame in the
/// user's preferences, nor hides the welcome window
private final class TestProjectController: IFProjectController {
    override func windowDidLoad() {
    }

    /// Nor keeps the panes' widths in the user's preferences when the split views lay them out
    override func splitViewDidResizeSubviews(_ notification: Notification) {
    }

    /// Whether the commands running out, which plays Play All's next thread, is only counted
    var countsFinishedInput = false
    var timesInputFinished = 0

    override func inputSourceHasFinished(_ source: Any?) {
        if countsFinishedInput {
            timesInputFinished += 1
        } else {
            super.inputSourceHasFinished(source)
        }
    }
}

/// The project window's controller, with its real window and panes, kept off the screen and never shown
@MainActor
final class IFProjectControllerTests: XCTestCase, @unchecked Sendable {
    private let story = "\"Lighthouse\" by Me\n\nThe Lamp Room is a room.\n\nThe great lamp is in the Lamp Room.\n"

    private var folder: URL!
    private var project: IFProject!
    private var controller: TestProjectController!
    private var window: NSWindow!
    /// The panes, which show the source and the documentation at first
    private var left: IFProjectPane!
    private var right: IFProjectPane!

    override func setUpWithError() throws {
        try MainActor.assumeIsolated {
            try super.setUpWithError()

            folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            let source = folder.appendingPathComponent("Lighthouse.inform/Source", isDirectory: true)
            try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
            try Data(story.utf8).write(to: source.appendingPathComponent("story.ni"))
            try Data("Remember the lamp.\n".utf8).write(to: source.appendingPathComponent("Notes.txt"))

            // An index, as a translation leaves, which the panes find as they're set up
            let index = folder.appendingPathComponent("Lighthouse.inform/Index", isDirectory: true)
            try FileManager.default.createDirectory(at: index, withIntermediateDirectories: true)
            try Data("<html><body>Welcome</body></html>".utf8).write(to: index.appendingPathComponent("Welcome.html"))
            try Data("<html><body>Actions</body></html>".utf8).write(to: index.appendingPathComponent("Actions.html"))
            project = try IFProject(contentsOf: folder.appendingPathComponent("Lighthouse.inform"),
                                    ofType: "org.inform-fiction.project")

            controller = TestProjectController()
            project.addWindowController(controller)
            window = try XCTUnwrap(controller.window)
            window.setFrameOrigin(NSPoint(x: -20000, y: -20000))

            left = try XCTUnwrap(controller.sourcePane)
            right = try XCTUnwrap(controller.auxPane)
        }
    }

    override func tearDownWithError() throws {
        try MainActor.assumeIsolated {
            // The panes' pages each start a process of their own to load in, which are let finish first, or
            // they're still starting as the tests after these run, and slow them
            waitForPagesToLoad(in: [left, right].compactMap { $0 })

            controller?.close()
            project?.close()
            left = nil
            right = nil
            window = nil
            controller = nil
            project = nil
            if let folder {
                try? FileManager.default.removeItem(at: folder)
            }
            try super.tearDownWithError()
        }
    }

    /// Waits for the web views in the panes' pages, shown or not, to finish loading
    private func waitForPagesToLoad(in panes: [IFProjectPane]) {
        var webViews: [WKWebView] = []
        func find(in view: NSView) {
            if let webView = view as? WKWebView {
                webViews.append(webView)
            } else {
                view.subviews.forEach(find(in:))
            }
        }
        for pane in panes {
            pane.tabView.tabViewItems.compactMap { $0.view }.forEach(find(in:))
        }

        let limit = Date(timeIntervalSinceNow: 10)
        while webViews.contains(where: { $0.isLoading }) && Date() < limit {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
        }
        XCTAssertFalse(webViews.contains { $0.isLoading }, "The panes' pages didn't finish loading")
    }

    /// A file's highlights, each its line and style
    private func highlights(_ file: String) -> [[UInt32]]? {
        return controller.highlights(forFile: file)?.map { $0.map { $0.uint32Value } }
    }

    /// The identifier of the page a pane shows, its class's name
    private func pageShown(_ pane: IFProjectPane) -> String? {
        return pane.tabView.selectedTabViewItem?.identifier as? String
    }

    // MARK: - The panes

    func testTheSourceIsOnTheLeftAndTheDocumentationOnTheRightAtFirst() throws {
        XCTAssertFalse(left === right)
        XCTAssertEqual(left.currentView, .sourcePane)
        XCTAssertEqual(right.currentView, .documentationPane)
        XCTAssertTrue(left.paneView.window === window)
        XCTAssertTrue(right.paneView.window === window)
        XCTAssertLessThan(left.paneView.convert(left.paneView.bounds, to: nil).minX,
                          right.paneView.convert(right.paneView.bounds, to: nil).minX)
    }

    func testEachPaneIsOppositeTheOther() {
        XCTAssertTrue(controller.oppositePane(left) === right)
        XCTAssertTrue(controller.oppositePane(right) === left)
        XCTAssertNil(controller.oppositePane(IFProjectPane()))
    }

    func testTheIndexGoesInAPaneShowingItOrWhereTheDocumentationGoes() {
        XCTAssertTrue(controller.indexPane === right)
        left.selectView(of: .indexPane)
        XCTAssertTrue(controller.indexPane === left)
    }

    func testNoPaneRunsAGameAtFirst() {
        XCTAssertNil(controller.runningGamePane)
        XCTAssertFalse(controller.isRunningGame)
    }

    func testOnceTheWindowHasClosedThereAreNoPanes() {
        controller.close()

        XCTAssertNil(controller.sourcePane)
        XCTAssertNil(controller.auxPane)
        XCTAssertNil(controller.indexPane)
        XCTAssertNil(controller.runningGamePane)
        XCTAssertNil(controller.oppositePane(left))
    }

    /// Once its window has closed, the controller is freed, with its window and panes. (This is another project's
    /// controller, as the test's own is still held, made in a pool of its own, so that nothing autoreleased holds it.)
    func testOnceTheWindowHasClosedTheControllerIsFreed() throws {
        weak var closedController: TestProjectController?
        weak var closedWindow: NSWindow?
        weak var closedPane: IFProjectPane?
        try autoreleasepool {
            let otherProject = try IFProject(contentsOf: folder.appendingPathComponent("Lighthouse.inform"),
                                             ofType: "org.inform-fiction.project")
            let otherController = TestProjectController()
            otherProject.addWindowController(otherController)
            let otherWindow = try XCTUnwrap(otherController.window)
            otherWindow.setFrameOrigin(NSPoint(x: -20000, y: -20000))

            closedController = otherController
            closedWindow = otherWindow
            closedPane = otherController.sourcePane

            waitForPagesToLoad(in: [otherController.sourcePane, otherController.auxPane].compactMap { $0 })
            otherController.close()
            otherProject.close()
        }

        // AppKit may hold the window until the run loop has run
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))

        XCTAssertNil(closedController)
        XCTAssertNil(closedWindow)
        XCTAssertNil(closedPane)
    }

    // MARK: - Switching tabs and panes

    func testTheTabCommandsDoNothingWithNoCurrentPane() {
        XCTAssertFalse(controller.hasCurrentTabView)

        controller.tabIndex(nil)
        controller.tabSkein(nil)

        XCTAssertEqual(left.currentView, .sourcePane)
        XCTAssertEqual(right.currentView, .documentationPane)
    }

    func testTheTabCommandsSwitchTheCurrentPanesTab() {
        controller.changeFirstResponder(right.tabView)
        XCTAssertTrue(controller.hasCurrentTabView)
        XCTAssertFalse(controller.isSourcePaneCurrent)

        controller.tabIndex(nil)
        XCTAssertEqual(right.currentView, .indexPane)
        controller.tabSkein(nil)
        XCTAssertEqual(right.currentView, .skeinPane)
        controller.tabErrors(nil)
        XCTAssertEqual(right.currentView, .errorPane)
        controller.tabExtensions(nil)
        XCTAssertEqual(right.currentView, .extensionsPane)
        controller.tabSettings(nil)
        XCTAssertEqual(pageShown(right), IFSettingsPage.description())
        controller.tabDocumentation(nil)
        XCTAssertEqual(right.currentView, .documentationPane)
        controller.tabSource(nil)
        XCTAssertEqual(right.currentView, .sourcePane)

        XCTAssertEqual(left.currentView, .sourcePane)
    }

    func testTheGameTabDoesNothingWithNoGameRunning() {
        controller.changeFirstResponder(right.tabView)
        controller.tabGame(nil)
        XCTAssertEqual(right.currentView, .documentationPane)
    }

    /// Each page a pane shows in a pass of the run loop of its own is an event in its history, which Back and Forward
    /// replay. A page that shows a web page records loading it too, so the pages load first, and the pages shown
    /// load nothing.
    func testBackAndForwardShowAgainWhatAPaneShowed() {
        waitForPagesToLoad(in: [right])
        let pages = [IFSourcePage.description(), IFErrorsPage.description(), IFSettingsPage.description()]
        for page in pages {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
            right.tabView.selectTabViewItem(withIdentifier: page)
        }
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
        XCTAssertEqual(pageShown(right), pages[2])

        right.goBackwards(nil)
        XCTAssertEqual(pageShown(right), pages[1])
        right.goBackwards(nil)
        XCTAssertEqual(pageShown(right), pages[0])
        right.goForwards(nil)
        XCTAssertEqual(pageShown(right), pages[1])
        right.goForwards(nil)
        XCTAssertEqual(pageShown(right), pages[2])
    }

    func testGoingToEachPaneMakesItCurrent() {
        controller.gotoLeftPane(nil)
        XCTAssertTrue(controller.isSourcePaneCurrent)
        controller.gotoRightPane(nil)
        XCTAssertFalse(controller.isSourcePaneCurrent)
        XCTAssertTrue(controller.hasCurrentTabView)

        controller.switchPanes(nil)
        XCTAssertTrue(controller.isSourcePaneCurrent)
        controller.switchPanes(nil)
        XCTAssertFalse(controller.isSourcePaneCurrent)
    }

    func testGoingToThePaneWithTheSourceActivatesItsTextView() {
        XCTAssertFalse(controller.isTextViewFirstResponder)

        controller.gotoLeftPane(nil)

        XCTAssertTrue(controller.isTextViewFirstResponder)
        XCTAssertTrue(controller.firstResponderHasIntelligence)
        XCTAssertEqual(controller.firstResponderSelectionLength, 0)
    }

    func testShowingAnIndexTabShowsTheIndexWhereTheDocumentationGoes() {
        let item = NSMenuItem()
        item.tag = Int(IFIndexTabType.actions.rawValue)

        controller.showIndexTab(item)

        XCTAssertEqual(left.currentView, .sourcePane)
        XCTAssertEqual(right.currentView, .indexPane)
    }

    /// Shows the Settings page on the right, as the page shown before the index, once the documentation has loaded,
    /// and then an index tab, waiting for it to load
    private func showAnIndexTabAfterTheSettings() {
        waitForPagesToLoad(in: [right])
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
        right.tabView.selectTabViewItem(withIdentifier: IFSettingsPage.description())
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))

        let item = NSMenuItem()
        item.tag = Int(IFIndexTabType.actions.rawValue)
        controller.showIndexTab(item)
        waitForPagesToLoad(in: [right])
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
        XCTAssertEqual(pageShown(right), IFIndexPage.description())
    }

    /// Showing an index tab from another page is one step in the pane's history, though the tab starts to load in a
    /// later pass of the run loop than the page is shown in
    func testOneBackLeavesAnIndexTabShownFromAnotherPage() {
        showAnIndexTabAfterTheSettings()

        right.goBackwards(nil)
        XCTAssertEqual(pageShown(right), IFSettingsPage.description())
        right.goForwards(nil)
        XCTAssertEqual(pageShown(right), IFIndexPage.description())
    }

    /// Opening a page of the documentation from another page is one step in the pane's history
    func testOneBackLeavesADocumentationPageOpenedFromAnotherPage() {
        waitForPagesToLoad(in: [right])
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
        right.tabView.selectTabViewItem(withIdentifier: IFSettingsPage.description())
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))

        controller.docRecipes(nil)
        waitForPagesToLoad(in: [right])
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
        XCTAssertEqual(pageShown(right), IFDocumentationPage.description())

        right.goBackwards(nil)
        XCTAssertEqual(pageShown(right), IFSettingsPage.description())
    }

    /// Opening the extensions' page from another page is one step in the pane's history
    func testOneBackLeavesTheExtensionsOpenedFromAnotherPage() {
        waitForPagesToLoad(in: [right])
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
        right.tabView.selectTabViewItem(withIdentifier: IFSettingsPage.description())
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))

        controller.docExtensions(nil)
        waitForPagesToLoad(in: [right])
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
        XCTAssertEqual(pageShown(right), IFExtensionsPage.description())

        right.goBackwards(nil)
        XCTAssertEqual(pageShown(right), IFSettingsPage.description())
    }

    /// A link in the index to the source shows its line, and isn't a step in the pane's history, as the index stays
    /// as it was
    func testALinkFromTheIndexToTheSourceIsntAStepBack() throws {
        showAnIndexTabAfterTheSettings()
        let webView = try XCTUnwrap(right.indexPage.view.subviews.compactMap { $0 as? WKWebView }.first)
        let indexURL = webView.url

        webView.load(URLRequest(url: try XCTUnwrap(URL(string: "source:story.ni#line3"))))
        waitForPagesToLoad(in: [right])
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
        XCTAssertTrue(highlights("story.ni")?.contains([3, IFLineStyle.error.rawValue]) ?? false)
        XCTAssertEqual(webView.url, indexURL)

        right.goBackwards(nil)
        XCTAssertEqual(pageShown(right), IFSettingsPage.description())
    }

    func testWithNoIndexTheIndexCantBeShown() throws {
        try FileManager.default.removeItem(at: folder.appendingPathComponent("Lighthouse.inform/Index"))
        left.indexPage.updateIndexView()
        right.indexPage.updateIndexView()
        let item = NSMenuItem()
        item.tag = Int(IFIndexTabType.actions.rawValue)

        controller.showIndexTab(item)

        XCTAssertEqual(right.currentView, .documentationPane)
        XCTAssertFalse(controller.canSelectIndexTab(IFIndexTabType.actions.rawValue))
    }

    func testTheDocumentationCommandsShowItWhereTheDocumentationGoes() {
        controller.docExtensions(nil)
        XCTAssertEqual(right.currentView, .extensionsPane)

        controller.docRecipes(nil)
        XCTAssertEqual(right.currentView, .documentationPane)
        // The contents of the Recipe Book the app shows (Rdoc1.html was the first page of the old one)
        let webView = right.documentationPage.view.subviews.compactMap { $0 as? WKWebView }.first
        XCTAssertEqual(webView?.url?.absoluteString, "inform:/RB_index.html")

        right.selectView(of: .indexPane)
        controller.docIndex(nil)
        XCTAssertEqual(right.currentView, .documentationPane)

        XCTAssertEqual(left.currentView, .sourcePane)
    }

    // MARK: - The source

    func testSelectingOneOfTheProjectsFilesShowsItInTheSourcePane() {
        XCTAssertTrue(controller.selectSourceFile("Notes.txt"))
        XCTAssertEqual(((left.sourcePage.currentFile ?? "") as NSString).lastPathComponent, "Notes.txt")
    }

    /// A line of a file that isn't the project's, as an extension shown in a window of its own, isn't moved to in the
    /// project's source
    func testMovingToALineOfAFileThatIsntTheProjectsDoesNothing() throws {
        left.selectView(of: .errorPane)
        controller.move(toLine: 3, inSourceFile: "Locksmith.i7x")
        XCTAssertEqual(left.currentView, .errorPane)
        XCTAssertNotEqual(right.currentView, .sourcePane)

        controller.move(toLine: 3, inSourceFile: "story.ni")
        XCTAssertEqual(right.currentView, .sourcePane)
    }

    func testMovingToALineShowsTheSourceWhereItGoes() throws {
        left.selectView(of: .errorPane)

        controller.move(toSourceFileLine: 3)

        XCTAssertEqual(left.currentView, .errorPane)
        XCTAssertEqual(right.currentView, .sourcePane)
        let textView = try XCTUnwrap(window.firstResponder as? NSTextView)
        XCTAssertTrue(textView.isDescendant(of: right.paneView))
        XCTAssertEqual(textView.selectedRange(),
                       NSRange(location: (story as NSString).range(of: "The Lamp Room").location, length: 0))
    }

    func testHighlightsLinesOfTheProjectsFiles() {
        XCTAssertNil(highlights("story.ni"))

        controller.highlightSourceFileLine(3, inFile: "story.ni", style: .error)
        controller.highlightSourceFileLine(1, inFile: "story.ni", style: .neutral)
        controller.highlightSourceFileLine(1, inFile: "Notes.txt", style: .error)

        XCTAssertEqual(highlights("story.ni"), [[3, IFLineStyle.error.rawValue], [1, IFLineStyle.neutral.rawValue]])
        XCTAssertEqual(highlights("Notes.txt"), [[1, IFLineStyle.error.rawValue]])
    }

    func testRemovesHighlightsOfAStyle() {
        controller.highlightSourceFileLine(3, inFile: "story.ni", style: .error)
        controller.highlightSourceFileLine(1, inFile: "story.ni", style: .neutral)
        controller.highlightSourceFileLine(1, inFile: "Notes.txt", style: .error)

        controller.removeHighlights(inFile: "story.ni", of: .error)
        XCTAssertEqual(highlights("story.ni"), [[1, IFLineStyle.neutral.rawValue]])
        XCTAssertEqual(highlights("Notes.txt"), [[1, IFLineStyle.error.rawValue]])

        controller.highlightSourceFileLine(3, inFile: "story.ni", style: .error)
        controller.removeHighlights(of: .error)
        XCTAssertEqual(highlights("story.ni"), [[1, IFLineStyle.neutral.rawValue]])
        XCTAssertEqual(highlights("Notes.txt"), [])
    }

    func testRemovesTheTemporaryHighlights() {
        controller.highlightSourceFileLine(3, inFile: "story.ni", style: .error)
        controller.highlightSourceFileLine(4, inFile: "story.ni", style: .warning)
        controller.highlightSourceFileLine(1, inFile: "story.ni", style: .neutral)
        controller.highlightSourceFileLine(2, inFile: "Notes.txt", style: .highlight)

        controller.removeAllTemporaryHighlights()

        XCTAssertEqual(highlights("story.ni"), [[1, IFLineStyle.neutral.rawValue]])
        XCTAssertEqual(highlights("Notes.txt"), [])
    }

    // MARK: - Find in Files

    /// A result in the documentation opens its page at its anchor where the documentation goes, with its match
    /// selected, here in the second of two code extracts in WI_11_3 that start "(About the paranormal."
    func testAResultInTheDocumentationIsShownSelected() throws {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "WI_11_3", withExtension: "html"))
        let parser = IFDocParser(html: try String(contentsOf: url, encoding: .utf8))
        let code = try XCTUnwrap(parser.codeInfo.first { $0.anchorTag == "code612" })
        let text = parser.plainText as NSString
        let location = text.range(of: "paranormal", range: code.range).location
        var range = NSRange()
        let context = IFFindInFiles.getContextFromText(text as String,
                                                       withLocation: UInt(location),
                                                       andLength: 10,
                                                       findingContextRange: &range)

        controller.searchShowSelectedItem(atLocation: location,
                                          phrase: "paranormal",
                                          inFile: url.path,
                                          type: .documentationSource,
                                          anchorTag: "code612",
                                          context: context,
                                          rangeInContext: range)

        XCTAssertEqual(right.currentView, .documentationPane)
        let webView = try XCTUnwrap(right.documentationPage.view.subviews.compactMap { $0 as? WKWebView }.first)
        XCTAssertEqual(webView.url?.absoluteString, "inform:/WI_11_3.html#code612")
        func selected() -> String? {
            let evaluated = expectation(description: "evaluated")
            var anchor: String?
            webView.evaluateJavaScript("""
                (node => node && node.parentElement.closest("blockquote").querySelector("a").id)
                    (window.getSelection().anchorNode) || ""
                """) { value, _ in
                anchor = value as? String
                evaluated.fulfill()
            }
            wait(for: [evaluated], timeout: 10)
            return anchor
        }
        let limit = Date(timeIntervalSinceNow: 10)
        while selected() != "code612" && Date() < limit {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
        }
        XCTAssertEqual(selected(), "code612")
    }

    // MARK: - Test cases

    func testShowingATestCaseTheToolbarDoesntHaveDoesNothing() {
        XCTAssertFalse(controller.showTestCase("A", skeinNode: 0))
        XCTAssertEqual(left.currentView, .sourcePane)
        XCTAssertEqual(right.currentView, .documentationPane)
    }

    // MARK: - Playing the skein

    /// The game page tells the controller when the commands it was given, by the skein or a test case, have run
    /// out. A moment later the controller reports on the skein, when testing, and plays the next of the skein's
    /// threads, when playing them all.
    func testCommandsRunningOutWithNothingMoreToPlayDoesNothing() {
        controller.inputSourceHasFinished(nil)

        // The controller looks once the run loop has run (and any exception it raised fails the test)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))

        XCTAssertFalse(controller.isRunningGame)
        XCTAssertFalse(controller.isCurrentlyTesting)
    }

    /// Starts Play All, which plays nothing, as the commands running out is only counted
    private func startPlayAll() {
        controller.countsFinishedInput = true
        _ = controller.perform(NSSelectorFromString("runCompilerOutputAndEntireSkein"))
        XCTAssertEqual(controller.timesInputFinished, 1)
        XCTAssertTrue(controller.isPlayingAll)
    }

    /// Stopping the story drops the threads Play All has left to play, as Replay does, so that they aren't played
    /// when the commands of whatever is played next run out
    func testStoppingTheStoryStopsPlayAll() {
        XCTAssertFalse(controller.isPlayingAll)
        startPlayAll()
        controller.stopProcess(nil)
        XCTAssertFalse(controller.isPlayingAll)
    }

    /// As does the skein stopping the story, to play to a knot from the start
    func testTheSkeinStoppingTheStoryStopsPlayAll() {
        startPlayAll()
        controller.stopGame()
        XCTAssertFalse(controller.isPlayingAll)
    }

    // MARK: - Run-time problems

    /// When inbuild can't turn a run-time problem's Markdown into a page, the page it writes about the error is
    /// shown in its place
    func testARunTimeProblemInbuildCantConvertShowsItsErrorPage() {
        // The folder the story names has no Markdown for the problem
        controller.runtimeError("Missing", inDirectory: folder.path)

        XCTAssertEqual(pageShown(left), IFErrorsPage.description())
        XCTAssertTrue(left.compilerController.viewTabs.contains { $0.tabId == .tabRuntime })
        XCTAssertEqual(left.compilerController.selectedTabId, .tabRuntime)
    }

    // MARK: - Installing extensions

    /// An extension is installed from its copy in the project's temporary folder. The copy stays while inbuild reports
    /// on the extension, as the install has yet to be confirmed, and goes once the confirmed install has run.
    func testInstallingAnExtensionRemovesItsCopyOnceInstalled() throws {
        let file = folder.appendingPathComponent("Lamplighting.i7x")
        try "Lamplighting by Jane Doe begins here.\n\nA lamp is a kind of thing.\n\nLamplighting ends here.\n"
            .write(to: file, atomically: true, encoding: .utf8)
        let copy = try XCTUnwrap(IFNewExtensionsManager.shared.copy(withUnzip: file, toProjectTemporary: project,
                                                                    extensionName: "Lamplighting.i7x"))
        let extensions = folder.appendingPathComponent("Lighthouse.materials/Extensions", isDirectory: true)
        // Where inbuild writes its report, which a project has once the app has saved it
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("Lighthouse.inform/Build"),
                                                withIntermediateDirectories: true)

        controller.installExtensionURL(copy)
        XCTAssertTrue(FileManager.default.fileExists(atPath: copy.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: extensions.appendingPathComponent("Jane Doe").path))

        controller.confirmInbuildAction()
        let installed = extensions.appendingPathComponent("Jane Doe/Lamplighting.i7x")
        XCTAssertTrue(FileManager.default.fileExists(atPath: installed.path))
        let temporary = extensions.appendingPathComponent("Reserved/Temporary")
        XCTAssertFalse(FileManager.default.fileExists(atPath: temporary.path))
    }

    // MARK: - The window

    func testTheWindowIsTitledWithTheProjectsName() {
        XCTAssertEqual(controller.windowTitle(forDocumentDisplayName: "Lighthouse"), "Lighthouse")
    }

    /// A compile whose first stage can't be run is over as soon as it's begun, and isn't left as if still running, with
    /// Go and Release disabled.
    func testACompileWhoseFirstStageCantBeRunIsntLeftCompiling() throws {
        try XCTSkipIf(IFUtility.isSandboxed, "The sandboxed app never runs build.sh")
        try XCTSkipIf(FileManager.default.fileExists(atPath: ("~/build.sh" as NSString).expandingTildeInPath),
                      "There's a build.sh to run")
        let preferences = IFPreferences(userDefaults: MemoryDefaults())
        preferences.runBuildSh = true
        project.compiler.preferences = preferences

        nonisolated(unsafe) var couldntRun = false
        let observer = NotificationCenter.default.addObserver(forName: .IFCompilerFinished, object: project.compiler,
                                                              queue: nil) { notification in
            couldntRun = notification.userInfo?["couldntRun"] as? Bool ?? false
        }
        defer { NotificationCenter.default.removeObserver(observer) }

        controller.compile(nil)
        XCTAssertTrue(couldntRun)
        XCTAssertFalse(controller.isCompiling)
    }

    /// An extension project, Lamplighting, with a controller whose window isn't loaded
    private func makeExtensionProject() throws -> (IFProject, TestProjectController) {
        let extensionURL = folder.appendingPathComponent("Lamplighting.i7xp")
        let source = extensionURL.appendingPathComponent("Source", isDirectory: true)
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        try Data("Lamplighting by Jane Doe begins here.\n\nLamplighting ends here.\n".utf8)
            .write(to: source.appendingPathComponent("extension.i7x"))
        let extensionProject = try IFProject(contentsOf: extensionURL, ofType: "org.inform-fiction.xproject")

        let extensionController = TestProjectController()
        extensionController.document = extensionProject
        return (extensionProject, extensionController)
    }

    func testAnExtensionProjectsWindowSaysSo() throws {
        let (extensionProject, extensionController) = try makeExtensionProject()
        defer { extensionProject.close() }

        XCTAssertEqual(extensionController.windowTitle(forDocumentDisplayName: "Lamplighting"),
                       IFUtility.localizedString("Extension Project") + " - Lamplighting")
    }

    // MARK: - The menu

    func testTheMenusStateForAStoryProject() {
        XCTAssertFalse(controller.isExtensionProject)
        XCTAssertFalse(controller.isCurrentlyTesting)
        XCTAssertFalse(controller.isTestAllCasesSelected)
        XCTAssertEqual(controller.numberOfToolbarTestCases, 0)
        XCTAssertNil(controller.toolbarTestCase)
        XCTAssertFalse(controller.isCompilerRunning)
        XCTAssertFalse(controller.isCompiling)
        XCTAssertTrue(controller.isUsingNaturalInform)
        XCTAssertFalse(controller.hasCurrentTabView)
        XCTAssertFalse(controller.isSourcePaneCurrent)
        XCTAssertTrue(controller.hasCurrentSkein)
        XCTAssertTrue(controller.canSelectIndexTab(IFIndexTabType.actions.rawValue))
        XCTAssertFalse(controller.canSelectIndexTab(IFIndexTabType.world.rawValue))
    }

    func testAnExtensionProjectShowsNoSkeinUntilATestCaseIsChosen() throws {
        let (extensionProject, extensionController) = try makeExtensionProject()
        defer { extensionProject.close() }

        XCTAssertFalse(extensionController.hasCurrentSkein)

        extensionProject.selectSkein(0)
        XCTAssertTrue(extensionController.hasCurrentSkein)
    }

    func testTheMenuIsEnabledFromTheControllersState() {
        let stop = NSMenuItem(title: "Stop", action: #selector(IFProjectController.stopProcess(_:)), keyEquivalent: "")
        let go = NSMenuItem(title: "Go", action: #selector(IFProjectController.compileAndRun(_:)), keyEquivalent: "")

        XCTAssertFalse(controller.validateMenuItem(stop))
        XCTAssertTrue(controller.validateMenuItem(go))
    }

    // MARK: - Settings

    func testAChangeToTheProjectsSettingsMarksItEdited() {
        XCTAssertFalse(project.isDocumentEdited)

        NotificationCenter.default.post(name: .IFSetting, object: project.settings)

        XCTAssertTrue(project.isDocumentEdited)
    }

    func testAChangeToAnotherProjectsSettingsDoesntMarkItEdited() {
        NotificationCenter.default.post(name: .IFSetting, object: IFCompilerSettings())

        XCTAssertFalse(project.isDocumentEdited)
    }
}
