//
//  IFGamePageTests.swift
//  InformTests
//

import XCTest

/// User defaults kept in memory, so that preferences made with them never write the user's
private final class MemoryDefaults: UserDefaults {
    var values: [String: Any]

    init(_ values: [String: Any] = [:]) {
        self.values = values
        super.init(suiteName: "IFGamePageTests.never-written")!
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

/// A project controller with no window, whose document is the project the test gives it, and which records what the
/// game page tells it
private final class ProjectControllerStandIn: IFProjectController {
    /// The project, which the page asks for its skein and its location
    var project: IFProject?
    /// What has told the controller that a Glk story has started
    private(set) var startedSenders: [Any?] = []
    /// What the controller has been told has finished typing commands
    private(set) var finishedSources: [Any?] = []
    /// How often the controller has been told that the story is waiting for input
    private(set) var timesWaitingForInput = 0

    override var document: AnyObject? {
        get {
            return project
        }
        set {
        }
    }

    /// No window, so that a project's isn't loaded, as its toolbar manager asks for it whenever any window resizes
    override var window: NSWindow? {
        get {
            return nil
        }
        set {
        }
    }

    override func glkTaskHasStarted(_ sender: Any?) {
        startedSenders.append(sender)
    }

    override func inputSourceHasFinished(_ source: Any?) {
        finishedSources.append(source)
    }

    override func zoomViewIsWaitingForInput() {
        timesWaitingForInput += 1
    }
}

@MainActor
final class IFGamePageTests: XCTestCase, @unchecked Sendable {
    private var controller: ProjectControllerStandIn?
    /// A folder for the project, removed after each test
    private var folder: URL?

    override func setUpWithError() throws {
        try MainActor.assumeIsolated {
            try super.setUpWithError()

            // A project controller that doesn't watch for settings changing, and so doesn't make the project window's
            // toolbar for them, which saves its configuration in the user's preferences.
            let controller = ProjectControllerStandIn()
            NotificationCenter.default.removeObserver(controller)
            self.controller = controller

            let folder = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            self.folder = folder
        }
    }

    override func tearDownWithError() throws {
        try MainActor.assumeIsolated {
            controller = nil
            if let folder {
                try FileManager.default.removeItem(at: folder)
            }
            folder = nil
            try super.tearDownWithError()
        }
    }

    // MARK: - Helpers

    /// A game page for a project called Test in the test's folder, which no story has run in
    private func makePage() throws -> IFGamePage {
        let project = IFProject()
        project.fileURL = try XCTUnwrap(folder).appendingPathComponent("Test.inform")

        let controller = try XCTUnwrap(controller)
        controller.project = project
        return IFGamePage(projectController: controller)
    }

    /// The page as the delegate of a Glk view, as it makes itself when it runs a Glk story
    private func glkDelegate(_ page: IFGamePage) throws -> GlkViewDelegate {
        return try XCTUnwrap(page as? GlkViewDelegate)
    }

    /// The page as the delegate of a Zoom view, as it makes itself when it runs a Z-machine story
    private func zoomDelegate(_ page: IFGamePage) throws -> ZoomViewDelegate {
        return try XCTUnwrap(page as? ZoomViewDelegate)
    }

    /// Everything an input source would type, in order.
    private func typed(_ source: ZoomViewInputSource) -> [String] {
        var typed: [String] = []
        while let command = source.nextCommand?() {
            typed.append(command)
        }
        return typed
    }

    /// Everything the game page's input source would type, in order.
    private func typedCommands(_ page: IFGamePage) throws -> [String] {
        return typed(try XCTUnwrap(page.takeTestCommands()))
    }

    /// How often the page asks to be shown while the block runs
    private func timesAskedToBeShown(_ page: IFGamePage, during block: () throws -> Void) rethrows -> Int {
        nonisolated(unsafe) var times = 0
        let observer = NotificationCenter.default.addObserver(forName: .IFSwitchToPage, object: page, queue: nil) { _ in
            times += 1
        }
        defer {
            NotificationCenter.default.removeObserver(observer)
        }
        try block()
        return times
    }

    // MARK: - A new page

    func testANewPage() {
        let page: IFGamePage = IFGamePage(projectController: nil)
        XCTAssertEqual(page.title, "Story")
        XCTAssertFalse(page.shouldShowPage, "There's nothing to show until a story runs")
        XCTAssertFalse(page.isRunningGame)
        XCTAssertNil(page.zoomView)
        XCTAssertNil(page.glkView)
        XCTAssertNil(page.takeTestCommands())
    }

    // MARK: - Commands to type

    /// The commands of a "test me" command aren't typed after it, as the story runs them itself.
    func testPlayingToAKnotBeyondATestCommandDoesntTypeTheTestsCommands() throws {
        let skein: IFSkein = IFSkein(project: nil)
        let test: IFSkeinItem = skein.rootItem.addChild(IFSkeinItem(skein: skein, command: "test me"))
        let north: IFSkeinItem = test.addChild(IFSkeinItem(skein: skein, command: "north"))
        north.isTestSubItem = true
        let south: IFSkeinItem = north.addChild(IFSkeinItem(skein: skein, command: "south"))
        south.isTestSubItem = true
        let look: IFSkeinItem = south.addChild(IFSkeinItem(skein: skein, command: "look"))
        let jump: IFSkeinItem = look.addChild(IFSkeinItem(skein: skein, command: "jump"))

        let page: IFGamePage = IFGamePage(projectController: nil)
        page.setPointToRunTo(jump)
        XCTAssertEqual(try typedCommands(page), ["test me", "look", "jump"])
        page.setPointToRunTo(south)
        XCTAssertEqual(try typedCommands(page), ["test me"])

        XCTAssertEqual(typed(try XCTUnwrap(IFSkein.inputSource(from: skein.rootItem, to: jump))), ["test me", "look", "jump"])
        XCTAssertEqual(typed(try XCTUnwrap(IFSkein.inputSource(from: test, to: jump))), ["look", "jump"])
        XCTAssertEqual(typed(try XCTUnwrap(IFSkein.inputSource(from: skein.rootItem, to: north))), ["test me"])
    }

    func testPlayingToAKnotTypesTheCommandsFromTheStart() throws {
        let skein: IFSkein = IFSkein(project: nil)
        let look: IFSkeinItem = skein.rootItem.addChild(IFSkeinItem(skein: skein, command: "look"))
        let inventory: IFSkeinItem = look.addChild(IFSkeinItem(skein: skein, command: "inventory"))
        let examine: IFSkeinItem = inventory.addChild(IFSkeinItem(skein: skein, command: "examine ball"))

        let page: IFGamePage = IFGamePage(projectController: nil)
        page.setPointToRunTo(examine)
        XCTAssertEqual(try typedCommands(page), ["look", "inventory", "examine ball"])
        XCTAssertNil(page.takeTestCommands(), "The commands are typed only once")
    }

    /// Playing to the skein's root, or to no knot, types nothing, though there's still something to type it
    func testPlayingToTheStartTypesNothing() throws {
        let skein: IFSkein = IFSkein(project: nil)
        let page: IFGamePage = IFGamePage(projectController: nil)

        page.setPointToRunTo(skein.rootItem)
        XCTAssertEqual(try typedCommands(page), [])

        page.setPointToRunTo(nil)
        XCTAssertEqual(try typedCommands(page), [])
    }

    func testTestCommandsAreTypedInOrder() throws {
        let page: IFGamePage = IFGamePage(projectController: nil)
        page.setTestCommands(["take ball", "drop ball", "test me"])
        XCTAssertEqual(try typedCommands(page), ["take ball", "drop ball", "test me"])
    }

    func testClearingTheTestCommands() {
        let page: IFGamePage = IFGamePage(projectController: nil)
        page.setTestCommands(["look"])
        page.setTestCommands(nil)
        XCTAssertNil(page.takeTestCommands())
    }

    /// A point to run to and test commands set the same commands, so the last one set is typed
    func testTheCommandsSetLastAreTyped() throws {
        let skein: IFSkein = IFSkein(project: nil)
        let look: IFSkeinItem = skein.rootItem.addChild(IFSkeinItem(skein: skein, command: "look"))
        let page: IFGamePage = IFGamePage(projectController: nil)

        page.setTestCommands(["take ball"])
        page.setPointToRunTo(look)
        XCTAssertEqual(try typedCommands(page), ["look"])

        page.setPointToRunTo(look)
        page.setTestCommands(["take ball"])
        XCTAssertEqual(try typedCommands(page), ["take ball"])
    }

    // MARK: - Glk stories

    func testAGlkViewShowsNoLogo() throws {
        let page: IFGamePage = IFGamePage(projectController: nil)
        XCTAssertEqual(try glkDelegate(page).disableLogo, true)
    }

    /// When a Glk story starts, the page tells the controller, and gives it the test commands to type
    func testWhenAGlkStoryStartsTheControllerTypesTheTestCommands() throws {
        let page = try makePage()
        let controller = try XCTUnwrap(controller)
        page.setTestCommands(["take ball", "drop ball"])

        try glkDelegate(page).taskHasStarted?()

        XCTAssertEqual(controller.startedSenders.count, 1)
        XCTAssertTrue(controller.startedSenders.first as AnyObject === page)
        XCTAssertEqual(typed(try XCTUnwrap(controller.glkInputSource)), ["take ball", "drop ball"])
        XCTAssertNil(page.takeTestCommands(), "The commands are typed only once")
    }

    func testWhenAGlkStoryStartsWithNoTestCommands() throws {
        let page = try makePage()
        let controller = try XCTUnwrap(controller)

        try glkDelegate(page).taskHasStarted?()

        XCTAssertEqual(controller.startedSenders.count, 1)
        XCTAssertNil(controller.glkInputSource)
    }

    /// When a Glk story starts, the page asks to be shown only if it has been told to
    func testWhenAGlkStoryStartsThePageAsksToBeShownIfToldTo() throws {
        let page = try makePage()
        let delegate = try glkDelegate(page)

        XCTAssertEqual(timesAskedToBeShown(page) { delegate.taskHasStarted?() }, 0)

        page.setSwitchTo(true)
        XCTAssertEqual(timesAskedToBeShown(page) { delegate.taskHasStarted?() }, 1)

        page.setSwitchTo(false)
        XCTAssertEqual(timesAskedToBeShown(page) { delegate.taskHasStarted?() }, 0)
    }

    /// A file that a Glk story names goes next to the project, without its folder, and with the extension .glkdata in
    /// place of its own
    func testANamedFileGoesNextToTheProject() throws {
        let page = try makePage()
        let delegate = try glkDelegate(page)
        let folder = try XCTUnwrap(folder)

        XCTAssertEqual(delegate.path?(forNamedFile: "scores"), folder.appendingPathComponent("scores.glkdata").path)
        XCTAssertEqual(delegate.path?(forNamedFile: "scores.txt"), folder.appendingPathComponent("scores.glkdata").path)
        XCTAssertEqual(delegate.path?(forNamedFile: "old.scores.txt"),
                       folder.appendingPathComponent("old.scores.glkdata").path)
        XCTAssertEqual(delegate.path?(forNamedFile: "Saves/scores.txt"),
                       folder.appendingPathComponent("scores.glkdata").path)
    }

    /// When the project's materials folder has a folder called Files, a named file goes in it
    func testANamedFileGoesInTheMaterialsFilesFolder() throws {
        let page = try makePage()
        let files = try XCTUnwrap(folder).appendingPathComponent("Test.materials/Files", isDirectory: true)
        try FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)

        XCTAssertEqual(try glkDelegate(page).path?(forNamedFile: "scores"),
                       files.appendingPathComponent("scores.glkdata").path)
    }

    /// A file called Files in the materials folder isn't where named files go
    func testANamedFileDoesNotGoInAFileCalledFiles() throws {
        let page = try makePage()
        let folder = try XCTUnwrap(folder)
        let materials = folder.appendingPathComponent("Test.materials", isDirectory: true)
        try FileManager.default.createDirectory(at: materials, withIntermediateDirectories: true)
        try Data().write(to: materials.appendingPathComponent("Files"))

        XCTAssertEqual(try glkDelegate(page).path?(forNamedFile: "scores"),
                       folder.appendingPathComponent("scores.glkdata").path)
    }

    func testANamedFileHasNowhereToGoWithNoProject() throws {
        let page: IFGamePage = IFGamePage(projectController: nil)
        XCTAssertNil(try glkDelegate(page).path?(forNamedFile: "scores"))
    }

    /// A name that the extension can't be added to has no file, as with CocoaGlk's own default for an empty name
    func testANamedFileWithNoName() throws {
        let page = try makePage()
        let delegate = try glkDelegate(page)
        XCTAssertNil(delegate.path?(forNamedFile: ""))
        XCTAssertNil(delegate.path?(forNamedFile: "/"))
    }

    // MARK: - Z-machine stories

    /// When a Z-machine story starts, the page takes the test commands for its Zoom view to type, and asks to be
    /// shown if it has been told to. (No story is running here, so there's no view to type them.)
    func testWhenAZMachineStoryStartsThePageTakesTheTestCommands() throws {
        let page = try makePage()
        let delegate = try zoomDelegate(page)
        page.setTestCommands(["look"])

        XCTAssertEqual(timesAskedToBeShown(page) { delegate.zMachineStarted?(nil) }, 0)
        XCTAssertNil(page.takeTestCommands())

        page.setSwitchTo(true)
        XCTAssertEqual(timesAskedToBeShown(page) { delegate.zMachineStarted?(nil) }, 1)
    }

    func testWaitingForInputTellsTheController() throws {
        let page = try makePage()
        try zoomDelegate(page).zoomWaitingForInput?()
        XCTAssertEqual(try XCTUnwrap(controller).timesWaitingForInput, 1)
    }

    /// When the commands have all been typed, the page tells the controller, though not what typed them
    func testFinishingTypingTellsTheController() throws {
        let page = try makePage()
        page.setTestCommands(["look"])
        let source = try XCTUnwrap(page.takeTestCommands())

        try zoomDelegate(page).inputSourceHasFinished?(source)

        let controller = try XCTUnwrap(controller)
        XCTAssertEqual(controller.finishedSources.count, 1)
        XCTAssertTrue(controller.finishedSources.allSatisfy { $0 == nil })
    }

    /// A Z-machine story's text is shown at the story's text size, not the documentation's, as Zoom multiplies the
    /// sizes of its view's fonts by the view's scale factor. (No story runs here: the view only has its fonts.)
    func testAZMachineStorysTextIsShownAtTheStorysTextSize() throws {
        let largest = ["storyFontSizeMultiplierFineEnum": IFAppFontSize.plus100.rawValue,
                       "appFontSizeMultiplierFineEnum": IFAppFontSize.minus100.rawValue]
        let preferences = IFPreferences(userDefaults: MemoryDefaults([IFPreferencesDefault: largest]))
        XCTAssertEqual(preferences.storyFontSizeMultiplier, 1.375, accuracy: 0.001)

        let zoomView = ZoomView()
        let normalSize = try XCTUnwrap(zoomView.font(from: [])).pointSize
        zoomView.scaleFactor = IFGamePage.zoomScaleFactor(for: preferences)

        XCTAssertEqual(try XCTUnwrap(zoomView.font(from: [])).pointSize, normalSize * 1.375, accuracy: 0.001)
    }

    // MARK: - Stopping

    /// Each pane stops its game page when it's loaded, before any story has run
    func testStoppingWithNoStory() throws {
        let page = try makePage()
        let subviews = page.view.subviews

        page.stopRunningGame()

        XCTAssertFalse(page.isRunningGame)
        XCTAssertEqual(page.view.subviews, subviews)
    }

    /// Stopping tells the project's skein that the story has stopped, so it has no active knot
    func testStoppingTellsTheSkein() throws {
        let page = try makePage()
        let skein = try XCTUnwrap(controller?.project?.currentSkein)
        skein.activeItem = skein.rootItem

        page.stopRunningGame()

        XCTAssertNil(skein.activeItem)
    }

    // MARK: - Pictures and sounds from the materials

    /// A manifest, as Inform writes it, naming a picture and a sound in the materials folder
    private static let manifest: [String: Any] = ["Graphics": ["3": "Figures/Lighthouse.png"],
                                                  "Sounds": ["4": "Sounds/Bell.aiff"]]

    /// The picture and the sound that the manifest names
    private static let materials = ["Figures/Lighthouse.png": Data("A lighthouse".utf8),
                                    "Sounds/Bell.aiff": Data("FORM a bell".utf8)]

    /// A manifest as a property list file
    private func plist(_ manifest: Any) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: manifest, format: .xml, options: 0)
    }

    /// The Glk resources that give a story played without a Blorb the pictures and sounds of a project called Test in
    /// the test's folder, with these files in its project and materials folders
    private func makeResources(project projectFiles: [String: Data] = [:],
                               materials materialsFiles: [String: Data] = [:]) throws -> IFGlkResources {
        let folder = try XCTUnwrap(folder)
        let project = IFProject()
        project.fileURL = folder.appendingPathComponent("Test.inform")
        for (subfolder, files) in [("Test.inform", projectFiles), ("Test.materials", materialsFiles)] {
            for (file, contents) in files {
                let url = folder.appendingPathComponent(subfolder, isDirectory: true).appendingPathComponent(file)
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                        withIntermediateDirectories: true)
                try contents.write(to: url)
            }
        }
        return IFGlkResources(project: project)
    }

    /// A project whose manifest names a picture and a sound in its materials folder, with the Glk resources that give
    /// them to a story played without a Blorb
    private func makeResourcesWithAManifest() throws -> IFGlkResources {
        try makeResources(project: ["manifest.plist": plist(Self.manifest)], materials: Self.materials)
    }

    /// The Glk resources as the sound handler sees them
    private func sounds(_ resources: IFGlkResources) throws -> GlkSoundSourceProtocol {
        try XCTUnwrap(resources as AnyObject as? GlkSoundSourceProtocol)
    }

    /// The interpreter's error picture
    private func errorPicture() throws -> Data {
        try XCTUnwrap(NSImage(named: "App/Interpreter/Error")?.tiffRepresentation)
    }

    func testAPictureComesFromTheMaterialsFolder() throws {
        let resources = try makeResourcesWithAManifest()
        XCTAssertEqual(resources.data(forImageResource: 3), Data("A lighthouse".utf8))
    }

    /// A picture that isn't there is shown as the interpreter's error picture
    func testAPictureThatIsntThere() throws {
        let resources = try makeResourcesWithAManifest()
        XCTAssertEqual(resources.data(forImageResource: 5), try errorPicture())
    }

    /// A sound comes from the materials folder, as a picture does, rather than only from a Blorb, which Go doesn't make
    func testASoundComesFromTheMaterialsFolder() throws {
        let resources = try sounds(try makeResourcesWithAManifest())
        XCTAssertEqual(resources.data(forSoundResource: 4), Data("FORM a bell".utf8))
    }

    /// A sound that isn't there gives the interpreter nothing to play
    func testASoundThatIsntThere() throws {
        let resources = try sounds(try makeResourcesWithAManifest())
        XCTAssertNil(resources.data(forSoundResource: 5))
        XCTAssertNil(resources.data(forSoundResource: 3), "A picture's number in the manifest isn't a sound's")
    }

    /// With no manifest in the project's folder, the one in the materials folder is used
    func testTheManifestCanBeInTheMaterialsFolder() throws {
        var materials = Self.materials
        materials["manifest.plist"] = try plist(Self.manifest)
        let resources = try makeResources(materials: materials)
        XCTAssertEqual(resources.data(forImageResource: 3), Data("A lighthouse".utf8))
        XCTAssertEqual(try sounds(resources).data(forSoundResource: 4), Data("FORM a bell".utf8))
    }

    /// The manifest in the project's folder comes before the one in the materials folder
    func testTheProjectsManifestComesFirst() throws {
        let resources = try makeResources(project: ["manifest.plist": plist(["Graphics": ["3": "Lighthouse.png"]])],
                                          materials: ["manifest.plist": plist(["Graphics": ["3": "Harbour.png"]]),
                                                      "Lighthouse.png": Data("A lighthouse".utf8),
                                                      "Harbour.png": Data("A harbour".utf8)])
        XCTAssertEqual(resources.data(forImageResource: 3), Data("A lighthouse".utf8))
    }

    /// A picture that the manifest doesn't name is the one called "Figure" and its number in the materials folder
    func testAPictureThatTheManifestDoesntName() throws {
        let resources = try makeResources(project: ["manifest.plist": plist(Self.manifest)],
                                          materials: ["Figure 7.png": Data("A harbour".utf8)])
        XCTAssertEqual(resources.data(forImageResource: 7), Data("A harbour".utf8))
    }

    /// Without a manifest, pictures are found by their numbers, and there are no sounds
    func testPicturesAndSoundsWithoutAManifest() throws {
        var materials = Self.materials
        materials["Figure 3.png"] = Data("A harbour".utf8)
        let resources = try makeResources(materials: materials)
        XCTAssertEqual(resources.data(forImageResource: 3), Data("A harbour".utf8))
        XCTAssertNil(try sounds(resources).data(forSoundResource: 4))
    }

    /// A manifest that can't be read counts as one that names nothing
    func testAManifestThatCantBeRead() throws {
        var materials = Self.materials
        materials["Figure 3.png"] = Data("A harbour".utf8)
        for manifest in [Data("Not a property list".utf8), try plist(["Figures/Lighthouse.png"])] {
            let resources = try makeResources(project: ["manifest.plist": manifest], materials: materials)
            XCTAssertEqual(resources.data(forImageResource: 3), Data("A harbour".utf8))
            XCTAssertNil(try sounds(resources).data(forSoundResource: 4))
        }
    }

    /// A section of the manifest that isn't a dictionary, or an entry that isn't a file name, names nothing
    func testAManifestOfTheWrongShape() throws {
        var materials = Self.materials
        materials["Figure 3.png"] = Data("A harbour".utf8)
        let manifest: [String: Any] = ["Graphics": ["3": 3], "Sounds": "Sounds/Bell.aiff"]
        let resources = try makeResources(project: ["manifest.plist": plist(manifest)], materials: materials)
        XCTAssertEqual(resources.data(forImageResource: 3), Data("A harbour".utf8))
        XCTAssertNil(try sounds(resources).data(forSoundResource: 4))
    }

    /// A picture or sound that the manifest names, whose file isn't there
    func testAFileThatTheManifestNamesIsntThere() throws {
        let resources = try makeResources(project: ["manifest.plist": plist(Self.manifest)])
        XCTAssertEqual(resources.data(forImageResource: 3), try errorPicture())
        XCTAssertNil(try sounds(resources).data(forSoundResource: 4))
    }

    /// A project that has never been saved has no materials folder, and so no pictures or sounds
    func testAProjectThatHasNeverBeenSaved() throws {
        let resources = IFGlkResources(project: IFProject())
        XCTAssertEqual(resources.data(forImageResource: 3), try errorPicture())
        XCTAssertNil(try sounds(resources).data(forSoundResource: 4))
    }

    /// The manifest is read once, when it's first needed
    func testTheManifestIsReadOnce() throws {
        var materials = Self.materials
        materials["Figures/Harbour.png"] = Data("A harbour".utf8)
        let resources = try makeResources(project: ["manifest.plist": plist(Self.manifest)], materials: materials)
        XCTAssertEqual(resources.data(forImageResource: 3), Data("A lighthouse".utf8))

        let manifest = try XCTUnwrap(folder).appendingPathComponent("Test.inform/manifest.plist")
        try plist(["Graphics": ["3": "Figures/Harbour.png"]]).write(to: manifest)
        XCTAssertEqual(resources.data(forImageResource: 3), Data("A lighthouse".utf8))
    }
}
