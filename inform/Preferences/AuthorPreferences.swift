//
//  AuthorPreferences.swift
//  Inform
//
//  Created by C.W. Betts on 11/23/21.
//

import Cocoa

final class AuthorPreferences : IFPreferencePane, NSTextFieldDelegate {
	/// The preferred name for new Natural Inform games
	@IBOutlet weak var newGameName: NSTextField?
	
	/// The preferences the pane shows and sets: the shared ones, unless it's given others
	@objc dynamic var preferences: IFPreferences = IFPreferences.shared {
		didSet {
			NotificationCenter.default.removeObserver(self, name: .IFPreferencesAuthorDidChange, object: oldValue)
			observePreferences()
			reflectCurrentPreferences()
		}
	}
	
	override init() {
		super.init(nibName: "AuthorPreferences")
		
		// The name is kept as it's typed: the field's action is only sent for Return or Tab, not when the window is
		// closed or another pane chosen
		newGameName?.delegate = self
		
		reflectCurrentPreferences()
		observePreferences()
	}
	
	private func observePreferences() {
		NotificationCenter.default.addObserver(self,
											   selector: #selector(self.reflectCurrentPreferences),
											   name: .IFPreferencesAuthorDidChange,
											   object: preferences)
	}
	
	// MARK: Setting ourselves up
	
	@IBAction func setPreference(_ sender: AnyObject?) {
		if sender === newGameName {
			preferences.freshGameAuthorName = newGameName?.stringValue
		}
	}
	
	func controlTextDidChange(_ notification: Notification) {
		setPreference(notification.object as AnyObject?)
	}
	
	@objc func reflectCurrentPreferences() {
		// (Not while the name is being typed, which would take a space typed at its end back out, as the preference
		// is kept without the spaces around it)
		if newGameName?.currentEditor() != nil {
			return
		}
		newGameName?.stringValue = (preferences.freshGameAuthorName)!
	}
	
	// MARK: PreferencePane overrides
	
	override var preferenceName: String {
		return "Author"
	}
	
	override var toolbarImage: NSImage? {
		return Bundle(for: type(of: self)).image(forResource: NSImage.Name("App/person"))!
	}
	
	override var tooltip: String? {
		return IFUtility.localizedString("Author preferences tooltip")
	}
}
